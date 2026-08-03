#!/usr/bin/env bash
# Publish Claude Code lifecycle events to a self-hosted ntfy server.
#
# Wired up by this plugin's hooks/hooks.json. The hook payload arrives as JSON
# on stdin; the event name is passed as $1 so one script can serve every event.
#
#   UserPromptSubmit -> records a start timestamp (sends nothing)
#   Notification     -> "Input needed", high priority (this is the one that matters)
#   Stop             -> "Done", priority scaled by how long the turn took
#
# Server, topic and token are NOT baked in - they come from a per-machine config
# file (default ~/.claude/ntfy.env, override with $NTFY_CONFIG). That keeps the
# credential out of this repo and lets each host point at its own server.
#
# Never fails loudly: a hook that errors is noise in the UI, and a missed
# notification should not interrupt the session. The trade-off is that failures
# are invisible here - diagnose from the server side (see the ntfy-troubleshoot
# skill), not from this script's output.
set -uo pipefail

CONFIG="${NTFY_CONFIG:-${HOME}/.claude/ntfy.env}"
[ -r "$CONFIG" ] || exit 0
# shellcheck source=/dev/null
. "$CONFIG"

[ -n "${NTFY_URL:-}" ] && [ -n "${NTFY_TOPIC:-}" ] && [ -n "${NTFY_TOKEN:-}" ] || exit 0

# jq is required for payload parsing; without it we cannot label anything.
command -v jq >/dev/null 2>&1 || exit 0

# Turns at or above this many seconds count as "long" and arrive with sound.
LONG_TASK_SECONDS="${NTFY_LONG_TASK_SECONDS:-120}"

STATE_DIR="${TMPDIR:-/tmp}/claude-ntfy-$(id -u)"
mkdir -p "$STATE_DIR" 2>/dev/null || exit 0

payload=$(cat)
event="${1:-$(jq -r '.hook_event_name // empty' <<<"$payload" 2>/dev/null)}"
session=$(jq -r '.session_id // "unknown"' <<<"$payload" 2>/dev/null)
cwd=$(jq -r '.cwd // empty' <<<"$payload" 2>/dev/null)

# A bare home directory is not a project, so label it as such rather than
# reporting the directory's basename.
project="claude"
if [ "$cwd" = "$HOME" ]; then
  project="workspace"
elif [ -n "$cwd" ]; then
  project=$(basename "$cwd")
fi

# Claude Code keeps a live registry of every running session at
# ~/.claude/sessions/<pid>.json, holding the session name, whether it is a
# background job, and its cwd. Match on the session_id the hook already gets:
# more reliable than $CLAUDE_PID, which depends on env inheritance.
#
# Yields "<name>\t<kind>\t<jobId>"; empty if no record is found (a session
# started by an older Claude Code, or a registry that has been cleaned up).
session_record() {
  local dir="$HOME/.claude/sessions"
  [ -d "$dir" ] || return 0
  # Guard the glob: jq errors out when handed zero files.
  local found=0
  for f in "$dir"/*.json; do [ -e "$f" ] && found=1 && break; done
  [ "$found" -eq 1 ] || return 0
  jq -r -s --arg sid "$session" \
    'map(select(.sessionId == $sid))
     | sort_by(.updatedAt // 0) | last
     | if . then [(.name // ""), (.kind // ""), (.jobId // "")] | @tsv else empty end' \
    "$dir"/*.json 2>/dev/null | head -1
}

IFS=$'\t' read -r sess_name sess_kind sess_job <<<"$(session_record)"
sess_name="${sess_name:-}"; sess_kind="${sess_kind:-}"; sess_job="${sess_job:-}"

# The notification headline. Lead with the session identity, since the whole
# point is telling several concurrent instances apart at a glance. Background
# jobs get marked because they are the ones you cannot see in a terminal.
label="${sess_name:-$project}"
[ "$sess_kind" = "bg" ] && label="${label} (bg)"

# Optional host prefix, for operators running this on several machines that all
# publish to one topic. Unset on a single-host setup and nothing changes.
[ -n "${NTFY_HOST_LABEL:-}" ] && label="${NTFY_HOST_LABEL}/${label}"

# Appended to every body so the exact working directory is never ambiguous -
# two checkouts can share a basename, and derived session names can collide.
context="dir: ${cwd:-unknown}"
if [ -n "$sess_name" ]; then
  if [ "$sess_kind" = "bg" ]; then
    context="${context}
session: ${sess_name} (background job ${sess_job:-?})"
  else
    context="${context}
session: ${sess_name}"
  fi
fi

stamp="$STATE_DIR/${session}.start"

human_duration() {
  local s=$1
  if [ "$s" -ge 3600 ]; then
    printf '%dh%dm' $((s / 3600)) $(((s % 3600) / 60))
  elif [ "$s" -ge 60 ]; then
    printf '%dm%ds' $((s / 60)) $((s % 60))
  else
    printf '%ds' "$s"
  fi
}

case "$event" in
  UserPromptSubmit)
    date +%s >"$stamp" 2>/dev/null
    exit 0
    ;;

  Notification)
    body=$(jq -r '.message // "Claude is waiting on you."' <<<"$payload" 2>/dev/null)
    title="${label} — Input needed"
    priority="high"
    tags="bell"
    ;;

  Stop)
    started=$(cat "$stamp" 2>/dev/null || echo 0)
    rm -f "$stamp" 2>/dev/null

    if [ "$started" -gt 0 ] 2>/dev/null; then
      elapsed=$(($(date +%s) - started))
      [ "$elapsed" -lt 0 ] && elapsed=0
      dur=$(human_duration "$elapsed")
    else
      # No start stamp: /clear, a resumed session, or a compact. Still notify,
      # just without a duration rather than reporting a bogus 0s.
      elapsed=0
      dur=""
    fi

    if [ "$elapsed" -ge "$LONG_TASK_SECONDS" ]; then
      title="${label} — Long task done (${dur})"
      priority="high"
      tags="checkered_flag"
    elif [ -n "$dur" ]; then
      # Quick turn: priority min lands silently in the shade, no sound/vibration.
      title="${label} — Done (${dur})"
      priority="min"
      tags="white_check_mark"
    else
      title="${label} — Done"
      priority="min"
      tags="white_check_mark"
    fi
    body="Claude finished."
    ;;

  *)
    exit 0
    ;;
esac

body="${body}

${context}"

curl -fsS --max-time 10 \
  -H "Authorization: Bearer ${NTFY_TOKEN}" \
  -H "Title: ${title}" \
  -H "Priority: ${priority}" \
  -H "Tags: ${tags}" \
  --data-binary "$body" \
  "${NTFY_URL%/}/${NTFY_TOPIC}" >/dev/null 2>&1 || true

exit 0

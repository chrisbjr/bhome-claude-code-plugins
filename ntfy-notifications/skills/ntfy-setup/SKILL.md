---
name: ntfy-setup
description: Use when configuring ntfy push notifications for Claude Code on a machine - creating ~/.claude/ntfy.env, minting an ntfy token, verifying notifications arrive, or standing up a new self-hosted ntfy server. Triggered by "set up ntfy", "configure notifications", "I'm not getting notified", or after installing the ntfy-notifications plugin.
---

# ntfy Setup

Configure this machine to push Claude Code session events to a self-hosted ntfy
server.

The plugin already ships the hook wiring and the publish script. **All that is
missing on a fresh machine is a config file holding the server URL, topic and
token.** Nothing is hardcoded — each host points at whatever server you give it.

If notifications were working and stopped, do not use this skill — use
`ntfy-troubleshoot` instead.

## Before you start

Ask the operator for these if you do not already know them:

- **Server base URL**, e.g. `https://ntfy.example.com`
- **Topic**, conventionally `claude-code`
- Whether an ntfy server **already exists** (usual case) or needs standing up
  (see "Standing up a new server" at the end)

Never invent a hostname. Never copy a token out of another machine's config
without being told to — mint a per-host token instead, so one host can be
revoked without disturbing the others.

## 1. Check prerequisites

```bash
command -v curl jq
```

Both are required. The script exits silently without `jq`, which looks
identical to "notifications are broken" — so confirm it now rather than
debugging it later.

## 2. Mint a write-only token

Run on the **ntfy server**, not the machine being configured:

```bash
docker exec ntfy ntfy token add --label "claude-code-hooks-<hostname>" hooks
```

Write-only is deliberate — a publishing machine has no business reading the
operator's notification history. If the `hooks` user does not exist:

```bash
docker exec -it ntfy ntfy user add hooks
docker exec ntfy ntfy access hooks <topic> wo
```

**Prefer a long-lived token over username/password.** Apps that log in with a
password get a session token with a rolling ~3-day expiry; it slides forward
while in use but lapses if the machine sits off for a few days, and the device
then goes silent with no error anywhere.

## 3. Write the config

```bash
mkdir -p ~/.claude
install -m 600 /dev/null ~/.claude/ntfy.env
cat > ~/.claude/ntfy.env <<'EOF'
NTFY_URL=https://ntfy.example.com
NTFY_TOPIC=claude-code
NTFY_TOKEN=tk_REPLACE_ME
# Turns at or above this many seconds count as "long" and arrive with sound.
NTFY_LONG_TASK_SECONDS=120
# Optional: prefix every notification with this host's name. Useful when
# several machines publish to one topic.
# NTFY_HOST_LABEL=vmi3463361
EOF
chmod 600 ~/.claude/ntfy.env
```

Substitute the real URL, topic and token. `chmod 600` matters — this file holds
a credential. Do not commit it anywhere.

To keep the config somewhere else, set `NTFY_CONFIG` to its path.

## 4. Verify

```bash
set -a; . ~/.claude/ntfy.env; set +a
curl -sS -w '\nHTTP:%{http_code}\n' \
  -H "Authorization: Bearer ${NTFY_TOKEN}" \
  -H "Title: install check — $(hostname)" \
  -H "Priority: high" \
  --data-binary "publisher installed" \
  "${NTFY_URL%/}/${NTFY_TOPIC}"
```

`HTTP:200` plus a JSON echo means the publisher works, and anything still
missing is a receiving-device problem — hand off to `ntfy-troubleshoot`.
`HTTP:403` means the token is wrong or lacks write access.

Then confirm the hooks themselves fire: start a session and let a turn run
**longer than 120 seconds**. Short turns deliberately send `min` priority and
arrive silently, so testing with a quick one looks like failure.

## 5. Remove any older hand-rolled wiring

If this machine previously had ntfy hooks pasted into `~/.claude/settings.json`,
**delete that block now.** The plugin supplies its own hooks, and leaving both
in place sends every notification twice.

```bash
jq '.hooks' ~/.claude/settings.json
```

Drop any `UserPromptSubmit`/`Notification`/`Stop` entry pointing at a script
outside the plugin (typically `$HOME/.claude/hooks/ntfy-notify.sh`), and delete
the orphaned script.

## What gets sent

| Event | Priority | Behaviour |
|---|---|---|
| Input needed | `high` (4) | sound + banner |
| Long task done (≥120s) | `high` (4) | sound + banner |
| Done (turn <120s) | `min` (1) | **silent by design** |

The `min` priority on quick turns is intentional: without it every short reply
buzzes the operator's phone. "I get some notifications but not others" is
usually this, not a bug.

## Standing up a new server

Only if none exists. Reference deployment is Docker Compose behind an HTTPS
reverse proxy or tunnel.

Key `server.yml` settings:

```yaml
base-url: "https://ntfy.example.com"   # must match the public URL exactly
listen-http: ":80"
behind-proxy: true                      # trust X-Forwarded-For
cache-duration: "12h"                   # undelivered messages survive this long
web-push-file: /var/lib/ntfy/webpush.db
auth-file: /var/lib/ntfy/user.db
auth-default-access: "deny-all"         # private server
enable-signup: false
```

`behind-proxy: true` is what makes per-token client IPs meaningful; without it
every client appears to come from the proxy and the diagnostics in
`ntfy-troubleshoot` stop working.

Generate web push keys (these let a *closed* browser/PWA receive notifications)
and pass them as `NTFY_WEB_PUSH_PUBLIC_KEY` / `_PRIVATE_KEY` / `_EMAIL_ADDRESS`:

```bash
docker run --rm binwiederhier/ntfy:v2.11.0 webpush keys
```

Two users, least privilege:

```bash
docker exec -it ntfy ntfy user add <human>      # rw - phone and desktop apps
docker exec ntfy ntfy access <human> <topic> rw
docker exec -it ntfy ntfy user add hooks        # wo - publishing machines
docker exec ntfy ntfy access hooks <topic> wo
docker exec ntfy ntfy access                    # confirm
```

**For Android reliability**, add to `server.yml`:

```yaml
upstream-base-url: "https://ntfy.sh"
```

The ntfy Android app cannot use Firebase against a self-hosted server. Without
this it depends on "instant delivery", a persistent foreground connection that
Android's battery optimiser kills after a few days — the classic "worked for a
week, then stopped". With it, only the message **ID** is relayed to ntfy.sh to
trigger a wakeup; the app then fetches content from your server, so titles and
bodies never leave your box. Requires a container restart.

Behind a tunnel, the origin is `http://localhost:<published-port>` on the host —
never a compose service name, since the tunnel daemon runs on the host.

## Receiving devices

**Android**: add subscription → *Use another server* → base URL → topic → set
the **token** (not username/password). Enable *Instant delivery* and exempt ntfy
from battery optimisation unless `upstream-base-url` is set.

**Desktop**, two independent paths:

1. **Web app / PWA** — log in, then grant the browser's notification
   permission. The prompt only appears on user interaction, so a subscription
   can sit connected and silent until something in the UI is actually clicked.
2. **Electron app** ([ntfy-desktop](https://github.com/Aetherinox/ntfy-desktop))
   — its embedded web view and its notification poller share nothing. Logging
   into the web view shows messages in the window but raises **no** OS
   notifications. Separately open Settings → Notifications (`Ctrl+N`) and set
   the topic (delete the `news`/`announcements` defaults), a read-capable token,
   and the instance URL.

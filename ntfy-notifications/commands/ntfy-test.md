---
description: Send a test notification to the configured ntfy topic and report whether it published
allowed-tools: Bash(set:*), Bash(curl:*), Bash(test:*), Bash(command:*)
---

Send a test notification through this machine's ntfy configuration and report
the result.

Run exactly this, substituting nothing:

```bash
if [ ! -r "${NTFY_CONFIG:-$HOME/.claude/ntfy.env}" ]; then
  echo "NO CONFIG: ${NTFY_CONFIG:-$HOME/.claude/ntfy.env} is missing or unreadable"
else
  set -a; . "${NTFY_CONFIG:-$HOME/.claude/ntfy.env}"; set +a
  command -v jq >/dev/null 2>&1 || echo "WARNING: jq not installed - hooks will silently no-op"
  curl -sS --max-time 15 -w '\nHTTP:%{http_code}\n' \
    -H "Authorization: Bearer ${NTFY_TOKEN}" \
    -H "Title: /ntfy-test — $(hostname)" \
    -H "Priority: high" \
    -H "Tags: wrench" \
    --data-binary "Manual test from /ntfy-test at $(date '+%H:%M:%S %Z')." \
    "${NTFY_URL%/}/${NTFY_TOPIC}"
fi
```

Then interpret the outcome for the user:

- **`HTTP:200`** — the publisher works. If nothing arrives on their device, the
  fault is on the receiving end, not this machine; offer the `ntfy-troubleshoot`
  skill.
- **`HTTP:403`** — the token is wrong or lacks *write* access to the topic.
- **`HTTP:401`** — the token is missing, malformed, or expired.
- **`NO CONFIG`** — this machine has never been set up; offer the `ntfy-setup`
  skill.
- **Connection error** — the server URL is wrong or the server is unreachable
  from here.

Mention the `jq` warning if it appears: without `jq` the hooks exit silently and
notifications never send, even though this manual test succeeds.

Do not report success merely because the command ran. Quote the actual HTTP
status and say what it means.

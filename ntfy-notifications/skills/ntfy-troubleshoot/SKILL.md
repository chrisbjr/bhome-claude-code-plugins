---
name: ntfy-troubleshoot
description: Use when ntfy push notifications from Claude Code stop arriving, arrive on one device but not another, or arrive silently - diagnosing the hook, the ntfy server, delivery, and client apps layer by layer. Triggered by "I'm not getting notifications anymore", "notifications stopped", "no ntfy alerts on my phone/desktop".
---

# ntfy Troubleshooting

**Diagnose in layers, from the server outward.** The publish script is
deliberately fail-silent — missing config, missing `jq`, or a dead server all
exit 0 with no output. Local output tells you nothing. Every real failure this
system has had was in a *different* layer than it first appeared.

Work the layers in order. Do not skip to a fix.

## Layer 1 — Is anything publishing?

```bash
docker logs ntfy --since 1h 2>&1 | grep -oE 'messages_published=[0-9]+' | tail -5
```

**Rising** → hooks fire and reach the server; the fault is downstream, go to
Layer 3. **Flat** → the publisher is broken; check `~/.claude/ntfy.env` exists
and is readable, `jq` and `curl` are installed, and the plugin is enabled.

## Layer 2 — What did the server actually store?

```bash
curl -s -H "Authorization: Bearer <READ_TOKEN>" \
  "https://<host>/<topic>/json?poll=1&since=1h" | jq -c '.'
```

Shows the exact `priority`, `tags`, `title` and `message` of each notification —
which is how you tell "never sent" from "sent but silent". Only holds
`cache-duration` (12h by default).

> **Convert epochs with `date`, not `jq`.** `jq`'s `strftime` renders **UTC**
> and will make notifications from minutes ago look hours stale, sending you
> hunting for a stoppage that never happened:
> ```bash
> date -d @<epoch> '+%F %H:%M:%S %Z'
> ```

## Layer 3 — Does delivery work end to end?

Subscribe over the **public** URL — proving TLS, proxy/tunnel, auth and fan-out
in one shot — then publish from another shell:

```bash
timeout 25 curl -sN -H "Authorization: Bearer <READ_TOKEN>" \
  "https://<host>/<topic>/json" &
sleep 3
curl -s -H "Authorization: Bearer <WRITE_TOKEN>" \
  -H "Title: probe" --data-binary "hello" "https://<host>/<topic>"
wait
```

An `event:"open"` line followed by your message means **the entire server side
is healthy** and the fault is on a specific device. Stop looking at the server.

## Layer 4 — Which client is actually alive?

Two server-side probes, both far more reliable than asking someone what they
see on screen:

```bash
docker logs ntfy --since 5m 2>&1 | grep -oE 'subscribers=[0-9]+' | tail
docker exec ntfy ntfy token list <user>
```

**`subscribers=N`** counts live *streaming* connections only. Web-push
subscribers are **not** counted, so `subscribers=0` does not mean nobody is
receiving.

**A token's `accessed ... at <time>` is a liveness probe — the single best
diagnostic in this system.** Sample it over a minute; if it never advances,
that client is making zero requests. This is what proved an app was installed,
logged in, and had still never once contacted the server:

```bash
for i in $(seq 6); do sleep 10
  docker exec ntfy ntfy token list <user> 2>&1 | grep '<label>'
done
```

Inspect web push subscriptions too — the endpoint host reveals the platform
(`notify.windows.com` = Windows, `fcm.googleapis.com` = Android/Chrome):

```bash
docker cp ntfy:/var/lib/ntfy/webpush.db /tmp/wp.db
python3 - <<'PY'
import sqlite3, time
c = sqlite3.connect('/tmp/wp.db')
for r in c.execute('select id, endpoint, subscriber_ip, updated_at from subscription'):
    print(r[0], r[1][:50], r[2], time.strftime('%m-%d %H:%M', time.localtime(int(r[3]))))
PY
rm -f /tmp/wp.db
```

## Traps that have actually cost hours

| Symptom | Reality |
|---|---|
| `403` reading the topic with the hooks token | **Correct behaviour** — that token is write-only. Not a bug. |
| A token's access IP looks like a user's device but isn't | Publishes from the ntfy host itself carry the *host's* own public IP. Check `curl -s -6 ifconfig.co` and `-4` before attributing an IP to anyone. |
| "Done" notifications never make a sound | By design — turns under 120s send `min` priority. Only "Input needed" and long tasks are `high`. |
| Message visible in an app, but no OS notification | An app's message list and its OS-notification path are different subsystems. Especially true of ntfy-desktop, whose embedded web view and notification poller share nothing. |
| Worked for days, then stopped | A session token lapsed (mint a non-expiring one), or Android killed instant delivery (set `upstream-base-url`). |
| One device works, another doesn't | Expected — devices are fully independent. Never generalise from one to another. |
| `systemctl is-active cloudflared` says inactive | Units are often named per-tunnel, e.g. `cloudflared-<name>`. Check the real unit name. |
| Notifications double up | Both the plugin and a leftover `~/.claude/settings.json` hooks block are firing. Delete the hand-rolled one. |

## Bisecting "some arrive, others don't"

Do **not** vary several things at once. Send single-variable probes ~12s apart
and ask which appeared. This cleanly separates message-content causes from
device/OS causes:

```bash
U="https://<host>/<topic>"; A="Authorization: Bearer <WRITE_TOKEN>"
curl -s -H "$A" -H "Title: P1 control"   --data-binary "control" "$U"; sleep 12
curl -s -H "$A" -H "Title: P2 priority5" -H "Priority: max" --data-binary "p5" "$U"; sleep 12
curl -s -H "$A" -H "Title: P3 tags"      -H "Tags: bell"    --data-binary "tags" "$U"; sleep 12
curl -s -H "$A" -H "Title: P4 emdash — here" --data-binary "emdash" "$U"; sleep 12
curl -s -H "$A" -H "Title: P5 multiline" --data-binary "line one

line two" "$U"
```

If **all** arrive, message content was never the issue and something changed on
the device — most often a notification permission finally being granted, or Do
Not Disturb clearing. Report that honestly rather than claiming a fix you did
not make.

## Quick reference

```bash
curl -s https://<host>/v1/health                       # {"healthy":true}

docker exec ntfy ntfy access                           # ACL for all users
docker exec ntfy ntfy user list
docker exec ntfy ntfy token list <user>
docker exec ntfy ntfy token add --label "<label>" <user>   # never expires
docker exec ntfy ntfy token remove <user> <token>

docker logs ntfy --since 1h 2>&1 | grep -v 'Server stats'  # errors only
```

Priorities: `min`(1) `low`(2) `default`(3) `high`(4) `max`(5). `min` is silent;
`max` bypasses most Do Not Disturb.

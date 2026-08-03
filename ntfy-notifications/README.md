# ntfy Notifications Plugin

A [Claude Code plugin](https://docs.anthropic.com/en/docs/claude-code/plugins)
that pushes session events to a self-hosted [ntfy](https://ntfy.sh) server, so
your phone or desktop pings when a session needs input or finishes a long task.

Built for running several Claude Code instances across machines: every
notification is labelled with the session name, marks background jobs, and
carries the working directory, so you can tell concurrent sessions apart at a
glance.

## What it sends

| Event | Priority | Behaviour |
|---|---|---|
| Input needed | `high` (4) | sound + banner |
| Long task done (≥120s) | `high` (4) | sound + banner |
| Done (turn <120s) | `min` (1) | **silent by design** |

Quick turns are deliberately silent — without that, every short reply buzzes
your phone. "I get some notifications but not others" is almost always this
rather than a bug.

## Setup

Nothing is hardcoded. The server, topic and token come from a per-machine config
file, so each host can point at its own server.

1. Install the plugin from the `bhome` marketplace.
2. Create `~/.claude/ntfy.env` (mode `600`):

   ```bash
   NTFY_URL=https://ntfy.example.com
   NTFY_TOPIC=claude-code
   NTFY_TOKEN=tk_your_write_only_token
   NTFY_LONG_TASK_SECONDS=120
   # Optional: prefix notifications with this host's name when several
   # machines publish to one topic.
   # NTFY_HOST_LABEL=my-server
   ```

3. Verify with `/ntfy-test`.

Ask Claude to "set up ntfy" and the `ntfy-setup` skill walks the whole thing,
including minting a write-only token and standing up a server if none exists.

Requires `curl` and `jq`. **Without `jq` the hooks exit silently** — no error,
no notifications.

### Migrating from hand-rolled hooks

If this machine already has ntfy hooks pasted into `~/.claude/settings.json`,
delete that block. The plugin supplies its own; leaving both sends everything
twice.

## Contents

| Path | Purpose |
|---|---|
| `hooks/hooks.json` | wires `UserPromptSubmit`, `Notification`, `Stop` |
| `scripts/ntfy-notify.sh` | the publisher — reads `~/.claude/ntfy.env` |
| `skills/ntfy-setup/` | per-machine setup, server provisioning, device config |
| `skills/ntfy-troubleshoot/` | layered diagnostic playbook |
| `commands/ntfy-test.md` | `/ntfy-test` — send a probe, interpret the status |

## Configuration

| Variable | Required | Default | Purpose |
|---|---|---|---|
| `NTFY_URL` | yes | — | server base URL |
| `NTFY_TOPIC` | yes | — | topic to publish to |
| `NTFY_TOKEN` | yes | — | write-capable token |
| `NTFY_LONG_TASK_SECONDS` | no | `120` | threshold for the "long task" sound |
| `NTFY_HOST_LABEL` | no | unset | prefix notifications with a host name |
| `NTFY_CONFIG` | no | `~/.claude/ntfy.env` | relocate the config file |

## Design notes

The publish script is **fail-silent** by design: missing config, missing `jq`,
or an unreachable server all exit 0 without output. A hook that errors is noise
in the UI, and a missed notification should never interrupt a session.

The trade-off is that failures are invisible locally — so diagnose from the
**server** side, not from the script. That is what the `ntfy-troubleshoot`
skill is for, and why its first move is reading `messages_published` off the
server rather than anything on the client.

Use a **write-only** token here. A publishing machine has no business reading
your notification history, and per-host tokens mean one host can be revoked
without disturbing the others.

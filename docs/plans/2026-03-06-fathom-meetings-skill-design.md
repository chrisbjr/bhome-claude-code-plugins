# Fathom Meetings Skill Design

## Overview

A Claude Code skill for interacting with the Fathom API to list meetings, fetch transcripts, and retrieve summaries. Lives as its own plugin (`fathom/`) separate from `bhome/`.

## Plugin Structure

```
fathom/
  .claude-plugin/plugin.json
  skills/
    fathom-meetings/SKILL.md
```

Registered in the root marketplace manifest (`.claude-plugin/marketplace.json`).

## Approach

Single SKILL.md with inline curl reference. No helper scripts — Claude composes curl commands via Bash at runtime. Matches the pattern of the chrome-devtools-testing skill.

## Authentication

- Env var: `FATHOM_API_KEY_AUTH`
- Header: `X-Api-Key: $FATHOM_API_KEY_AUTH`
- Base URL: `https://api.fathom.ai/external/v1`
- All requests are GET, responses are JSON
- Rate limit: 60 req / 60s

## Endpoints

### List Meetings — `GET /meetings`

Query params: `cursor`, `created_after`, `created_before`, `recorded_by[]`, `teams[]`, `include_summary`, `include_transcript`, `include_action_items`, `calendar_invitees_domains[]`, `calendar_invitees_domains_type`

Response: `{ items: [Meeting], next_cursor, limit }`

Meeting fields: `recording_id`, `title`, `created_at`, `url`, `share_url`, `recorded_by`, `calendar_invitees`, `scheduled_start_time`, `recording_start_time`, `recording_end_time`, `transcript_language`, `transcript` (if requested), `default_summary` (if requested), `action_items` (if requested)

### Get Summary — `GET /recordings/{recording_id}/summary`

Synchronous mode only (no `destination_url`).

Response: `{ summary: { template_name, markdown_formatted } }`

### Get Transcript — `GET /recordings/{recording_id}/transcript`

Synchronous mode only (no `destination_url`).

Response: `{ transcript: [{ speaker: { display_name, matched_calendar_invitee_email }, text, timestamp }] }`

## Workflow Patterns

1. **Quick Lookup** — List recent meetings -> structured table -> user picks one -> fetch transcript/summary -> Claude synthesizes
2. **Transcript Search** — List meetings with filters -> fetch transcripts -> Claude searches content
3. **Bulk Review** — List meetings with `include_summary=true` or `include_transcript=true` -> structured overview
4. **Pagination** — User-driven: show first page, inform if `next_cursor` exists, user asks for more

## Output Formatting

- Meeting lists: structured table (title, date, recording_id, participants)
- Summaries/transcripts: conversational, adapted to user's question
- Always show `recording_id` for reference

## Error Handling

- 401: Prompt user to check `FATHOM_API_KEY_AUTH` is set
- 429: Rate limited, wait and retry
- Empty results: Suggest adjusting filters/date range

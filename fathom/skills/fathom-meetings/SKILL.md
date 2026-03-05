---
name: fathom-meetings
description: Use when the user asks about meetings, meeting notes, call recordings, transcripts, summaries, or anything related to Fathom. Triggered by mentions of meetings, calls, "what did we discuss", recent calls, meeting search, etc.
allowed-tools:
  - Bash
---

# Fathom Meetings

Query the Fathom API for meetings, transcripts, and summaries via curl.

## Authentication

All requests use the `FATHOM_API_KEY_AUTH` environment variable. Never hardcode the key.

```
Base URL: https://api.fathom.ai/external/v1
Header:   X-Api-Key: $FATHOM_API_KEY_AUTH
```

Rate limit: 60 requests per 60 seconds.

## Endpoints

### List Meetings

```bash
curl -s "https://api.fathom.ai/external/v1/meetings" \
  -H "X-Api-Key: $FATHOM_API_KEY_AUTH"
```

**Query Parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `cursor` | string | Pagination cursor from `next_cursor` |
| `created_after` | ISO 8601 | Filter meetings created after this time |
| `created_before` | ISO 8601 | Filter meetings created before this time |
| `recorded_by[]` | email | Filter by recorder email (repeat for multiple) |
| `teams[]` | string | Filter by team name (repeat for multiple) |
| `include_summary` | boolean | Include summary inline |
| `include_transcript` | boolean | Include transcript inline |
| `include_action_items` | boolean | Include action items inline |
| `calendar_invitees_domains[]` | string | Filter by invitee domain |
| `calendar_invitees_domains_type` | enum | `all`, `only_internal`, `one_or_more_external` |

**Response:** `{ items: [Meeting], next_cursor, limit }`

**Meeting object fields:** `recording_id`, `title`, `created_at`, `url`, `share_url`, `recorded_by` (name, email), `calendar_invitees` (name, email, is_external), `scheduled_start_time`, `recording_start_time`, `recording_end_time`, `transcript_language`

### Get Summary

```bash
curl -s "https://api.fathom.ai/external/v1/recordings/{recording_id}/summary" \
  -H "X-Api-Key: $FATHOM_API_KEY_AUTH"
```

Replace `{recording_id}` with the integer ID from the meetings list.

**Response:** `{ summary: { template_name, markdown_formatted } }`

### Get Transcript

```bash
curl -s "https://api.fathom.ai/external/v1/recordings/{recording_id}/transcript" \
  -H "X-Api-Key: $FATHOM_API_KEY_AUTH"
```

**Response:** `{ transcript: [{ speaker: { display_name }, text, timestamp }] }`

Each entry has a speaker name, what they said, and a `HH:MM:SS` timestamp.

### Fallback: Inline via List Meetings

If the standalone summary/transcript endpoints return 401 (some API key types don't have access), use the list endpoint with inline flags instead:

```bash
curl -s "https://api.fathom.ai/external/v1/meetings?include_transcript=true&include_summary=true&created_after=...&created_before=..." \
  -H "X-Api-Key: $FATHOM_API_KEY_AUTH"
```

This returns `transcript` and `default_summary` fields directly on each meeting object. Use date filters to narrow results to the target meeting.

## Workflows

### Quick Lookup

1. List recent meetings (add date filters as appropriate)
2. Present as a table: title, date, recording_id, participants
3. User picks a meeting by recording_id
4. Fetch transcript and/or Fathom summary — try standalone endpoints first, fall back to list with `include_transcript=true`/`include_summary=true` if 401
5. Synthesize a response based on what the user asked — use Claude's own analysis of the transcript when the user wants a fresh summary

### Transcript Search

1. List meetings with relevant filters
2. Fetch transcripts for candidate meetings
3. Search transcript content for what the user is looking for
4. Present findings with meeting context and timestamps

### Bulk Review

1. List meetings with `include_summary=true` and/or `include_transcript=true`
2. Present a structured overview of all returned meetings

### Pagination

When `next_cursor` is present in the response, inform the user there are more results available and let them ask for the next page. Pass the cursor value as `?cursor=VALUE` on the next request.

## Output Formatting

- **Meeting lists:** Structured table with title, date, recording_id, key participants
- **Summaries and transcripts:** Conversational format adapted to the user's question
- **Always show `recording_id`** so users can reference specific meetings in follow-up requests

## Error Handling

- **401 Unauthorized:** Tell the user to verify `FATHOM_API_KEY_AUTH` is set in their shell profile
- **429 Rate Limited:** Wait briefly and retry the request
- **Empty results:** Suggest the user adjust date filters or search criteria

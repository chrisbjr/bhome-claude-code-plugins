# Fathom Plugin

A [Claude Code plugin](https://docs.anthropic.com/en/docs/claude-code/plugins) for querying your [Fathom](https://fathom.video) meetings, transcripts, and summaries directly from the terminal.

## Skills

### `fathom:fathom-meetings`

Query the Fathom API to list meetings, fetch transcripts, and retrieve summaries. Triggered naturally when you ask about meetings, call recordings, or "what did we discuss".

**What it can do:**

- List recent meetings with participants and metadata
- Fetch full transcripts with speaker names and timestamps
- Retrieve Fathom-generated summaries
- Search across meeting transcripts for specific topics
- Bulk review meetings with inline summaries

## Setup

1. Get an API key from your [Fathom account settings](https://fathom.video/settings)
2. Set the environment variable:
   ```bash
   export FATHOM_API_KEY_AUTH="your-api-key"
   ```
3. Install the plugin:
   ```bash
   claude --plugin-dir ./fathom
   ```

## Usage

Once installed, just ask naturally:

- "What meetings did I have this week?"
- "Show me the transcript from yesterday's standup"
- "What did we discuss about the API redesign?"
- "Summarize my last 5 meetings"

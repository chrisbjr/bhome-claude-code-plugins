# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

# Claude Code Plugins

Marketplace repo for Claude Code plugins.

## Structure

- **Repo root**: Marketplace manifest (`.claude-plugin/marketplace.json`)
- **`fathom/`**: Fathom meeting intelligence plugin
  - `fathom/.claude-plugin/plugin.json` - Plugin manifest
  - `fathom/skills/<name>/SKILL.md` - Skills (each skill is a directory with a SKILL.md)

## Adding a New Skill

1. Create `<plugin>/skills/<skill-name>/SKILL.md`
2. Use frontmatter with `name`, `description`, and optionally `allowed-tools`
3. The skill becomes available as `/<plugin>:<skill-name>`

## Testing Locally

```bash
claude --plugin-dir ./fathom
```

## Conventions

- Skills follow the SKILL.md format with YAML frontmatter
- Use `${CLAUDE_PLUGIN_ROOT}` for path references in hooks

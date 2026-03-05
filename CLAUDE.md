# bhome - Claude Code Plugin

Personal Claude Code marketplace plugin for custom skills and tools.

## Structure

- **Repo root**: Marketplace manifest (`.claude-plugin/marketplace.json`)
- **`bhome/`**: The actual plugin directory
  - `bhome/.claude-plugin/plugin.json` - Plugin manifest
  - `bhome/skills/<name>/SKILL.md` - Skills (each skill is a directory with a SKILL.md)
  - `bhome/hooks/hooks.json` - Hook registrations
  - `bhome/scripts/` - Hook/skill scripts (create as needed)
  - `bhome/output-styles/` - Output style templates (create as needed)

## Adding a New Skill

1. Create `bhome/skills/<skill-name>/SKILL.md`
2. Use frontmatter with `name`, `description`, and optionally `allowed-tools`
3. The skill becomes available as `/bhome:<skill-name>`

## Testing Locally

```bash
claude --plugin-dir ./bhome
```

## Conventions

- Skills follow the SKILL.md format with YAML frontmatter
- Hook scripts must consume stdin, suppress exceptions, and exit 0
- Use `${CLAUDE_PLUGIN_ROOT}` for path references in hooks

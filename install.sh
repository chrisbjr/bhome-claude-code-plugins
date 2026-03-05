#!/usr/bin/env bash
set -euo pipefail

echo "=== bhome Claude Code Plugin Installer ==="
echo ""

# Check for claude CLI
if ! command -v claude &>/dev/null; then
  echo "Error: claude CLI not found. Install it first: https://docs.anthropic.com/en/docs/claude-code"
  exit 1
fi

# Install the plugin
echo "Installing bhome plugin..."
claude plugin install bhome@bhome

echo ""
echo "Done! The bhome plugin is now installed."
echo "Restart Claude Code to activate."

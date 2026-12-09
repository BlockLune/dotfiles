#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
PLUGIN_DIR="$SCRIPT_DIR/plugins/rex-vim-navigation"

if ! command -v herdr >/dev/null 2>&1; then
  curl -fsSL https://herdr.dev/install.sh | sh
  export PATH="$HOME/.local/bin:$PATH"
fi

chmod +x "$PLUGIN_DIR/navigate.sh"
herdr plugin link "$PLUGIN_DIR"
herdr plugin action list --plugin rex-vim-navigation

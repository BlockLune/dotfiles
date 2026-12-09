#!/usr/bin/env bash
#
# Seamless Ctrl+h/j/k/l navigation for Vim/Neovim -> herdr -> Rex.
#
# 1. If the focused herdr pane runs Vim/Neovim in the foreground, forward the
#    key chord so Neovim moves across its own splits (and handles edge handoff).
# 2. Otherwise move focus across herdr panes.
# 3. If herdr is already at an edge (changed == false) and running inside Rex,
#    hand focus off to Rex.

set -euo pipefail

dir="${1:?usage: navigate.sh <left|down|up|right>}"
herdr="${HERDR_BIN_PATH:-herdr}"
pane="${HERDR_PANE_ID:-}"

case "$dir" in
  left)  key="ctrl+h" ;;
  down)  key="ctrl+j" ;;
  up)    key="ctrl+k" ;;
  right) key="ctrl+l" ;;
  *) echo "navigate.sh: unknown direction: $dir" >&2; exit 2 ;;
esac

vim_re='^g?(view|l?n?vim?x?)(diff)?$'
passthrough_re="${HERDR_NAV_PASSTHROUGH_RE:-}"

forward=0
if [ -n "$pane" ] && command -v jq >/dev/null 2>&1; then
  if "$herdr" pane process-info --current 2>/dev/null \
    | jq -e --arg vim "$vim_re" --arg pass "$passthrough_re" \
        '.result.process_info.foreground_processes[]?.name
         | ascii_downcase
         | select(test($vim) or ($pass != "" and (try test($pass) catch false)))' >/dev/null 2>&1; then
    forward=1
  fi
fi

if [ "$forward" -eq 1 ]; then
  exec "$herdr" pane send-keys "$pane" "$key"
fi

focus_out="$("$herdr" pane focus --direction "$dir" --current 2>/dev/null || true)"
if command -v jq >/dev/null 2>&1; then
  if printf '%s' "$focus_out" | jq -e '.result.focus.changed == true' >/dev/null 2>&1; then
    exit 0
  fi
else
  exit 0
fi

# At a herdr outer edge: hand focus off to Rex if this herdr runs inside Rex.
if [ -z "${REX_BLOCK:-}" ] && [ -z "${REX_SESSION:-}" ] && [ "${TERM_PROGRAM:-}" != "rex" ]; then
  exit 0
fi

find_rex() {
  if [ -n "${REX_BIN_DIR:-}" ] && [ -x "${REX_BIN_DIR}/rex" ]; then
    printf '%s' "${REX_BIN_DIR}/rex"
    return 0
  fi
  if command -v rex >/dev/null 2>&1; then
    command -v rex
    return 0
  fi
  local app_rex="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
  if [ -x "$app_rex" ]; then
    printf '%s' "$app_rex"
    return 0
  fi
  return 1
}

rex_bin="$(find_rex || true)"
if [ -z "$rex_bin" ]; then
  exit 0
fi

# Prefer the config action that tracks whichever Rex session just forwarded
# Ctrl+h/j/k/l into herdr; strip inherited REX_BLOCK/REX_SESSION so a stale
# block from when herdr server started cannot cause rex CLI to reject the call.
if env -u REX_BLOCK -u REX_SESSION "$rex_bin" do herdr_edge_focus "direction=$dir" >/dev/null 2>&1; then
  exit 0
fi

if [ -n "${REX_BLOCK:-}" ] || [ -n "${REX_SESSION:-}" ]; then
  exec "$rex_bin" focus "$dir"
fi

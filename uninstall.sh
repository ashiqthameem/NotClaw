#!/bin/zsh
# Disconnects NotClaw from Claude Code, quits it, and moves the app to the Trash.
set -e
cd "${0:A:h}"
APP="$HOME/Applications/NotClaw.app"
/usr/bin/python3 -I Tools/hooks.py remove
pkill -f "$APP/Contents/MacOS/NotClaw" || true
if [ -d "$APP" ]; then
  mkdir -p "$HOME/.Trash"
  mv "$APP" "$HOME/.Trash/NotClaw $(date +%Y-%m-%d-%H%M%S).app"
  echo "Moved the app to the Trash."
fi

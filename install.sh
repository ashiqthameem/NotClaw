#!/bin/zsh
# Builds NotClaw, puts it in ~/Applications, and connects it to Claude Code.
#   --no-hooks   leave the Claude Code settings alone (the music and keyboard parts still work)
#   --no-open    don't start the app
set -e
cd "${0:A:h}"
[ "$(uname -m)" = arm64 ] || { echo "NotClaw needs a Mac with Apple silicon."; exit 1; }
xcode-select -p >/dev/null 2>&1 || { echo "Apple's command line tools are missing. Run: xcode-select --install"; exit 1; }
./build.sh
APP="$HOME/Applications/NotClaw.app"
if [ -e "$APP" ] && [ "$(defaults read "$APP/Contents/Info" CFBundleIdentifier 2>/dev/null)" != local.notclaw ]; then
  echo "$APP is a different app, so nothing was installed."; exit 1
fi
pkill -f "$APP/Contents/MacOS/NotClaw" || true
mkdir -p "$APP"
rsync -a --delete NotClaw.app/ "$APP/"
echo "Installed $APP"
(( ${@[(Ie)--no-hooks]} )) || /usr/bin/python3 -I Tools/hooks.py add
(( ${@[(Ie)--no-open]} )) || open "$APP"

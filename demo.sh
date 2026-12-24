#!/bin/zsh
# Plays every NotClaw feature in the notch, one at a time (about 2 min 40 s), then brings your normal app back.
cd "${0:A:h}"
[ -d NotClaw.app ] || ./build.sh || exit 1
APP="$HOME/Applications/NotClaw.app"
trap '[ ! -d "$APP" ] || open "$APP"' EXIT
pkill -f "$APP/Contents/MacOS/NotClaw"
NotClaw.app/Contents/MacOS/NotClaw --snapshots "${1:-$(mktemp -d)}" --tour

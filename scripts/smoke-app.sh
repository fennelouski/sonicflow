#!/bin/bash
# Checks that the built app opens and that every screen draws. Run scripts/build-app.sh first.
#   scripts/smoke-app.sh            saves a picture of every screen in every design to build/screens
#   scripts/smoke-app.sh --launch   first opens the app the normal way for 15 seconds, with your own library and devices
#   SONICFLOW_SCREENS_SIZE=900x640 scripts/smoke-app.sh   draws them at another window size (1280x720 otherwise)
#   SONICFLOW_SCREENS_MODE=light scripts/smoke-app.sh     draws them in light colors
# It fails if a text field has the wrong height for its font. That happens rarely, so to look harder, run the app itself:
#   SONICFLOW_SCREENS=/tmp/fields SONICFLOW_SCREENS_ROUNDS=12 build/SonicFlow.app/Contents/MacOS/SonicFlow   (two minutes, no pictures)
# The pictures are made on an empty library in that folder; your own library, settings and Stream Decks aren't touched.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/build/SonicFlow.app/Contents/MacOS/SonicFlow"
OUT="$PWD/build/screens"
# Setup, 4 designs of 12 screens, the Library with its line dragged, a click (10) and a reply (12, then 8 as it goes), then Send Feedback.
EXPECTED=81
[ -x "$APP" ] || { echo "No app at $APP. Run scripts/build-app.sh first."; exit 1; }

# Only a crash since this script began is this build's.
STARTED="$(mktemp)"; trap 'rm -f "$STARTED"' EXIT

crash_report() {
  sleep 5
  local report
  report="$(find "$HOME/Library/Logs/DiagnosticReports" -name 'SonicFlow*.ips' -newer "$STARTED" 2>/dev/null | tail -1 || true)"
  if [ -n "$report" ]; then echo "Crash report $report:"; head -c 20000 "$report"; echo; fi
}

if [ "${1:-}" = "--launch" ]; then
  echo "• Opening the app"
  "$APP" & PID=$!
  sleep 15
  if ! kill -0 "$PID" 2>/dev/null; then
    CODE=0; wait "$PID" || CODE=$?
    echo "The app quit within 15 seconds of opening (exit code $CODE)."
    crash_report
    exit 1
  fi
  kill "$PID"; wait "$PID" 2>/dev/null || true
fi

echo "• Opening every screen"
rm -rf "$OUT"
mkdir -p "$OUT"
SONICFLOW_SCREENS="$OUT" "$APP" & PID=$!
# About a second a screen; give up after three minutes.
( sleep 180; kill "$PID" 2>/dev/null ) >/dev/null 2>&1 & TIMER=$!
CODE=0; wait "$PID" || CODE=$?
kill "$TIMER" 2>/dev/null || true
LAST="$(tail -1 "$OUT/tour.log" 2>/dev/null || echo "no log: it stopped before the tour began")"
if [ "$CODE" != 0 ] || [ "$LAST" != "done" ]; then
  echo "The tour stopped at: $LAST (exit code $CODE)"
  crash_report
  exit 1
fi
COUNT="$(ls "$OUT"/*.png | wc -l | tr -d ' ')"
[ "$COUNT" = "$EXPECTED" ] || { echo "Expected $EXPECTED pictures, found $COUNT."; exit 1; }
echo "$COUNT screens drawn, in $OUT"

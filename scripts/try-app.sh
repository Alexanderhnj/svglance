#!/usr/bin/env bash
# Runs a debug build on sample files and checks that it does its job. The tests use this on older Macs.
#
#   scripts/try-app.sh <SVGlance.app> <folder for the pictures>
#
# It uses a made-up home folder, and never touches your own files or settings.
set -euo pipefail

APP="$1"
OUT="$2"
HOME_DIR="$(mktemp -d)/home"
mkdir -p "$OUT" "$HOME_DIR/Desktop" "$HOME_DIR/Pictures" "$HOME_DIR/Library/App"
star() { echo "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 64 64\"><path d=\"M32 6l8 18 20 2-15 13 4 19-17-10-17 10 4-19L4 26l20-2z\" fill=\"$1\"/></svg>" > "$2"; }
star white "$HOME_DIR/Desktop/white.svg"
star black "$HOME_DIR/Pictures/black.svg"
star white "$HOME_DIR/Library/App/not-ours.svg"
echo "<svg" > "$HOME_DIR/Pictures/broken.svg"

has_icon() { xattr "$1" | grep -q com.svglance.icon; }
wait_for_icon() {
  for _ in $(seq 1 60); do has_icon "$1" && return; sleep 0.5; done
  echo "No icon on $(basename "$1")" >&2; cat "$OUT/app.log" >&2; exit 1
}

echo "macOS $(sw_vers -productVersion), $(uname -m)"
# Settings given here only count for this run.
SVGLANCE_TEST_HOME="$HOME_DIR" "$APP/Contents/MacOS/SVGlance" -coversHome YES -welcomed YES -spaceShowsSVGs NO > "$OUT/app.log" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT

wait_for_icon "$HOME_DIR/Desktop/white.svg"
wait_for_icon "$HOME_DIR/Pictures/black.svg"
mkdir "$HOME_DIR/Later"
star white "$HOME_DIR/Later/new.svg"
wait_for_icon "$HOME_DIR/Later/new.svg"
sleep 2
if has_icon "$HOME_DIR/Library/App/not-ours.svg"; then echo "Library was not left alone" >&2; exit 1; fi
if has_icon "$HOME_DIR/Pictures/broken.svg"; then echo "A broken file got an icon" >&2; exit 1; fi
kill -0 $PID
echo "Icons work, also for new files"

if [[ "${PICTURES:-1}" == 1 ]]; then
  open "$HOME_DIR/Pictures"; sleep 3
  screencapture -x "$OUT/finder.png" || true
  for WINDOW in first folders; do
    SVGLANCE_TEST_HOME="$HOME_DIR" SVGLANCE_TEST_OPEN=$WINDOW "$APP/Contents/MacOS/SVGlance" -coversHome YES & OTHER=$!
    sleep 4; screencapture -x "$OUT/$WINDOW.png" || true; kill -0 $OTHER; kill $OTHER
  done
  open -a "$APP" "$HOME_DIR/Desktop/white.svg"; sleep 4
  screencapture -x "$OUT/viewer.png" || true
  # Which Quick Look macOS uses for SVGs: Apple's on white, or the extension in the app.
  (qlmanage -p "$HOME_DIR/Desktop/white.svg" >/dev/null 2>&1 & sleep 5; screencapture -x "$OUT/quick-look.png" || true; pkill qlmanage || true)
  pgrep -fl SVGlanceQuickLook || echo "macOS did not use the Quick Look extension"
fi

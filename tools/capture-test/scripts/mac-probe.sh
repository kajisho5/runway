#!/bin/bash
# Mac で、撮り方と操作を変えながら、守った動画が写るかを調べる。
#   scripts/mac-probe.sh native 実行ファイル 出力先 [--no-protect]
#   scripts/mac-probe.sh catalyst アプリ.app 出力先 [-noProtect]
set -uo pipefail
KIND="$1"; TARGET="$2"; OUT="$3"; EXTRA="${4:-}"
mkdir -p "$OUT"; N=0
HERE=$(cd "$(dirname "$0")/.." && pwd)

if [ "$KIND" = native ]; then
  mkfifo "$OUT/in"; "$TARGET" "$HERE/App/test.mp4" $EXTRA < "$OUT/in" > "$OUT/app.log" 2>&1 &
  exec 3> "$OUT/in"; NAME=$(basename "$TARGET")
else
  open -n "$TARGET" --args $EXTRA; NAME=CaptureTest
fi
sleep 9

shot() { N=$((N+1)); screencapture -x "$OUT/$N-$1.png"; echo "$(date +%T) 撮影 $N-$1" | tee -a "$OUT/steps.log"; }
ui() { osascript -e "tell application \"System Events\" to tell process \"$NAME\" to $1" 2>&1 | tail -1; }
hide() { if [ "$KIND" = native ]; then echo hide >&3; else ui 'set visible to false'; fi; }
unhide() { if [ "$KIND" = native ]; then echo unhide >&3; echo front >&3; else ui 'set visible to true'; ui 'set frontmost to true'; fi; }
mini() { if [ "$KIND" = native ]; then echo mini >&3; else ui 'set value of attribute "AXMinimized" of window 1 to true'; fi; }
demini() { if [ "$KIND" = native ]; then echo demini >&3; echo front >&3; else ui 'set value of attribute "AXMinimized" of window 1 to false'; ui 'set frontmost to true'; fi; }
front() { if [ "$KIND" = native ]; then echo front >&3; else ui 'set frontmost to true'; fi; }

shot launch
"$HERE/grab" "$OUT/$N-launch"
screencapture -x -v -V 4 "$OUT/video.mov"; echo "動画 exit=$?"
hide; sleep 6; shot hidden; unhide; sleep 4; shot unhide
mini; sleep 6; shot mini; demini; sleep 4; shot demini
open -a TextEdit; sleep 5; front; sleep 4; shot front
sudo pmset displaysleepnow; sleep 20; caffeinate -u -t 3; sleep 6; shot wake
"$HERE/grab" "$OUT/$N-wake"
sleep 60; shot long
if [ "$KIND" = native ]; then echo quit >&3; exec 3>&-; rm -f "$OUT/in"; else osascript -e 'tell application "CaptureTest" to quit' || pkill -x CaptureTest; fi
[ "$KIND" != native ] || cat "$OUT/app.log"

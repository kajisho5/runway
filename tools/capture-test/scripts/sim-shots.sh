#!/bin/bash
# シミュレーターで起動し、画面の並びと、落ちないことを確かめる。
# 取り込みから守れるかはシミュレーターでは分からない（preventsCapture を付けたレイヤーが描かれない）ので、実機で見る。
set -euo pipefail
APP="$1"
OUT="$2"
ID=com.seventhwell.GenbaTokei
mkdir -p "$OUT"

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = [d for runtime, ds in json.load(sys.stdin)["devices"].items() if "iOS" in runtime for d in ds]
picked = [d for d in devices if d["name"] == "iPhone 17 Pro Max"] or [d for d in devices if "Pro Max" in d["name"]]
if not picked: sys.exit("Pro Max のシミュレーターが無い")
print(picked[-1]["udid"])')
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"

shot() { xcrun simctl io "$UDID" screenshot "$OUT/$1.png"; }
start() { xcrun simctl terminate "$UDID" "$ID" 2>/dev/null || true; xcrun simctl launch "$UDID" "$ID" "$@"; sleep 7; }
alive() { xcrun simctl spawn "$UDID" launchctl list | grep -q "$ID" || { echo "::error::$1 でアプリが落ちた"; exit 1; }; }

start -noProtect
shot plain-1; sleep 2; shot plain-2
# 別のアプリに移って戻る。E と F は作り直しが動き、そのあとも動画が進むこと
xcrun simctl launch "$UDID" com.apple.Preferences; sleep 5
xcrun simctl launch "$UDID" "$ID"; sleep 4
shot back-1; sleep 2; shot back-2
alive plain

start
shot protected
alive protected

# 1回の撮影で通知が何回届くか（シミュレーターのメニューから撮る。操作の許可が無い環境では飛ばす）
open -a Simulator --args -CurrentDeviceUDID "$UDID"; sleep 12
if osascript -e 'tell application "System Events" to tell process "Simulator" to click menu item "Trigger Screenshot" of menu "Device" of menu bar 1'; then
  sleep 6; shot trigger
else
  echo "::notice::メニューから撮れなかった"
fi

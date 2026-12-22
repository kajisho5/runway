#!/bin/bash
# シミュレーターで起動し、画面の並びと、落ちないことを確かめる。
# 取り込みから守れるかはシミュレーターでは分からない（preventsCapture を付けたレイヤーが描かれない）ので、実機で見る。
set -euo pipefail
APP="$1"
OUT="$2"
ID=com.seventhwell.capturetest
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

shoot() {  # 名前 起動引数...
  local name="$1"; shift
  xcrun simctl terminate "$UDID" "$ID" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$ID" "$@"
  sleep 7
  xcrun simctl io "$UDID" screenshot "$OUT/$name-1.png"
  sleep 2
  xcrun simctl io "$UDID" screenshot "$OUT/$name-2.png"
  xcrun simctl spawn "$UDID" launchctl list | grep -q "$ID" || { echo "::error::$name でアプリが落ちた"; exit 1; }
}

shoot four-plain -noProtect
shoot four-protected
shoot only-B -noProtect -only B
shoot only-C -noProtect -only C
shoot only-D -noProtect -only D

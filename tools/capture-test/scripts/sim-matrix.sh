#!/bin/bash
# iOS のバージョンと機種を変えながら、シミュレーターで確かめる。
#   scripts/sim-matrix.sh 出力先 "18.6 iphone" "18.6 ipad" ...
# 1) XCUITest で iOS の中から画面を撮る（起動直後と、別のアプリから戻ったあと）
# 2) シミュレーターのメニューから本物のスクリーンショットを撮り、保存された写真と通知の回数を見る
set -uo pipefail
OUT="$1"; shift
mkdir -p "$OUT"
APP=$(ls -d build/Build/Products/Debug-iphonesimulator/CaptureTest.app)
RUN=$(ls build/Build/Products/*.xctestrun | head -1)
ID=com.seventhwell.GenbaTokei
SIMAPP="$(xcode-select -p)/Applications/Simulator.app"
FAILED=0

for pair in "$@"; do
  read -r version kind <<< "$pair"; label="$kind-$version"; echo "== $label"
  UDID=$(python3 - "$version" "$kind" <<'PY'
import json, subprocess, sys
version, kind = sys.argv[1:]
runtimes = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "-j"]))["runtimes"]
found = [r for r in runtimes if r["platform"] == "iOS" and r["isAvailable"] and (r["version"] + ".").startswith(version + ".") and "iPhone" not in r["identifier"]]
if not found: sys.exit(f"iOS {version} が無い")
want = "Pro Max" if kind == "iphone" else "iPad Pro 13"
types = [t for t in found[-1]["supportedDeviceTypes"] if want in t["name"]]
print(f"{types[0]['name']} / {found[-1]['name']}", file=sys.stderr)
print(subprocess.check_output(["xcrun", "simctl", "create", f"{kind}-{version}", types[0]["identifier"], found[-1]["identifier"]], text=True).strip())
PY
) || { FAILED=1; continue; }
  xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
  xcodebuild test-without-building -xctestrun "$RUN" -destination "id=$UDID" -resultBundlePath "$OUT/$label.xcresult" > "$OUT/$label-test.log" 2>&1
  grep -E 'Test Case.*(passed|failed)|error:|\*\* TEST' "$OUT/$label-test.log" | head -5
  mkdir -p "$OUT/$label"
  xcrun xcresulttool export attachments --path "$OUT/$label.xcresult" --output-path "$OUT/$label" > /dev/null || FAILED=1
  rm -rf "$OUT/$label.xcresult"

  xcrun simctl install "$UDID" "$APP"; xcrun simctl launch "$UDID" "$ID" > /dev/null; sleep 6
  if [ -d "$SIMAPP" ]; then
    open "$SIMAPP" --args -CurrentDeviceUDID "$UDID"; sleep 10
    osascript -e 'tell application "System Events" to tell process "Simulator" to click menu item "Trigger Screenshot" of menu 1 of menu bar item "Device" of menu bar 1' && sleep 12
    find "$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Media/DCIM" -name 'IMG_*.PNG' -newer "$OUT/$label-test.log" -exec cp {} "$OUT/$label/" \; 2>/dev/null
  fi
  # 画面そのもの（守った動画も見える）。通知が何回届いたかも、ここの記録で分かる
  xcrun simctl io "$UDID" screenshot "$OUT/$label/simctl.png" > /dev/null 2>&1
  [ -d "$SIMAPP" ] && { osascript -e 'tell application "Simulator" to quit' > /dev/null 2>&1; sleep 3; }
  xcrun simctl shutdown "$UDID"; xcrun simctl delete "$UDID"
  ls "$OUT/$label"
done
exit $FAILED

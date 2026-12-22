#!/bin/bash
# B と C が途中から写るようになる条件を、1つずつ変えて調べる。
# シミュレーターでは preventsCapture が効いている間は B と C が空白、効かなくなると動画が見えるはずなので、それを見分けに使う。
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
DATA=$(xcrun simctl get_app_container "$UDID" "$ID" data)

begin() { NAME="$1"; N=0; shift; echo "== $NAME"; xcrun simctl terminate "$UDID" "$ID" 2>/dev/null || true
  rm -f "$DATA/Documents/log.txt"; xcrun simctl launch "$UDID" "$ID" "$@" >/dev/null; sleep 6; shot; }
shot() { xcrun simctl io "$UDID" screenshot "$OUT/$NAME-$N.png" >/dev/null 2>&1; echo "(撮影 $N)" >> "$DATA/Documents/log.txt"; N=$((N+1)); }
tell() { echo "$1" > "$DATA/Documents/cmd"; sleep 3; }
away() { xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null; sleep "$1"; }
back() { xcrun simctl launch "$UDID" "$ID" >/dev/null; sleep 4; }
end() { cp "$DATA/Documents/log.txt" "$OUT/$NAME.log"; }

begin stop; tell stop; shot; tell resume; shot; end
begin flush; tell flush; shot; end
begin away-short; away 4; back; shot; away 4; back; shot; end
begin away-long; away 60; back; shot; end
begin stop-away; tell stop; away 8; back; tell resume; shot; end
begin away-reapply -recover reapply; away 8; back; shot; tell reapply; shot; end
begin away-recreate -recover recreate; away 8; back; shot; tell recreate; shot; end

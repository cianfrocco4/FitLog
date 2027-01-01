#!/usr/bin/env bash
# Local Watch UI tests (Digital Crown + App Store screenshot export). Not part of ios-ci / FitLogPR.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

WATCH_UDID="${WATCH_UDID:-}"
if [[ -z "$WATCH_UDID" ]]; then
  WATCH_DEVICE="${WATCH_DEVICE:-Apple Watch Ultra 4 (49mm)}"
  WATCH_UDID="$(xcrun simctl list devices available -j | python3 -c "
import json, sys
name = sys.argv[1]
data = json.load(sys.stdin)
for runtime, devices in data.get('devices', {}).items():
    if 'watch' not in runtime.lower():
        continue
    for dev in devices:
        if dev.get('isAvailable') is False:
            continue
        if dev.get('name') == name:
            print(dev['udid'])
            raise SystemExit(0)
" "$WATCH_DEVICE")"
fi
if [[ -z "$WATCH_UDID" ]]; then
  echo "Could not find simulator: $WATCH_DEVICE" >&2
  exit 1
fi

EXPORT_DIR="${FITLOG_WATCH_SCREENSHOT_DIR:-$ROOT/fastlane/screenshots/watch}"
mkdir -p "$EXPORT_DIR"

export FITLOG_WATCH_SCREENSHOT_DIR="$EXPORT_DIR"

xcodebuild test \
  -project FitLog.xcodeproj \
  -scheme FitLogWatch \
  -configuration Debug \
  -destination "id=$WATCH_UDID" \
  -only-testing:FitLogWatchUITests \
  CODE_SIGNING_ALLOWED=NO

echo "Watch screenshots (if export test ran): $EXPORT_DIR"
for name in 01-watch-current-set-crown.png 02-watch-rest-countdown.png 03-watch-log-confirmation.png; do
  if [[ -f "$EXPORT_DIR/$name" ]]; then
    sips -g pixelWidth -g pixelHeight -g hasAlpha "$EXPORT_DIR/$name"
  fi
done
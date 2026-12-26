#!/bin/bash
# Runs the app in the iPhone simulator with the test song and saves screenshots, to check the design.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen

phone=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
found = [d["udid"] for runtime, ds in sorted(json.load(sys.stdin)["devices"].items()) if "iOS" in runtime for d in ds if d["name"].startswith("iPhone") and "Pro" in d["name"] and "Max" not in d["name"]]
print(found[-1])')
xcrun simctl bootstatus "$phone" -b
xcodebuild build -quiet -project LirikMobil.xcodeproj -scheme LirikMobil -configuration Debug \
  -destination "id=$phone" -derivedDataPath build-sim CODE_SIGNING_ALLOWED=NO
xcrun simctl install "$phone" build-sim/Build/Products/Debug-iphonesimulator/LirikMobil.app
xcrun simctl privacy "$phone" grant location com.lirikmobil.app

mkdir -p screenshots
shoot() {  # name, seconds to wait, launch arguments
  local name=$1 wait=$2; shift 2
  xcrun simctl terminate "$phone" com.lirikmobil.app 2>/dev/null || true
  xcrun simctl launch "$phone" com.lirikmobil.app "$@"
  sleep "$wait"
  xcrun simctl io "$phone" screenshot "screenshots/$name.png"
  sips -Z 1100 -s format jpeg "screenshots/$name.png" --out "screenshots/$name.jpg" >/dev/null
  rm "screenshots/$name.png"
}
shoot 1-welcome 8
shoot 2-playing 14 -demo YES
xcrun simctl launch "$phone" com.apple.mobilesafari >/dev/null; sleep 4
xcrun simctl io "$phone" screenshot screenshots/3-island.png
sips -Z 1100 -s format jpeg screenshots/3-island.png --out screenshots/3-island.jpg >/dev/null; rm screenshots/3-island.png
shoot 4-settings 8 -settings YES

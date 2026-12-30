#!/bin/bash
# Builds Laju.ipa on a Mac. Unsigned on purpose: Sideloadly signs it with your own Apple ID.
# Everything runs even when a part fails, so one build shows all the mistakes.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p pictures
failed=0
report() { grep -E 'error:|warning: unre|XCTAssert|failed \(|Executed' "$1" | sort -u | head -80; }

echo "== Tests"
PICTURES="$PWD/pictures" swift test --package-path LajuKit > tests.log 2>&1 || failed=1
report tests.log

echo "== App"
command -v xcodegen >/dev/null || brew install xcodegen >/dev/null 2>&1
xcodegen --quiet
xcodebuild build -project Laju.xcodeproj -scheme Laju -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > build.log 2>&1 || { failed=1; report build.log; }

app=build/Build/Products/Release-iphoneos/Laju.app
if [ -d "$app/PlugIns/LajuWidget.appex" ]; then
  rm -rf Payload Laju.ipa; mkdir Payload; cp -R "$app" Payload/; zip -qry Laju.ipa Payload
  ls -l Laju.ipa
fi
exit $failed

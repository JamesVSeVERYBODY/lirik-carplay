#!/bin/bash
# Builds LirikMobil.ipa on a Mac. Used by GitHub Actions and Codemagic.
# Unsigned on purpose: Sideloadly signs it with your own Apple ID.
set -euo pipefail
cd "$(dirname "$0")/.."

swift test --package-path LirikCore

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen

xcodebuild build \
  -project LirikMobil.xcodeproj \
  -scheme LirikMobil \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

app=build/Build/Products/Release-iphoneos/LirikMobil.app
test -d "$app/PlugIns/LirikWidget.appex"
rm -rf Payload LirikMobil.ipa
mkdir Payload
cp -R "$app" Payload/
zip -qry LirikMobil.ipa Payload

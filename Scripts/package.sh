#!/bin/bash
# 构建无签名设备包。此脚本不签名、不安装，不读 Apple 账户或配对文件。
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
derived="${DERIVED_DATA:-$PWD/build/DerivedData}"
xcodebuild -project BetterGITouch.xcodeproj -scheme BetterGITouch \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$derived" -jobs 1 ARCHS=arm64 \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO build
app="$derived/Build/Products/Release-iphoneos/BetterGITouch.app"
test -f "$app/BetterGITouch"
test -f "$app/BetterGITouch_TouchCore.bundle/InnerScreen.json"
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
trap 'rm -r "$stage"' EXIT
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/BetterGITouch.app"
out="$PWD/build/BetterGITouch-unsigned.ipa"
ditto -c -k --norsrc --keepParent "$stage/Payload" "$stage/output.ipa"
unzip -tq "$stage/output.ipa"
mv "$stage/output.ipa" "$out"
shasum -a 256 "$out"

#!/bin/bash
# 构建无签名设备包。此脚本不签名、不安装，不读 Apple 账户或配对文件。
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
python3 Scripts/prepare_pickup_lists.py
bash Scripts/build_recovery.sh iphoneos
derived="${DERIVED_DATA:-$PWD/build/DerivedData}"
xcodebuild -project BetterGI-iOS.xcodeproj -scheme BetterGI-iOS \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$derived" -jobs 1 ARCHS=arm64 \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO build
products="$derived/Build/Products/Release-iphoneos"
app="$products/BetterGI-iOS.app"
bundle="BetterGIForiOS_TouchCore.bundle"
test -f "$app/BetterGI-iOS"
extension="$app/PlugIns/BetterGILive.appex"
test -x "$extension/BetterGILive"
test "$(plutil -extract CFBundleVersion raw -o - "$extension/Info.plist")" = "$(plutil -extract CFBundleVersion raw -o - "$app/Info.plist")"
test "$(plutil -extract NSSupportsLiveActivities raw -o - "$app/Info.plist")" = true
for file in Core/Resources/*.json; do
  cmp "$file" "$products/$bundle/$(basename "$file")"
done
cmp LICENSE "$app/LICENSE"
cmp Vendor/Poki/NOTICE.md "$app/NOTICE.md"
cmp Vendor/DeviceRecovery/Recovery-Licenses.txt "$app/Recovery-Licenses.txt"
cmp Vendor/BetterGI/GPL-3.0.txt "$app/GPL-3.0.txt"
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
trap 'rm -r "$stage"' EXIT
mkdir "$stage/Payload"
staged="$stage/Payload/BetterGI-iOS.app"
ditto "$app" "$staged"
# Xcode 增量构建偶尔只更新 SwiftPM 的独立资源包，App 内仍是旧副本。
if test -d "$staged/$bundle"; then mv "$staged/$bundle" "$stage/old.bundle"; fi
ditto "$products/$bundle" "$staged/$bundle"
for file in Core/Resources/*.json; do
  cmp "$file" "$staged/$bundle/$(basename "$file")"
done
out="$PWD/build/BetterGI-iOS-unsigned.ipa"
ditto -c -k --norsrc --keepParent "$stage/Payload" "$stage/output.ipa"
unzip -tq "$stage/output.ipa"
mv "$stage/output.ipa" "$out"
shasum -a 256 "$out"

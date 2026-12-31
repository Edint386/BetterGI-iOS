#!/bin/bash
# Build only the on-device recovery bridge. Does not install toolchains or change the phone.
set -euo pipefail
cd "$(dirname "$0")/.."
export GIT_TERMINAL_PROMPT=0
revision=89702099f4d7552f704f93b4526756abda319ceb
cache="$PWD/build/DeviceRecovery"
vendor="$PWD/Vendor/DeviceRecovery"
src="$cache/source"
sdk=${1:-iphoneos}
case "$sdk" in
  iphoneos) triple=aarch64-apple-ios ;;
  iphonesimulator) triple=aarch64-apple-ios-sim ;;
  *) echo "Use iphoneos or iphonesimulator" >&2; exit 2 ;;
esac
out="$cache/$sdk"
mkdir -p "$out"
digest=$({ shasum -a 256 Scripts/build_recovery.sh Core/Resources/DeveloperImage.json Vendor/DeviceRecovery/{Cargo.toml,Cargo.lock,*.patch,Bridge.h,src/*.rs}; } | shasum -a 256 | awk '{print $1}')
if [ -s "$out/libbgi_recovery.a" ] && [ -f "$out/stamp" ] && [ "$(cat "$out/stamp")" = "$digest" ] &&
   (cd "$out" && shasum -a 256 -sc lib.sha256); then
    echo "DeviceRecovery ($sdk) is current."
    exit 0
fi
command -v cargo >/dev/null || { echo 'Install Rust using rustup. See README.md.' >&2; exit 1; }
patches=("$vendor/idevice-ddi-tss-transport.patch" "$vendor/apple-https.patch")
if [ ! -e "$src" ]; then
    scratch=$(mktemp -d "$cache/idevice.XXXXXXXX")
    trap 'rm -r "$scratch"' EXIT
    git init -q "$scratch/source"
    git -C "$scratch/source" fetch -q --depth 1 https://github.com/jkcoxson/idevice.git "$revision"
    git -C "$scratch/source" checkout -q --detach FETCH_HEAD
    for patch in "${patches[@]}"; do git -C "$scratch/source" apply "$patch"; done
    mv "$scratch/source" "$src"
fi
test "$(git -C "$src" rev-parse HEAD)" = "$revision"
# Compare with a throwaway index to detect extra changes or partial patch sets without resetting files.
index=$(mktemp -d "$cache/index.XXXXXXXX")
(
    cd "$src"
    export GIT_INDEX_FILE="$index/expected"
    git read-tree "$revision"
    for patch in "${patches[@]}"; do git apply --cached "$patch"; done
    git diff --quiet -- || { echo 'Cached idevice sources differ from the pinned revision and patches.' >&2; exit 1; }
    test -z "$(git ls-files --others --exclude-standard -- idevice)"
)
rm "$index/expected"
rmdir "$index"
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$cache/target}
export IPHONEOS_DEPLOYMENT_TARGET=18.0
export SDKROOT="$(xcrun --sdk "$sdk" --show-sdk-path)"
cargo build --release --locked --target "$triple" --manifest-path "$vendor/Cargo.toml" -j "${CARGO_BUILD_JOBS:-2}"
cp "$CARGO_TARGET_DIR/$triple/release/libbgi_recovery.a" "$out/library.tmp"
mv "$out/library.tmp" "$out/libbgi_recovery.a"
(cd "$out" && shasum -a 256 libbgi_recovery.a > lib.sha256)
echo "$digest" > "$out/stamp"

#!/bin/bash
# 本地回放，不会安装应用或发出触摸。模拟器模式需先构建 TouchProbe。
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
sim=""
if [[ "${1:-}" == "--simulator" ]]; then
    sim="${2:?请指定已启动的专用模拟器 UDID}"
    products="$(cd "${3:?请指定 TouchProbe 构建产物目录}" && pwd)"
    shift 3
fi
if [[ "$#" -eq 0 ]]; then
    echo "用法 bash Scripts/benchmark_choices.sh [--simulator UDID products] 单条选项截图..." >&2
    exit 2
fi
if [[ -z "${sim:-}" ]]; then
    (cd "$root" && swift build -c release -j 1)
    bin="$root/.build/release"
    swiftc -O -I "$bin" -L "$bin" -lTouchCore "$root/Scripts/ChoiceBench.swift" -o "$bin/choice-bench"
    "$bin/choice-bench" "$@"
else
    test -f "$products/TouchCore.o"
    tmp="$(mktemp -d)"
    trap 'rm -r "$tmp"' EXIT
    ditto "$products/BetterGIForiOS_TouchCore.bundle" "$tmp/BetterGIForiOS_TouchCore.bundle"
    sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
    xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$(uname -m)-apple-ios18.0-simulator" \
        -O -I "$products" "$products/TouchCore.o" "$root/Scripts/ChoiceBench.swift" -o "$tmp/choice-bench"
    inputs=()
    for image in "$@"; do
        path="$tmp/sample-${#inputs[@]}.png"
        cp "$image" "$path"
        inputs+=("$path")
    done
    xcrun simctl spawn "$sim" "$tmp/choice-bench" "${inputs[@]}"
fi

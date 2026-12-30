#!/bin/bash
# 用法 bash Scripts/benchmark_dialogue.sh <六张横屏截图所在目录>
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
screens="$(cd "${1:?请提供本地内屏截图目录}" && pwd)"
cd "$root"
swift build -c release -j 2
bin="$root/.build/release"
swiftc -O -I "$bin" -L "$bin" -lTouchCore Scripts/DialogueBench.swift -o "$bin/bench"
"$bin/bench" "$screens" "${DESKTOP_FIXTURES:-$root/../tests/fixtures}"

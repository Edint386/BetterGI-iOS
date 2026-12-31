#!/bin/bash
# 本地回放，使用指定目录中的 9 个必需样本和可选剧情图。不会启动游戏、模拟器或真机。
set -euo pipefail
if [ "$#" -ne 1 ]; then
    echo "用法 bash Scripts/check_cloud.sh 云原神样本目录" >&2
    exit 2
fi
samples="$(cd "$1" && pwd)"
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
field=("$samples/outer.png" "$samples/inner.png" "$samples"/IMG_945{2,3,4,6,7}.PNG)
menu="$samples/guild.jpg"
other="$samples/other.jpg"
for name in "${field[@]}" "$menu" "$other"; do
    if [ ! -s "$name" ]; then
        echo "缺少样本 $(basename "$name")" >&2
        exit 2
    fi
done

python3 Scripts/prepare_pickup_lists.py
swift build -c release -j 1
bin="$(swift build -c release --show-bin-path)"
flags=(-O -I "$bin" -L "$bin" -lTouchCore)
for suite in FieldBench GuildBench DailyBench PickupStackBench ReactionBench LiveBench WorldTextBench; do
    swiftc "${flags[@]}" "Scripts/$suite.swift" -o "$bin/$suite"
done
swiftc "${flags[@]}" -parse-as-library QA/Fixture/DailyScreens.swift Scripts/PanelBench.swift -o "$bin/PanelBench"

"$bin/FieldBench" "${field[@]}"
"$bin/GuildBench" "$menu" "$other"
"$bin/DailyBench" "$menu" "$other" "${field[4]}" "${field[3]}"
"$bin/PickupStackBench" "${field[4]}" "${field[3]}"
"$bin/PanelBench" "$menu" "${field[3]}"
BASELINE=0 "$bin/ReactionBench" "${field[@]}" "$menu" "$other"
"$bin/LiveBench" "$samples"
"$bin/WorldTextBench"
echo "云原神本地回放通过"

"""可选本地样本回归。只读取指定目录，输出判断结果，不复制截图。"""
import argparse
from pathlib import Path
import os
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def replay(paths, **env):
    output = subprocess.check_output(
        [str(ROOT / ".build/debug/touch-replay"), *map(str, paths)],
        text=True, cwd=ROOT, env=dict(os.environ, **env),
    )
    print(output, end="")
    return [line.split()[2] for line in output.splitlines() if "ms " in line]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inner", type=Path, help="包含 IMG_9419.PNG 至 IMG_9424.PNG 的 2853×2007 本地原图目录")
    parser.add_argument("--pickup", type=Path, help="Paimon 的 probe-core/tests/fixtures/pickup 目录")
    parser.add_argument("--teleport", type=Path, help="Paimon 的 probe-core/tests/fixtures/teleport 目录")
    args = parser.parse_args()
    if not (args.inner or args.pickup or args.teleport):
        parser.error("请选择 --inner、--pickup 或 --teleport")
    subprocess.run(["swift", "build", "-j", "1"], cwd=ROOT, check=True)
    if args.inner:
        images = [args.inner.resolve() / f"IMG_{n}.PNG" for n in range(9419, 9425)]
        for size in ("0", "1"):
            actions = replay(images, LIVE_SIZE=size, CHOOSE="0", PICK_ONLY="0")
            if actions != ["skip", "advance", "advance", "skip", "advance", "advance"]:
                raise SystemExit("内屏识别结果不符合标注")
        if replay(images[:1], LIVE_SIZE="1", CHOOSE="1", PICK_ONLY="0") != ["choose"]:
            raise SystemExit("开启选项后未正确命中单条普通对白")
        black = args.inner.resolve() / "IMG_9432.PNG"
        if black.is_file():
            for size in ("0", "1"):
                if replay([black], LIVE_SIZE=size, CHOOSE="0", PICK_ONLY="0") != ["intertitle"]:
                    raise SystemExit("未命中黑幕继续提示")
    if args.teleport:
        directory = args.teleport.resolve()
        images = sorted(f for f in directory.glob("*") if f.suffix in (".jpg", ".png") and "-mini" not in f.name)
        images.extend(sorted((directory / "phone-run").glob("*-screen.jpg")))
        if len(images) != 24:
            raise SystemExit("需要 9 张单帧和 15 张连续传送样本")
        actions = replay(["--pages", *images], LIVE_SIZE="1")
        expected = ["teleport" if p.name in ("map-detail.png", "554258496-screen.jpg") else "skip" for p in images]
        if actions != expected:
            print("不一致", [(p.name,a,e) for p,a,e in zip(images, actions, expected) if a != e])
            raise SystemExit("传送回放不符合标注")
    if args.pickup:
        images = [args.pickup.resolve() / name for name in
                  ("seed-prompt.jpg", "unknown-label.jpg", "obtained.jpg", "no-resource.jpg")]
        if replay(images, PICK_ONLY="1") != ["pickup", "skip", "skip", "skip"]:
            raise SystemExit("触屏拾取回放不符合标注")
        frames = sorted((args.pickup.resolve() / "phone-run").glob("*-screen.jpg"))
        output = subprocess.check_output([str(ROOT / ".build/debug/touch-replay"), "--sequence", "0.0677", "0.059",
                                          *map(str, frames)], text=True, env=dict(os.environ, PICK_ONLY="1"))
        print(output, end="")
        if "离线回放 21 帧，拟点击 1 次" not in output:
            raise SystemExit("连续回放触发次数异常")


if __name__ == "__main__":
    main()

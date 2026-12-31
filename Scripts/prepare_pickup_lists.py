"""Prepare pinned BetterGI.Assets.Other pickup lists for a local build."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile


RESOURCES = Path(__file__).resolve().parents[1] / "Core" / "Resources"
REVISION = "1cfb40f052134a0f0ac6b7261dcdb7e2d52c2388"
BASE = (f"https://raw.githubusercontent.com/babalae/bettergi-libraries/{REVISION}/"
        "BetterGI.Assets.Other/Assets/Config/Pick")
LISTS = {
    "white": ("BetterGIDrops.json", "2f650d1f8ebdd8a6bbe5abcbb705e7066c9cb7da02f46f040f740d8b94200fd8"),
    "black": ("BetterGIDeny.json", "0bcb7bccb9e61ae002a14621940dda7fc61c6f21594de18f3fd2f157d30d1930"),
    "fuzzy_white": ("BetterGIFuzzy.json", "c9bcf641309f6663dcdd74122807aa5a61aa416bae5db38e61baaf468d777899"),
}
DROPS_SHA = "36719fbe6c3bccc21614a15162810e221eeec116e3da8b719a1836c7c5169fbd"
EXCLUDED = {"调查", "拾取", "观景点", "普通的宝箱", "精致的宝箱", "珍贵的宝箱", "华丽的宝箱", "奇馈宝箱", "异色结晶石"}


def verify(data, digest, name):
    if hashlib.sha256(data).hexdigest() != digest:
        raise SystemExit(f"{name} 校验失败。请核对版本，现有文件不会被覆盖。")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, help="离线使用上游 Assets/Config/Pick 目录")
    parser.add_argument("--check", action="store_true", help="仅检查已生成的文件，不联网或写入")
    args = parser.parse_args()
    pending = {}
    for key, (output, source_sha) in LISTS.items():
        dest = RESOURCES / output
        digest = DROPS_SHA if key == "white" else source_sha
        if dest.is_file():
            verify(dest.read_bytes(), digest, output)
            continue
        if args.check:
            raise SystemExit(f"缺少 {output}，先运行 python3 Scripts/prepare_pickup_lists.py")
        name = f"default_pick_{key}_lists.json"
        if args.source:
            raw = (args.source / name).read_bytes()
        else:
            raw = subprocess.check_output([
                "curl", "--disable", "--fail", "--silent", "--show-error", "--proto", "=https",
                "--max-time", "45", "--retry", "2", f"{BASE}/{name}",
            ])
        verify(raw, source_sha, name)
        if key == "white":
            names = sorted(set(json.loads(raw)) - EXCLUDED)
            raw = (json.dumps(names, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
        verify(raw, digest, output)
        pending[dest] = raw

    # Check every input before writing. Repeated builds reuse verified local files.
    if pending:
        with tempfile.TemporaryDirectory(dir=RESOURCES.parent, prefix=".pickup-") as folder:
            for dest, data in pending.items():
                tmp = Path(folder) / dest.name
                tmp.write_bytes(data)
                tmp.replace(dest)
    print("BetterGI 拾取名单已校验")


if __name__ == "__main__":
    main()

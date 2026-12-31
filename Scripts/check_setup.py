"""在专用 Duo 模拟器验证真实的 Poki 只读会话和音频生命周期。不会安装到真机。"""
from pathlib import Path
import argparse
import json
import os
import subprocess
import time

BUNDLE = "com.edint.BetterGITouch.Probe"


def command(*args, **kwargs):
    return subprocess.check_output(["xcrun", *args], text=True, **kwargs).strip()


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("simulator", help="已启动的专用模拟器 UDID")
    cli.add_argument("products", type=Path, help="TouchProbe 构建目录")
    cli.add_argument("--location", action="store_true", help="仅在专用模拟器上为 QA 应用模拟始终授权，结束后重置")
    args = cli.parse_args()
    sim = args.simulator
    groups = json.loads(command("simctl", "list", "devices", "available", "-j"))["devices"]
    if not any(d["udid"] == sim and d["state"] == "Booted" for group in groups.values() for d in group):
        raise SystemExit("请指定已启动的专用模拟器")
    command("simctl", "install", sim, str(args.products / "TouchProbe.app"))
    root = Path(command("simctl", "get_app_container", sim, BUNDLE, "data"))
    path = root / "Documents/readiness.log"
    path.unlink(missing_ok=True)
    sdk = command("--sdk", "iphonesimulator", "--show-sdk-platform-path")
    env = dict(os.environ, SIMCTL_CHILD_TOUCH_SETUP_QA="1", SIMCTL_CHILD_POKI_SIMULATOR_DEVELOPER_DIR=sdk + "/Developer")
    if args.location:
        env["SIMCTL_CHILD_TOUCH_SETUP_LOCATION_QA"] = "1"
    switched = False
    end = time.monotonic() + 230
    prior = ""
    try:
        if args.location:
            command("simctl", "privacy", sim, "grant", "location-always", BUNDLE)
        command("simctl", "launch", "--terminate-running-process", sim, BUNDLE, env=env)
        while time.monotonic() < end:
            text = path.read_text() if path.exists() else ""
            if text != prior:
                print(text[len(prior):].strip(), flush=True)
                prior = text
            if "FAIL" in text:
                raise SystemExit(1)
            if "audio-live" in text and not switched:
                command("simctl", "launch", sim, "com.apple.Preferences")
                switched = True
            if switched and "PASS stopped" in text:
                return
            time.sleep(0.5)
        raise SystemExit("未收到完整的后台状态与清理回执")
    finally:
        subprocess.run(["xcrun", "simctl", "terminate", sim, BUNDLE], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if args.location:
            command("simctl", "privacy", sim, "reset", "location-always", BUNDLE)


if __name__ == "__main__":
    main()

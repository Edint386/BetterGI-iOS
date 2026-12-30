"""隔离模拟器联调。只安装本项目两个测试应用，验证跨应用点击和接收方计数。"""
from pathlib import Path
import argparse
import json
import os
import subprocess
import time

PROBE = "com.edint.BetterGITouch.Probe"
FIXTURE = "com.edint.BetterGITouch.Sample"


def sim(*args, env=None):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True, env=env).strip()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("udid", help="专用且已启动的 iOS 模拟器 UDID")
    parser.add_argument("products", type=Path, help="Debug-iphonesimulator 目录")
    args = parser.parse_args()
    device = args.udid
    devices = json.loads(sim("list", "devices", "available", "-j"))["devices"]
    if not any(d["udid"] == device and d["state"] == "Booted" for group in devices.values() for d in group):
        raise SystemExit("未找到指定的已启动模拟器")
    for app in ["TouchFixture", "TouchProbe"]:
        sim("install", device, str(args.products / (app + ".app")))
    probe = Path(sim("get_app_container", device, PROBE, "data")) / "Documents" / "probe.txt"
    events = Path(sim("get_app_container", device, FIXTURE, "data")) / "Documents" / "events.txt"
    for path in [probe, events]:
        path.unlink(missing_ok=True)
    sim("launch", "--terminate-running-process", device, FIXTURE)
    time.sleep(2)
    root = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-platform-path"], text=True).strip()
    env = dict(os.environ, SIMCTL_CHILD_POKI_SIMULATOR_DEVELOPER_DIR=root + "/Developer")
    sim("launch", "--terminate-running-process", device, PROBE, env=env)
    deadline = time.monotonic() + 300
    switched = False
    last = ""
    while time.monotonic() < deadline:
        text = probe.read_text() if probe.exists() else ""
        if text != last:
            print(text[len(last):].strip(), flush=True)
            last = text
        if not switched and "切换到原神" in text:
            sim("launch", device, FIXTURE)
            switched = True
            deadline = time.monotonic() + 65
        if events.exists():
            lines = events.read_text().strip().splitlines()
            if any("miss" in line for line in lines):
                raise SystemExit("点位偏移 " + str(lines))
            if len(lines) >= 2:
                time.sleep(1)
                actual = events.read_text().strip().splitlines()
                print("接收方", actual)
                if len(actual) == 2 and actual[0].startswith("1 hit ") and actual[1].startswith("2 hit "):
                    return
                raise SystemExit("接收方事件异常")
        if any(word in text for word in ["已停止", "未建立", "不可用", "已结束", "等待切换到游戏超时"]):
            break
        time.sleep(0.3)
    raise SystemExit("尚未验证两次跨应用触控。请检查模拟器的开发者框架、运行权限及日志。")


if __name__ == "__main__":
    main()

"""隔离模拟器联调。只安装本项目两个测试应用，验证跨应用点击和接收方计数。"""
from pathlib import Path
import argparse
import json
import os
import subprocess
import shutil
import time

PROBE = "com.edint.BetterGITouch.Probe"
FIXTURE = "com.edint.BetterGITouch.Sample"


def sim(*args, env=None):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True, env=env).strip()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("udid", help="专用且已启动的 iOS 模拟器 UDID")
    parser.add_argument("products", type=Path, help="Debug-iphonesimulator 目录")
    parser.add_argument("--inner", type=Path, help="仅模拟器，临时载入同一组 2853×2007 横屏剧情图")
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
    try:
        check_taps(args, device, probe, events)
    finally:
        for target in (PROBE, FIXTURE):
            subprocess.run(["xcrun", "simctl", "terminate", device, target],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if args.inner:
            for n in (9419, 9420, 9421, 9423, 9424):
                (events.parent / f"IMG_{n}.PNG").unlink(missing_ok=True)


def check_taps(args, device, probe, events):
    launch_env = dict(os.environ)
    if args.inner:
        launch_env["SIMCTL_CHILD_TOUCH_INNER_QA"] = "1"
        for n in (9419, 9420, 9421, 9423, 9424):
            file = f"IMG_{n}.PNG"
            shutil.copyfile(args.inner / file, events.parent / file)
    sim("launch", "--terminate-running-process", device, FIXTURE, env=launch_env)
    time.sleep(2)
    root = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-platform-path"], text=True).strip()
    env = dict(launch_env, SIMCTL_CHILD_POKI_SIMULATOR_DEVELOPER_DIR=root + "/Developer")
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
            sim("launch", device, FIXTURE, env=launch_env)
            switched = True
            deadline = time.monotonic() + 65
        if events.exists():
            lines = events.read_text().strip().splitlines()
            if any("miss" in line for line in lines):
                raise SystemExit("点位偏移 " + str(lines))
            if args.inner:
                if len(lines) == 4 and "4 已发送" in text and "有剧情选项" in text:
                    # 接收端收到最后一次手势后必须保持分支页，至少两次读帧都拒绝点击。
                    branch_frames = [line for line in text.splitlines() if "/4 有剧情选项" in line]
                    if len(branch_frames) >= 2:
                        print("接收方", lines)
                        print("分支停下", len(branch_frames))
                        return
                if len(lines) > 4:
                    raise SystemExit("分支发生额外点击")
            elif len(lines) >= 2:
                time.sleep(1)
                actual = events.read_text().strip().splitlines()
                print("接收方", actual)
                if len(actual) == 2 and actual[0].startswith("1 hit ") and actual[1].startswith("2 hit "):
                    return
                raise SystemExit("接收方事件异常")
        if any(word in text for word in ["已停止", "未建立", "不可用", "已结束", "等待切换到游戏超时"]):
            break
        time.sleep(0.3)
    raise SystemExit("尚未验证本轮跨应用触控。请检查模拟器的开发者框架、运行权限及日志。")


if __name__ == "__main__":
    main()

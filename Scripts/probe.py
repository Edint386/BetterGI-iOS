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
    parser.add_argument("--reuse-installed",action="store_true",help="核对测试应用二进制后复用专用模拟器中的相同构建")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--basics", action="store_true", help="八个基础操作、一次模拟显示中断和一个负例")
    mode.add_argument("--choice", type=Path, help="仅模拟器，临时显示一张转动花瓶选项的原图，核对实际落点")
    mode.add_argument("--inner", type=Path, help="仅模拟器，临时载入同一组 2853×2007 横屏剧情图")
    parser.add_argument("--moving", action="store_true", help="配合 --choice，加入 JPEG 压缩和逐帧小偏移")
    args = parser.parse_args()
    if args.moving and not args.choice:
        parser.error("--moving 需要 --choice")
    device = args.udid
    devices = json.loads(sim("list", "devices", "available", "-j"))["devices"]
    if not any(d["udid"] == device and d["state"] == "Booted" for group in devices.values() for d in group):
        raise SystemExit("未找到指定的已启动模拟器")
    for app, bundle in [("TouchFixture", FIXTURE), ("TouchProbe", PROBE)]:
        path = args.products / (app + ".app")
        if args.reuse_installed:
            previous = Path(sim("get_app_container", device, bundle, "app"))
            if any((path / item).read_bytes() != (previous / item).read_bytes() for item in (app, "Info.plist")):
                raise SystemExit("模拟器中已有其他版本，请去掉 --reuse-installed 后重新安装")
        else:
            sim("install", device, str(path))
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
        if args.choice:
            (events.parent / "choice.png").unlink(missing_ok=True)
        if args.inner:
            for n in (9419, 9420, 9421, 9423, 9424, 9432):
                (events.parent / f"IMG_{n}.PNG").unlink(missing_ok=True)


def basic_receipt(lines, text):
    """以接收端事件与有效负例帧为准，不依赖首页“等待”提示的本地化文案。"""
    if len(lines) != 8:
        return False
    if any(not line.startswith(f"{n} hit ") for n, line in enumerate(lines, 1)):
        raise SystemExit("接收端记录有错位或漏点")
    if "QA 模拟 display_changed_during_screenshot" not in text or "等待下一帧确认" not in text:
        raise SystemExit("未验证丢帧恢复")
    expected = ["开启宝箱", "调查", "快速传送", "领取邮件附件", "收起奖励", "领取纪行奖励", "领取派遣奖励", "再次派遣"]
    actions = [s.split("已发送 · ", 1)[1].split(" [", 1)[0] for s in text.splitlines() if "已发送 · " in s]
    if actions != expected:
        return False
    checked = {s.split("/")[0] for s in text.splitlines() if "/8 等待" in s and "截图 " in s and "已舍弃" not in s}
    return len(checked) >= 2


def check_taps(args, device, probe, events):
    launch_env = dict(os.environ)
    if args.choice:
        launch_env["SIMCTL_CHILD_TOUCH_CHOICE_QA"] = "1"
        if args.moving:
            launch_env["SIMCTL_CHILD_TOUCH_MOVING_QA"] = "1"
        shutil.copyfile(args.choice, events.parent / "choice.png")
    if args.basics:
        launch_env["SIMCTL_CHILD_TOUCH_BASIC_QA"] = "1"
    if args.inner:
        launch_env["SIMCTL_CHILD_TOUCH_INNER_QA"] = "1"
        for n in (9419, 9420, 9421, 9423, 9424, 9432):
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
            deadline = time.monotonic() + (135 if args.basics else 65)
        if events.exists():
            lines = events.read_text().strip().splitlines()
            if any("miss" in line for line in lines):
                raise SystemExit("点位偏移 " + str(lines))
            if args.choice:
                if len(lines) > 1:
                    raise SystemExit("单条选项不应重复点击")
                if lines and lines[0].startswith("1 hit ") and "/1 已发送 · 选择对白" in text:
                    checked = {s.split("/")[0] for s in text.splitlines() if "/1 等待剧情画面" in s and "截图 " in s}
                    if len(checked) >= 2:
                        if args.moving:
                            actions = [s for s in text.splitlines() if "复核选择对白目标" in s or "已发送 · 选择对白" in s]
                            if len(actions) < 2 or any("复用 false" not in s for s in actions[-2:]):
                                raise SystemExit("命中选项，但未验证连续两次独立识别")
                        print("接收端记录", lines)
                        return
            elif args.basics:
                if len(lines) > 8:
                    raise SystemExit("负例发生额外点击")
                if basic_receipt(lines, text):
                    print("接收方", lines)
                    print("八次触摸均命中，丢帧后已重新确认，负例未点击")
                    return
            elif args.inner:
                if len(lines) == 5 and "5 已发送" in text and "黑幕继续" in text and "有剧情选项" in text:
                    # 接收端收到最后一次手势后必须保持分支页，至少两次读帧都拒绝点击。
                    branch_frames = [line for line in text.splitlines() if "/5 有剧情选项" in line]
                    if len(branch_frames) >= 2:
                        print("接收方", lines)
                        print("分支停下", len(branch_frames))
                        return
                if len(lines) > 5:
                    raise SystemExit("分支发生额外点击")
            elif len(lines) >= 2:
                time.sleep(1)
                actual = events.read_text().strip().splitlines()
                print("接收方", actual)
                if len(actual) == 2 and actual[0].startswith("1 hit ") and actual[1].startswith("2 hit "):
                    return
                raise SystemExit("接收方事件异常")
        if any(word in text for word in ["已停止", "自动停止", "未建立", "不可用", "已结束",
                                         "等待切换到游戏超时", "秒内未恢复"]):
            break
        time.sleep(0.3)
    raise SystemExit("尚未验证本轮跨应用触控。请检查模拟器的开发者框架、运行权限及日志。")


if __name__ == "__main__":
    main()

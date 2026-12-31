"""隔离模拟器联调。只安装本项目两个测试应用，验证跨应用点击和接收方计数。"""
from pathlib import Path
import argparse
import json
import os
import re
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
    mode.add_argument("--field", nargs=7, type=Path, help="外屏调查、内屏调查、9452、9453、9454、9456、9457")
    mode.add_argument("--batch", type=Path, help="使用 9454 实测掉落列表上方的落点")
    parser.add_argument("--keep-list", action="store_true", help="全拾取后保留两行，检查逐件补拾")
    mode.add_argument("--guild", type=Path, help="凯瑟琳截图，后接模拟领取、再次派遣和商店负例")
    mode.add_argument("--daily", type=Path, help="凯瑟琳每日委托原图，后接 12 个模拟步骤和商店负例")
    mode.add_argument("--journey", nargs=2, type=Path, help="9453 大世界原图、凯瑟琳菜单。测试尘歌壶、委托转派遣、礼物和提竿")
    mode.add_argument("--movement", type=Path, help="仅在测试程序内模拟宝箱标记与摇杆，使用 9453 原图")
    mode.add_argument("--cook", action="store_true", help="仅在测试程序内跟踪模拟火候条并核实停止键")
    parser.add_argument("--resume", action="store_true", help="配合 --field，验证切出、修改参数、等候超过一分钟后自动恢复")
    parser.add_argument("--moving", action="store_true", help="配合 --choice，加入 JPEG 压缩和逐帧小偏移")
    parser.add_argument("--timing-report", type=Path, help="配合 --field，在专用 Duo 模拟器保存本轮耗时明细截图")
    args = parser.parse_args()
    if args.timing_report and (not args.field or args.timing_report.exists() or args.timing_report.suffix != ".png"):
        parser.error("--timing-report 需要 --field 和尚不存在的 .png 输出路径")
    if args.keep_list and not args.batch:
        parser.error("--keep-list 需要 --batch")
    if args.moving and not args.choice:
        parser.error("--moving 需要 --choice")
    if args.resume and not args.field:
        parser.error("--resume 需要 --field")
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
        if args.timing_report:
            verify_timings(probe.read_text(), events.read_text().splitlines())
            sim("launch", device, PROBE)
            time.sleep(1.5)
            sim("io", device, "screenshot", "--display=1", str(args.timing_report))
    finally:
        for target in (PROBE, FIXTURE):
            subprocess.run(["xcrun", "simctl", "terminate", device, target],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if args.choice:
            (events.parent / "choice.png").unlink(missing_ok=True)
        if args.guild:
            (events.parent / "guild.jpg").unlink(missing_ok=True)
        if args.journey:
            for file in ("world.png", "guild.jpg"):
                (events.parent / file).unlink(missing_ok=True)
        if args.daily:
            (events.parent / "daily.jpg").unlink(missing_ok=True)
        if args.movement:
            (events.parent / "movement.png").unlink(missing_ok=True)
        if args.batch:
            (events.parent / "batch.png").unlink(missing_ok=True)
        if args.field:
            for i in range(len(args.field)):
                (events.parent / f"field-{i}.png").unlink(missing_ok=True)
        if args.inner:
            for n in (9419, 9420, 9421, 9423, 9424, 9432):
                (events.parent / f"IMG_{n}.PNG").unlink(missing_ok=True)


def verify_timings(text, events):
    samples = re.findall(r"\[计时 #(\d+) (\d+)\+(\d+)\+(\d+)=(\d+)ms\]", text)
    if not events or len(samples) != len(events):
        raise SystemExit("耗时样本与接收端事件数量不一致")
    for expected_id, sample in enumerate(samples, 1):
        serial, read, recognition, delivery, total = map(int, sample)
        if serial != expected_id or total <= 0 or read + recognition + delivery != total:
            raise SystemExit("耗时序号或分段之和不正确")
    print(f"耗时明细 {len(samples)} 条，均与接收端事件对应")


def basic_receipt(lines, text):
    """以接收端事件与有效负例帧为准，不依赖首页“等待”提示的本地化文案。"""
    if len(lines) != 8:
        return False
    if any(not line.startswith(f"{n} hit ") for n, line in enumerate(lines, 1)):
        raise SystemExit("接收端记录有错位或漏点")
    marker = "QA 模拟 display_changed_during_screenshot"
    if text.count(marker) != 1 or "等待下一帧确认" not in text.partition(marker)[2].partition("已发送 · ")[0]:
        raise SystemExit("未验证丢帧恢复")
    expected = ["开启宝箱", "调查", "快速传送", "领取邮件附件", "收起奖励", "领取纪行奖励", "领取派遣奖励", "再次派遣"]
    actions = [s.split("已发送 · ", 1)[1].split(" [", 1)[0] for s in text.splitlines() if "已发送 · " in s]
    if actions != expected:
        return False
    checked = {s.split("/")[0] for s in text.splitlines() if "/8 等待" in s and "截图 " in s and "已舍弃" not in s}
    return len(checked) >= 2


def check_taps(args, device, probe, events):
    launch_env = dict(os.environ)
    if args.timing_report:
        launch_env["SIMCTL_CHILD_TOUCH_TIMINGS_QA"] = "1"
    if args.batch:
        launch_env["SIMCTL_CHILD_TOUCH_BATCH_QA"] = "1"
        if args.keep_list:
            launch_env["SIMCTL_CHILD_TOUCH_KEEP_LIST_QA"] = "1"
        shutil.copyfile(args.batch, events.parent / "batch.png")
    if args.movement:
        launch_env["SIMCTL_CHILD_TOUCH_MOVEMENT_QA"] = "1"
        shutil.copyfile(args.movement, events.parent / "movement.png")
    if args.cook:
        launch_env["SIMCTL_CHILD_TOUCH_COOK_QA"] = "1"
    if args.daily:
        launch_env["SIMCTL_CHILD_TOUCH_DAILY_QA"] = "1"
        shutil.copyfile(args.daily, events.parent / "daily.jpg")
    if args.journey:
        launch_env["SIMCTL_CHILD_TOUCH_JOURNEY_QA"] = "1"
        for src, file in zip(args.journey, ("world.png", "guild.jpg")):
            shutil.copyfile(src, events.parent / file)
    if args.guild:
        launch_env["SIMCTL_CHILD_TOUCH_GUILD_QA"] = "1"
        shutil.copyfile(args.guild, events.parent / "guild.jpg")
    if args.field:
        launch_env["SIMCTL_CHILD_TOUCH_FIELD_QA"] = "1"
        if args.resume:
            launch_env["SIMCTL_CHILD_TOUCH_RESUME_QA"] = "1"
        for i, path in enumerate(args.field):
            shutil.copyfile(path, events.parent / f"field-{i}.png")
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
    resumed = False
    last = ""
    last_hit_at = None
    count = 0
    while time.monotonic() < deadline:
        text = probe.read_text() if probe.exists() else ""
        if text != last:
            print(text[len(last):].strip(), flush=True)
            last = text
        if not switched and "切换到原神" in text:
            sim("launch", device, FIXTURE, env=launch_env)
            switched = True
            deadline = time.monotonic() + (180 if args.field or args.guild or args.daily or args.journey else 135 if args.basics else 65)
        if events.exists():
            lines = events.read_text().strip().splitlines()
            if len(lines) > count:
                count = len(lines)
                last_hit_at = time.monotonic()
            if args.daily and last_hit_at and time.monotonic() - last_hit_at > 40:
                raise SystemExit("等待下一次日常点击超时，请核对最后一个实际落点")
            if any("miss" in line for line in lines):
                raise SystemExit("点位偏移 " + str(lines))
            if args.journey:
                expected = ["打开尘歌壶所在背包", "进入小道具分类", "选择尘歌壶", "放置尘歌壶", "进出尘歌壶",
                            "领取每日委托奖励", "收起奖励", "进入探索派遣", "领取派遣奖励", "再次派遣",
                            "领取礼物", "领取礼物", "上钩提竿"]
                sent = re.findall(r"已发送 · (.+?) \[", text)
                if len(lines) > len(expected) or sent != expected[:len(sent)] or any(
                    not line.startswith(f"{n} hit ") for n, line in enumerate(lines, 1)
                ):
                    raise SystemExit("尘歌壶、派遣、礼物或提竿顺序不正确")
                holds = {s.split("/")[0] for s in text.splitlines() if f"/{len(expected)} 已提竿" in s and "截图 " in s}
                if sent == expected and len(lines) == len(expected) and len(holds) >= 2:
                    verify_timings(text, lines)
                    print("接收端记录", lines)
                    return
            elif args.movement or args.cook or args.batch:
                if args.batch:
                    expected = ["全拾取", "拾取", "拾取"] if args.keep_list else ["全拾取"]
                    if len(lines) >= 2 and int(lines[1].split("gap=")[1].split("ms")[0]) < 430:
                        raise SystemExit("列表更新前过早补拾")
                else:
                    expected = ["靠近宝箱", "开启宝箱"] if args.movement else ["结束手动烹饪"]
                sent = [s.split("已发送 · ", 1)[1].split(" [", 1)[0] for s in text.splitlines() if "已发送 · " in s]
                if len(lines) > len(expected) or sent != expected[:len(sent)]:
                    raise SystemExit("出现额外动作或次序错误")
                idle = {s.split("/")[0] for s in text.splitlines() if f"/{len(expected)} " in s and "截图 " in s
                        and "已发送" not in s and "已舍弃" not in s
                        and (not args.batch or f"/{len(expected)} 未找到可操作提示 " in s)}
                if sent == expected and len(lines) == len(expected) and len(idle) >= 2:
                    print("接收端记录", lines)
                    return
            elif args.daily:
                expected = ["领取每日委托奖励","收起奖励","关闭剧情弹窗","领取页面奖励",
                            "选择交付物品","放入指定物品","交付指定物品","选择派遣时长","进入角色选择",
                            "选择派遣角色","按配置派遣","选择指定食物","使用指定食物"]
                sent = [s.split("已发送 · ", 1)[1].split(" [", 1)[0] for s in text.splitlines() if "已发送 · " in s]
                if len(lines) > len(expected) or sent != expected[:len(sent)]:
                    raise SystemExit("日常任务顺序错误")
                idle = {s.split("/")[0] for s in text.splitlines() if "/13 " in s and "截图 " in s
                        and "已发送" not in s and "已舍弃" not in s}
                if len(lines) == len(expected) and sent == expected and len(idle) >= 2:
                    print("接收端记录", lines)
                    return
            elif args.guild:
                sent = [s.split("已发送 · ", 1)[1].split(" [", 1)[0] for s in text.splitlines() if "已发送 · " in s]
                if len(lines) > 3 or any(not row.startswith(f"{n} hit ") for n, row in enumerate(lines, 1)):
                    raise SystemExit("派遣菜单落点或顺序有误")
                idle = {s.split("/")[0] for s in text.splitlines() if "/3 " in s and "截图 " in s
                        and "已发送" not in s and "已舍弃" not in s}
                if len(lines) == 3 and sent == ["进入探索派遣", "领取派遣奖励", "再次派遣"] and len(idle) >= 2:
                    if "本帧文字识别中断" not in text or "复核进入探索派遣" not in text.split("本帧文字识别中断")[-1]:
                        raise SystemExit("未验证识别错误后的重新确认")
                    print("接收端记录", lines)
                    return
            elif args.field:
                if args.resume and len(lines) == 1 and not resumed:
                    # 先切到模拟器系统设置，确保非目标应用不会继续读取画面。
                    sim("launch", device, "com.apple.Preferences")
                    start = time.monotonic()
                    while time.monotonic() - start < 45:
                        other = probe.read_text()
                        if events.read_text().splitlines() != lines:
                            raise SystemExit("切换应用时发生额外点击")
                        if "游戏不在前台" in other.split("已发送 · 调查")[-1]:
                            break
                        time.sleep(0.3)
                    else:
                        raise SystemExit("未看到退出游戏时的暂停信号")
                    time.sleep(10)
                    if probe.read_text() != other or events.read_text().splitlines() != lines:
                        raise SystemExit("停留其他应用期间不应继续读屏或点按")
                    print("在模拟器系统设置停留 10 秒，暂停后帧数和触摸数均未增加")
                    sim("launch", device, PROBE, env=env)
                    time.sleep(65)
                    paused = probe.read_text()
                    if "QA 返回助手，已关闭宝箱开关" not in paused or events.read_text().splitlines() != lines:
                        raise SystemExit("回到助手期间未正确暂停或参数未更新")
                    sim("launch", device, FIXTURE, env=launch_env)
                    resumed = True
                expected = (["调查", "调查"] if args.resume else [
                    "调查", "开启宝箱", "调查", "开启宝箱", "拾取", "拾取", "选择传送点", "快速传送"
                ])
                if len(lines) > len(expected):
                    raise SystemExit("遮住大世界标记后发生多余点击")
                sent = [s.split("已发送 · ", 1)[1].split(" [", 1)[0] for s in text.splitlines() if "已发送 · " in s]
                if len(lines) == len(expected) and sent == expected:
                    idle = {s.split("/")[0] for s in text.splitlines()
                            if f"/{len(expected)} " in s and "截图 " in s and "已发送" not in s and "已舍弃" not in s}
                    if len(idle) >= 2:
                        print("接收端记录", lines)
                        return
            elif args.choice:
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
                if len(lines) != 2 or not lines[0].startswith("1 hit ") or not lines[1].startswith("2 hit "):
                    raise SystemExit("接收方事件异常")
                # 触摸回执与接收方文件来自两个进程。等控制端也记录第二次动作，再核对耗时。
                if "/2 已发送 · " in text:
                    sent = re.findall(r"已发送 · (.+?) \[", text)
                    if sent != ["拾取", "推进剧情"]:
                        raise SystemExit("演练动作次序错误")
                    verify_timings(text, lines)
                    print("接收方", lines)
                    return
        if any(word in text for word in ["已停止", "自动停止", "未建立", "不可用", "已结束", "开发者服务暂未响应",
                                         "等待切换到游戏超时", "秒内未恢复"]):
            break
        time.sleep(0.3)
    raise SystemExit("尚未验证本轮跨应用触控。请检查模拟器的开发者框架、运行权限及日志。")


if __name__ == "__main__":
    main()

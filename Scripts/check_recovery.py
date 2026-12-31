"""Exercise local recovery storage and a read-only automation session in a private Duo simulator."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import time

BUNDLE = "com.edint.BetterGITouch"


def command(*args, **kwargs):
    return subprocess.check_output(["xcrun", *args], text=True, **kwargs).strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("simulator", help="Booted simulator created for this run, named BGI Recovery QA …")
    parser.add_argument("products", type=Path, help="Debug-iphonesimulator built with BGI_SETUP_QA")
    params = parser.parse_args()
    sim = params.simulator
    groups = json.loads(command("simctl", "list", "devices", "available", "-j"))["devices"]
    matches = [d for group in groups.values() for d in group if d["udid"] == sim and d["state"] == "Booted"]
    if len(matches) != 1 or not matches[0]["name"].startswith("BGI Recovery QA "):
        raise SystemExit("仅在本轮专用的 BGI Recovery QA 模拟器执行")
    app = params.products / "BetterGI-iOS.app"
    if not app.is_dir() or params.products.name != "Debug-iphonesimulator":
        raise SystemExit("需要单独打开 BGI_SETUP_QA 的模拟器 Debug 构建")
    command("simctl", "install", sim, str(app))
    subprocess.run([sys.executable, str(Path(__file__).with_name("prepare_image.py")),
                    "--simulator", sim], check=True)
    folder = Path(command("simctl", "get_app_container", sim, BUNDLE, "data"))
    log = folder / "Documents/setup-integration.log"
    log.unlink(missing_ok=True)
    sdk = command("--sdk", "iphonesimulator", "--show-sdk-platform-path")
    env = dict(os.environ, SIMCTL_CHILD_BGI_SETUP_ONLY="1", SIMCTL_CHILD_BGI_RECOVERY_QA="1",
               SIMCTL_CHILD_POKI_SIMULATOR_DEVELOPER_DIR=sdk + "/Developer")
    args = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-deviceGuideSeen", "NO"]
    try:
        command("simctl", "launch", "--terminate-running-process", sim, BUNDLE, *args, env=env)
        end = time.monotonic() + 360
        last = ""
        while time.monotonic() < end:
            current = log.read_text() if log.exists() else ""
            if last != current:
                print(current[len(last):].strip(), flush=True)
                last = current
            if "FAIL" in last:
                raise SystemExit(1)
            if "PASS stopped and released" in last:
                if "cache intact" not in last or "cancelled before pairing" not in last:
                    raise SystemExit("缺失恢复组件测试回执")
                return
            time.sleep(1)
        raise SystemExit("未收到完整的测试回执")
    finally:
        subprocess.run(["xcrun", "simctl", "terminate", sim, BUNDLE],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    main()

"""Provision an owner's pinned Xcode DDI to BetterGI only. No pairing or mounting."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

APP = "com.edint.BetterGITouch"
RESTORE = Path("/Library/Developer/DeveloperDiskImages/iOS_DDI/Restore")
SPEC = json.loads((Path(__file__).resolve().parents[1] / "Core/Resources/DeveloperImage.json").read_text())
NAME = "BGI-DeveloperImage-" + SPEC["build"]
DESTINATION = Path("Library") / NAME
FILES = (SPEC["manifest"], *SPEC["components"].values())


def verify(folder: Path) -> None:
    if not folder.is_dir() or folder.is_symlink():
        raise SystemExit("Missing Restore directory")
    for entry in FILES:
        item = folder / entry["path"]
        if item.is_symlink() or not item.is_file() or folder.resolve() not in item.resolve().parents:
            raise SystemExit(f"Missing or unsafe image component {item.name}")
        if item.stat().st_size != entry["size"] or hashlib.sha384(item.read_bytes()).hexdigest() != entry["sha384"]:
            raise SystemExit(f"Image does not match the build pinned by this app ({SPEC['build']})")
    print(f"Validated {len(FILES)} files for Xcode DDI {SPEC['build']} ({sum(f['size'] for f in FILES)} bytes)")


def copy_verified(source: Path, target: Path) -> None:
    target.mkdir(parents=True, exist_ok=False)
    for entry in FILES:
        relative = Path(entry["path"])
        (target / relative).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / relative, target / relative)
    verify(target)


def device_copy(device: str, direction: str, source: Path, target: Path) -> None:
    subprocess.run([
        "xcrun", "devicectl", "device", "copy", direction, "--device", device,
        "--domain-type", "appDataContainer", "--domain-identifier", APP, "--timeout", "90",
        "--source", str(source), "--destination", str(target), "--quiet",
    ], check=True)


def main() -> None:
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--restore", default=RESTORE, type=Path)
    output = cli.add_mutually_exclusive_group(required=True)
    output.add_argument("--check-only", action="store_true")
    output.add_argument("--device", help="Prepare only the specified iPhone, after app installation")
    output.add_argument("--simulator", help="Prepare the specified private test simulator")
    args = cli.parse_args()
    verify(args.restore)
    if args.check_only:
        return
    if args.simulator:
        root = subprocess.check_output(
            ["xcrun", "simctl", "get_app_container", args.simulator, APP, "data"], text=True
        ).strip()
        folder = Path(root) / DESTINATION
        if folder.exists():
            verify(folder)
        else:
            copy_verified(args.restore, folder)
    else:
        with TemporaryDirectory(prefix="bgi-ddi-") as temp:
            source = Path(temp) / NAME
            copy_verified(args.restore, source)
            device_copy(args.device, "to", source, DESTINATION)
            # Read back only the five files provisioned by this command, never preferences or pairing.
            readback = Path(temp) / "verify"
            for entry in FILES:
                path = Path(entry["path"])
                (readback / path).parent.mkdir(parents=True, exist_ok=True)
                device_copy(args.device, "from", DESTINATION / path, readback / path)
            verify(readback)
    print(f"Verified {APP}/{DESTINATION} · no pairing, VPN, mount or UI actions performed")


if __name__ == "__main__":
    main()

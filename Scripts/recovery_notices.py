"""Collect the locked iOS build's dependency notices without bundling Cargo's download cache."""
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
VENDOR = ROOT / "Vendor/DeviceRecovery"


def main():
    result = subprocess.check_output([
        "cargo", "metadata", "--format-version", "1", "--locked",
        "--manifest-path", str(VENDOR / "Cargo.toml"), "--filter-platform", "aarch64-apple-ios",
    ], cwd=ROOT)
    groups = {}
    output = ["BetterGI for iOS", "On-device recovery · acknowledgements", "",
              "Poki © 2026 Joseph Zhou and contributors. AGPL-3.0-only. See NOTICE.md and LICENSE.",
              "idevice © 2026 Jackson Coxson. MIT. Sources pinned in Scripts/build_recovery.sh.",
              "Version and source checksums for registry packages are in Vendor/DeviceRecovery/Cargo.lock.", ""]
    for pkg in sorted(json.loads(result)["packages"], key=lambda p: (p["name"], p["version"])):
        name = pkg["name"]
        if name == "bgi-recovery":
            continue
        folder = Path(pkg["manifest_path"]).parent
        files = sorted(f for f in folder.iterdir() if f.is_file() and f.name.lower().startswith(
            ("license", "licence", "notice", "copying", "copyright")))
        if name == "aws-lc-sys":
            files += [folder / "aws-lc/LICENSE", folder / "aws-lc/third_party/fiat/LICENSE"]
        if name == "idevice":
            files = [VENDOR / "LICENSE.idevice"]
        attribution = f'{name} {pkg["version"]} · {pkg["license"]}'
        if name in {"ns-keyed-archive", "plist-macro"} and not files:
            # The registry archives declare their license / author and omit a license file.
            attribution += " · " + ", ".join(pkg["authors"])
            texts = [(VENDOR / "LICENSE.idevice").read_text().split("\n\n", 1)[1]]
        else:
            texts = [path.read_text() for path in files]
        if not texts:
            raise SystemExit(f"Missing license for {name}")
        indexes = []
        for text in texts:
            key = "\n".join(line.rstrip(" \t") for line in text.strip().split("\n"))
            if key not in groups:
                groups[key] = len(groups) + 1
            indexes.append(str(groups[key]))
        output.append(attribution + " · [" + ", ".join(indexes) + "]")
    for text, index in groups.items():
        output.extend(["", f"----- [{index}] -----", "", text])
    (VENDOR / "Recovery-Licenses.txt").write_text("\n".join(output) + "\n")


if __name__ == "__main__":
    main()

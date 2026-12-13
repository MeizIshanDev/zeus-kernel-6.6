#!/usr/bin/env python3
"""Turn a build payload into flashable images, using the phone's own boot files.

usage: make_images.py <payload> <stock dir> <out dir> [--coloros]

--coloros adds "blocklist camera" to vendor_dlkm, like the ColorOS port's own
vendor_dlkm, so the port's camera module decides which camera.ko to load.

Run on Linux or WSL with lz4 and erofs-utils. The stock dir holds the phone's
boot.img, vendor_boot.img and vendor_dlkm.prop (etc/build.prop of vendor_dlkm).
Nothing is flashed, and the stock files are only read.
"""
import hashlib
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import bootimg as bi

HERE = Path(__file__).resolve().parent
LIMITS = {"boot.img": 192 << 20, "vendor_boot.img": 96 << 20, "dtbo.img": 24 << 20}
# UFS disks must keep their order, or sdX names move between boots.
# zeus_log saves the kernel log to the logdump partition. Turn it off for daily use.
EXTRA_CMDLINE = [b"scsi_mod.scan=sync", b"zeus_log=1"]


def lz4(data, *args):
    return subprocess.run(["lz4", "-c", *args], input=data, stdout=subprocess.PIPE, check=True).stdout


def blocked(text):
    return {bi.norm(line.split()[1]) for line in text.splitlines() if line.startswith("blocklist ")}


def make_vendor_boot(stock, payload):
    vb = bi.parse_vendor_boot(stock)
    if len(vb["fragments"]) != 1:
        raise ValueError("expected one ramdisk in vendor_boot")
    entries = bi.read_cpio(lz4(vb["fragments"][0]["data"], "-d"))
    recovery = (payload / "modules.load.recovery").read_text().split()
    entries = bi.replace_modules(entries, payload, recovery)

    files = {e.name: e.data for e in entries}
    loads = files["lib/modules/modules.load"] + files["lib/modules/modules.load.recovery"]
    clash = blocked(files.get("lib/modules/modules.blocklist", b"").decode()) & {bi.norm(n) for n in loads.decode().split()}
    if clash:
        print("note: the phone's blocklist skips " + ", ".join(sorted(clash)))

    vb["fragments"][0]["data"] = lz4(bi.write_cpio(entries), "-l", "-12", "--favor-decSpeed")
    vb["dtb"] = (payload / "dtb").read_bytes()
    for arg in EXTRA_CMDLINE:
        if arg not in vb["cmdline"].split():
            vb["cmdline"] += b" " + arg
    return bi.build_vendor_boot(vb)


def make_vendor_dlkm(prop, payload, out, extra_block=()):
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "vendor_dlkm"
        shutil.copytree(payload / "vendor_dlkm_modules", root / "lib/modules")
        if extra_block:
            bl = root / "lib/modules/modules.blocklist"
            text = bl.read_text() if bl.exists() else ""
            if text and not text.endswith("\n"):
                text += "\n"
            text += "".join(f"blocklist {m}\n" for m in extra_block if m not in blocked(text))
            bl.write_text(text)
        (root / "etc").mkdir()
        shutil.copyfile(prop, root / "etc/build.prop")
        for path in [root, *root.rglob("*")]:
            path.chmod(0o755 if path.is_dir() else 0o644)
        subprocess.run(["mkfs.erofs", "-zlz4hc", "-T1230768000", "--all-root", "--mount-point=/vendor_dlkm",
                        f"--file-contexts={HERE / 'vendor_dlkm_file_contexts'}", str(out), str(root)],
                       check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["fsck.erofs", str(out)], check=True, stdout=subprocess.DEVNULL)


def main():
    args = sys.argv[1:]
    coloros = "--coloros" in args
    args = [a for a in args if a != "--coloros"]
    if len(args) != 3:
        sys.exit(__doc__)
    payload, stock, out = map(Path, args)
    out.mkdir(parents=True, exist_ok=True)

    kernel = (payload / "Image").read_bytes()
    (out / "boot.img").write_bytes(bi.replace_kernel((stock / "boot.img").read_bytes(), kernel))
    (out / "vendor_boot.img").write_bytes(make_vendor_boot((stock / "vendor_boot.img").read_bytes(), payload))
    shutil.copyfile(payload / "dtbo.img", out / "dtbo.img")
    make_vendor_dlkm(stock / "vendor_dlkm.prop", payload, out / "vendor_dlkm.img",
                     ("camera",) if coloros else ())

    for name, limit in LIMITS.items():
        if (out / name).stat().st_size > limit:
            sys.exit(f"{name} is too big for its partition")
    release = re.search(rb"Linux version (\d\S+)", kernel).group(1).decode()
    print(f"Kernel {release}")
    sums = ""
    for name in ("boot.img", "vendor_boot.img", "dtbo.img", "vendor_dlkm.img"):
        data = (out / name).read_bytes()
        sums += f"{hashlib.sha256(data).hexdigest()}  {name}\n"
        print(f"  {name:16} {len(data) / 2**20:6.1f} MiB")
    (out / "SHA256SUMS").write_text(sums)


if __name__ == "__main__":
    main()

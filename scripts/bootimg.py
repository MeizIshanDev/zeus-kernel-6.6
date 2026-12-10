"""Read and write the Android boot images zeus uses (header version 4)."""
import struct
from dataclasses import dataclass

PAGE = 4096
MODULES = "lib/modules"


def pad(data, size=PAGE):
    return data + b"\0" * (-len(data) % size)


def pages(size):
    return (size + PAGE - 1) // PAGE * PAGE


# --- boot.img ---------------------------------------------------------------

def parse_boot(img):
    if img[:8] != b"ANDROID!" or struct.unpack_from("<I", img, 40)[0] != 4:
        raise ValueError("not a version 4 boot image")
    kernel_size, ramdisk_size, os_version = struct.unpack_from("<3I", img, 8)
    start = PAGE + pages(kernel_size)
    return {
        "kernel": img[PAGE:PAGE + kernel_size],
        "ramdisk": img[start:start + ramdisk_size],
        "os_version": os_version,
        "cmdline": img[44:44 + 1536].rstrip(b"\0"),
        "signature_size": struct.unpack_from("<I", img, 1580)[0],
    }


def replace_kernel(img, kernel):
    """Swap the kernel and keep the ramdisk. The old signature no longer applies."""
    old = parse_boot(img)
    header = bytearray(img[:PAGE])
    struct.pack_into("<I", header, 8, len(kernel))
    struct.pack_into("<I", header, 1580, 0)
    return bytes(header) + pad(kernel) + pad(old["ramdisk"])


# --- vendor_boot.img --------------------------------------------------------

def parse_vendor_boot(img):
    if img[:8] != b"VNDRBOOT" or struct.unpack_from("<2I", img, 8) != (4, PAGE):
        raise ValueError("not a version 4 vendor_boot image")
    ramdisk_size = struct.unpack_from("<I", img, 24)[0]
    dtb_size = struct.unpack_from("<I", img, 2100)[0]
    table_size, count, entry_size, bootconfig_size = struct.unpack_from("<4I", img, 2112)
    if entry_size != 108:
        raise ValueError(f"unexpected ramdisk table entry size {entry_size}")
    dtb = PAGE + pages(ramdisk_size)
    table = dtb + pages(dtb_size)
    bootconfig = table + pages(table_size)
    fragments = []
    for i in range(count):
        entry = img[table + i * 108:table + (i + 1) * 108]
        size, offset = struct.unpack_from("<2I", entry)
        fragments.append({"rest": entry[8:], "data": img[PAGE + offset:PAGE + offset + size]})
    return {
        "header": img[:PAGE],
        "cmdline": img[28:28 + 2048].rstrip(b"\0"),
        "fragments": fragments,
        "dtb": img[dtb:dtb + dtb_size],
        "bootconfig": img[bootconfig:bootconfig + bootconfig_size],
    }


def build_vendor_boot(vb):
    if len(vb["cmdline"]) >= 2048:
        raise ValueError("vendor_boot command line is too long")
    ramdisk = b"".join(f["data"] for f in vb["fragments"])
    table, offset = b"", 0
    for f in vb["fragments"]:
        table += struct.pack("<2I", len(f["data"]), offset) + f["rest"]
        offset += len(f["data"])
    header = bytearray(vb["header"])
    struct.pack_into("<I", header, 24, len(ramdisk))
    header[28:28 + 2048] = vb["cmdline"].ljust(2048, b"\0")
    struct.pack_into("<I", header, 2100, len(vb["dtb"]))
    struct.pack_into("<4I", header, 2112, len(table), len(vb["fragments"]), 108, len(vb["bootconfig"]))
    return bytes(header) + pad(ramdisk) + pad(vb["dtb"]) + pad(table) + pad(vb["bootconfig"])


# --- ramdisk (cpio "newc") --------------------------------------------------

@dataclass
class Entry:
    name: str
    mode: int
    data: bytes = b""
    uid: int = 0
    gid: int = 0


def read_cpio(data):
    entries, pos = [], 0
    while True:
        if data[pos:pos + 6] != b"070701" or pos + 110 > len(data):
            raise ValueError(f"broken cpio archive at byte {pos}")
        f = [int(data[pos + 6 + i * 8:pos + 14 + i * 8], 16) for i in range(13)]
        name_end = pos + 110 + f[11]
        name = data[pos + 110:name_end - 1].decode()
        start = (name_end + 3) & ~3
        if start + f[6] > len(data):
            raise ValueError(f"cpio archive ends inside {name}")
        if name == "TRAILER!!!":
            return entries
        entries.append(Entry(name, f[1], data[start:start + f[6]], f[2], f[3]))
        pos = (start + f[6] + 3) & ~3


def write_cpio(entries):
    out = []
    for i, e in enumerate(entries + [Entry("TRAILER!!!", 0)]):
        name = e.name.encode() + b"\0"
        fields = (300000 + i, e.mode, e.uid, e.gid, 1, 0, len(e.data), 0, 0, 0, 0, len(name), 0)
        out.append(pad(b"070701" + b"".join(b"%08x" % f for f in fields) + name, 4))
        out.append(pad(e.data, 4))
    return b"".join(out)


def norm(name):
    return name.strip().rsplit("/", 1)[-1].removesuffix(".ko").replace("-", "_")


def replace_modules(entries, payload, recovery):
    """Swap the ramdisk's kernel modules for the ones in a build payload.

    Recovery has no modules of its own: it uses this ramdisk too. So add the ones
    it needs (screen, touch, USB) and what they depend on.
    """
    if not any(e.name.startswith(MODULES + "/") and e.name.endswith(".ko") for e in entries):
        raise ValueError("this ramdisk holds no kernel modules")
    source = payload / "vendor_dlkm_modules"  # has every module of the build
    files = {norm(p.name): p for p in source.glob("*.ko")}
    deps = {}
    for line in (source / "modules.dep").read_text().splitlines():
        module, _, needs = line.partition(":")
        deps[norm(module)] = [norm(n) for n in needs.split()]

    boot = [norm(n) for n in (payload / "vendor_boot_modules/modules.load").read_text().split()]
    recovery = [norm(n) for n in recovery]
    wanted = set()
    for name in boot + recovery:
        if name not in files:
            raise ValueError(f"{name} is in a load list but was not built")
        wanted.update([name, *deps[name]])

    generated = {"modules.dep", "modules.alias", "modules.softdep", "modules.load", "modules.load.recovery"}
    kept = [e for e in entries if not (e.name.startswith(MODULES + "/") and
                                       (e.name.endswith(".ko") or e.name.rsplit("/", 1)[-1] in generated))]

    def ko(name):
        return files[name].name

    def listing(names):
        return "".join(ko(n) + "\n" for n in names).encode()

    dep_lines = "".join(
        f"/{MODULES}/{ko(n)}:" + "".join(f" /{MODULES}/{ko(d)}" for d in deps[n]) + "\n" for n in sorted(wanted))
    new = {ko(n): files[n].read_bytes() for n in sorted(wanted)}
    new["modules.dep"] = dep_lines.encode()
    new["modules.alias"] = (source / "modules.alias").read_bytes()
    new["modules.softdep"] = (source / "modules.softdep").read_bytes()
    new["modules.load"] = listing(boot)
    if recovery:
        new["modules.load.recovery"] = listing(recovery)
    return kept + [Entry(f"{MODULES}/{n}", 0o100644, d) for n, d in new.items()]

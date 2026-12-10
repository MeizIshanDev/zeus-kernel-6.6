import struct
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import bootimg as bi  # noqa: E402


def pad(b):
    return b + b"\0" * (-len(b) % 4096)


def boot(kernel=b"K" * 5000, ramdisk=b"R" * 300, sig=b"S" * 4096):
    h = b"ANDROID!" + struct.pack("<4I", len(kernel), len(ramdisk), 0x1234, 1584) + b"\0" * 16
    h += struct.pack("<I", 4) + b"cmd".ljust(1536, b"\0") + struct.pack("<I", len(sig))
    return pad(h) + pad(kernel) + pad(ramdisk) + pad(sig) + b"AVBf"


def vendor_boot(ramdisk, dtb=b"D" * 100, cmdline=b"a=b bootconfig", bootconfig=b"x=1\n"):
    h = b"VNDRBOOT" + struct.pack("<5I", 4, 4096, 1, 2, len(ramdisk)) + cmdline.ljust(2048, b"\0")
    h += struct.pack("<I", 3) + b"name".ljust(16, b"\0") + struct.pack("<2IQ", 2128, len(dtb), 4)
    h += struct.pack("<4I", 108, 1, 108, len(bootconfig))
    table = struct.pack("<3I", len(ramdisk), 0, 1) + b"\0" * 96
    return pad(h) + pad(ramdisk) + pad(dtb) + pad(table) + pad(bootconfig)


class Boot(unittest.TestCase):
    def test_only_the_kernel_changes(self):
        new = bi.parse_boot(bi.replace_kernel(boot(), b"N" * 9000))
        self.assertEqual(new["kernel"], b"N" * 9000)
        self.assertEqual(new["ramdisk"], b"R" * 300)
        self.assertEqual(new["os_version"], 0x1234)
        self.assertEqual(new["cmdline"], b"cmd")

    def test_old_signature_is_dropped(self):
        self.assertEqual(bi.parse_boot(bi.replace_kernel(boot(), b"N"))["signature_size"], 0)

    def test_not_a_v4_boot_image(self):
        with self.assertRaises(ValueError):
            bi.parse_boot(b"garbage" * 1000)


class VendorBoot(unittest.TestCase):
    def test_roundtrip_is_identical(self):
        img = vendor_boot(b"R" * 5000)
        self.assertEqual(bi.build_vendor_boot(bi.parse_vendor_boot(img)), img)

    def test_changed_parts_are_read_back(self):
        vb = bi.parse_vendor_boot(vendor_boot(b"R" * 5000))
        vb["fragments"][0]["data"] = b"Z" * 9999
        vb["dtb"] = b"E" * 7000
        vb["cmdline"] += b" scsi_mod.scan=sync"
        new = bi.parse_vendor_boot(bi.build_vendor_boot(vb))
        self.assertEqual(new["fragments"][0]["data"], b"Z" * 9999)
        self.assertEqual(new["dtb"], b"E" * 7000)
        self.assertEqual(new["bootconfig"], b"x=1\n")
        self.assertIn(b"scsi_mod.scan=sync", new["cmdline"])

    def test_cmdline_too_long(self):
        vb = bi.parse_vendor_boot(vendor_boot(b"R"))
        vb["cmdline"] = b"x" * 2048
        with self.assertRaises(ValueError):
            bi.build_vendor_boot(vb)


class Cpio(unittest.TestCase):
    def test_roundtrip(self):
        entries = [bi.Entry("lib", 0o40755), bi.Entry("lib/a", 0o100644, b"hello"), bi.Entry("l", 0o120777, b"lib/a")]
        self.assertEqual(bi.read_cpio(bi.write_cpio(entries)), entries)

    def test_truncated_archive(self):
        with self.assertRaises(ValueError):
            bi.read_cpio(bi.write_cpio([bi.Entry("a", 0o100644, b"x" * 100)])[:150])


class Modules(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.p = Path(tmp.name)
        for d in ("vendor_boot_modules", "vendor_dlkm_modules"):
            (self.p / d).mkdir()
        (self.p / "vendor_boot_modules/modules.load").write_text("smem\n")
        v = self.p / "vendor_dlkm_modules"
        for n in ("smem", "ufs-qcom", "fts_touch", "touch_core", "camera"):
            (v / f"{n}.ko").write_bytes(n.encode())
        r = "/vendor_dlkm/lib/modules/"
        (v / "modules.dep").write_text(
            f"{r}smem.ko:\n{r}ufs-qcom.ko: {r}smem.ko\n{r}touch_core.ko: {r}smem.ko\n"
            f"{r}fts_touch.ko: {r}touch_core.ko {r}smem.ko\n{r}camera.ko:\n")
        (v / "modules.alias").write_text("alias\n")
        (v / "modules.softdep").write_text("soft\n")
        self.old = [
            bi.Entry("lib", 0o40755), bi.Entry("lib/modules", 0o40755),
            bi.Entry("lib/modules/old.ko", 0o100644, b"5.10"),
            bi.Entry("lib/modules/modules.load", 0o100644, b"old.ko\n"),
            bi.Entry("lib/modules/modules.load.recovery", 0o100644, b"old.ko\n"),
            bi.Entry("first_stage_ramdisk/fstab.qcom", 0o100644, b"fstab"),
        ]

    def names(self, recovery):
        new = bi.replace_modules(self.old, self.p, recovery)
        return {e.name: e.data for e in new}

    def test_old_modules_go_and_everything_else_stays(self):
        new = self.names([])
        self.assertNotIn("lib/modules/old.ko", new)
        self.assertEqual(new["first_stage_ramdisk/fstab.qcom"], b"fstab")
        self.assertEqual(new["lib/modules/smem.ko"], b"smem")
        self.assertNotIn("lib/modules/camera.ko", new)

    def test_recovery_gets_its_modules_with_dependencies(self):
        new = self.names(["fts-touch.ko"])
        self.assertIn("lib/modules/fts_touch.ko", new)
        self.assertIn("lib/modules/touch_core.ko", new)
        self.assertEqual(new["lib/modules/modules.load"], b"smem.ko\n")
        self.assertEqual(new["lib/modules/modules.load.recovery"], b"fts_touch.ko\n")
        self.assertIn(b"/lib/modules/fts_touch.ko: /lib/modules/touch_core.ko /lib/modules/smem.ko",
                      new["lib/modules/modules.dep"])
        self.assertNotIn(b"vendor_dlkm", new["lib/modules/modules.dep"])

    def test_unknown_recovery_module(self):
        with self.assertRaises(ValueError):
            self.names(["nope.ko"])

    def test_ramdisk_without_modules(self):
        with self.assertRaises(ValueError):
            bi.replace_modules([bi.Entry("x", 0o100644)], self.p, [])


if __name__ == "__main__":
    unittest.main()

import struct
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
from check_payload import check  # noqa: E402

VER = "6.6.163-4k"


def ko(version=VER):
    return b"\x7fELF" + b"\0vermagic=" + version.encode() + b" SMP preempt mod_unload\0"


class CheckPayload(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.p = p = Path(tmp.name)
        (p / "Image").write_bytes(b"\0Linux version " + VER.encode() + b" (build@host)\0")
        (p / "dtb").write_bytes(struct.pack(">I", 0xD00DFEED) + b"\0" * 64)
        (p / "dtbo.img").write_bytes(struct.pack(">I", 0xD7B7AB1E) + b"\0" * 64)
        self.modules("vendor_boot_modules", ["smem"], "/lib/modules/")
        self.modules("vendor_dlkm_modules", ["smem", "fts_touch_spi"], "/vendor_dlkm/lib/modules/",
                     {"fts_touch_spi": ["smem"]})

    def modules(self, folder, names, root, deps=None):
        d = self.p / folder
        d.mkdir()
        for n in names:
            (d / f"{n}.ko").write_bytes(ko())
        (d / "modules.load").write_text("\n".join(names) + "\n")
        lines = [f"{root}{n}.ko: " + " ".join(f"{root}{x}.ko" for x in (deps or {}).get(n, [])) for n in names]
        (d / "modules.dep").write_text("\n".join(lines) + "\n")

    def assertProblem(self, *words, required=()):
        problems = check(self.p, list(required))
        self.assertTrue(any(all(w in x for w in words) for x in problems), problems)

    def test_good_payload(self):
        self.assertEqual(check(self.p, ["fts-touch-spi"]), [])

    def test_load_list_names_a_module_that_was_not_built(self):
        with open(self.p / "vendor_dlkm_modules/modules.load", "a") as f:
            f.write("goodix_tee\n")
        self.assertProblem("vendor_dlkm_modules", "goodix_tee")

    def test_dependency_missing_names_both(self):
        (self.p / "vendor_dlkm_modules/smem.ko").unlink()
        (self.p / "vendor_dlkm_modules/modules.load").write_text("fts_touch_spi\n")
        self.assertProblem("fts_touch_spi", "smem", "needs")

    def test_modules_from_another_build(self):
        (self.p / "vendor_dlkm_modules/smem.ko").write_bytes(ko("5.10.209-android12"))
        self.assertProblem("smem", "5.10.209")

    def test_module_without_vermagic(self):
        (self.p / "vendor_dlkm_modules/smem.ko").write_bytes(b"\x7fELF")
        self.assertProblem("smem", "vermagic")

    def test_required_hardware_module_missing(self):
        self.assertProblem("msm_drm", required=["msm_drm"])

    def test_required_module_present_but_never_loaded(self):
        (self.p / "vendor_dlkm_modules/modules.load").write_text("smem\n")
        self.assertProblem("fts_touch_spi", "load", required=["fts_touch_spi"])

    def test_image_is_not_6_6(self):
        (self.p / "Image").write_bytes(b"Linux version 5.10.209 (x)\0")
        self.assertProblem("Image", "6.6")

    def test_bad_dtbo_and_dtb(self):
        (self.p / "dtbo.img").write_bytes(b"nope" * 8)
        (self.p / "dtb").write_bytes(b"")
        self.assertProblem("dtbo.img")
        self.assertProblem("dtb ")

    def test_missing_files_are_reported_not_crashed_on(self):
        (self.p / "Image").unlink()
        (self.p / "vendor_boot_modules/modules.dep").unlink()
        self.assertProblem("Image", "missing")
        self.assertProblem("vendor_boot_modules/modules.dep", "missing")


if __name__ == "__main__":
    unittest.main()

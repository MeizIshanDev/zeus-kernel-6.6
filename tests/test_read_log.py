import io
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import read_log as rl


def block(boot, index, text, magic=rl.MAGIC):
    return (rl.HEADER.pack(magic, boot, index, len(text)) + text).ljust(rl.BLOCK, b"\0")


class ReadSlot(unittest.TestCase):
    def read(self, *blocks):
        return rl.read_slot(io.BytesIO(b"".join(blocks) + bytes(rl.BLOCK)), 0, start=0)

    def test_empty(self):
        self.assertIsNone(self.read())

    def test_joins_blocks(self):
        full = b"a" * (rl.BLOCK - rl.HEADER.size)
        self.assertEqual(self.read(block(3, 0, full), block(3, 1, b"end\n")), (3, full + b"end\n"))

    def test_stops_at_an_older_boot(self):
        self.assertEqual(self.read(block(17, 0, b"new\n"), block(1, 1, b"old\n")), (17, b"new\n"))

    def test_ignores_other_data(self):
        self.assertIsNone(self.read(block(1, 0, b"x", magic=1)))
        self.assertIsNone(self.read(b"\xff" * rl.BLOCK))

    def test_second_slot(self):
        image = bytes(rl.BLOCKS * rl.BLOCK) + block(2, 0, b"hi\n") + bytes(rl.BLOCK)
        self.assertEqual(rl.read_slot(io.BytesIO(image), 1, start=0), (2, b"hi\n"))

    def test_matches_the_kernel_patch(self):
        patch = (Path(__file__).resolve().parent.parent / "patches/kernel/0001-zeus-log.patch").read_text()
        for line in ("KLOG_START\t(256ULL << 20)", f"KLOG_SLOTS\t{rl.SLOTS}", f"KLOG_BLOCK\t{rl.BLOCK}",
                     f"KLOG_BLOCKS\t{rl.BLOCKS}", f"KLOG_MAGIC\t{rl.MAGIC:#x}"):
            self.assertIn(line, patch)


if __name__ == "__main__":
    unittest.main()

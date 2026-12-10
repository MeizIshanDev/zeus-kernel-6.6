#!/usr/bin/env python3
"""Turn a copy of the logdump partition into readable kernel logs.

usage: read_log.py <logdump.img> <out dir>

Writes one file per saved boot. See patches/kernel/0001-zeus-log.patch.
"""
import struct
import sys
from pathlib import Path

MAGIC = 0x474F4C4B
START = 256 << 20
SLOTS = 16
BLOCK = 4096
BLOCKS = 4096
HEADER = struct.Struct("<4I")


def read_slot(f, slot, start=START):
    """Return (boot number, log) for a slot, or None if it's empty."""
    f.seek(start + slot * BLOCKS * BLOCK)
    boot, text = None, b""
    for index in range(BLOCKS):
        data = f.read(BLOCK)
        if len(data) < BLOCK:
            break
        magic, number, position, length = HEADER.unpack_from(data)
        # An older boot's blocks can follow this one's, so check the number too.
        if magic != MAGIC or position != index or length > BLOCK - HEADER.size:
            break
        if boot is not None and number != boot:
            break
        boot = number
        text += data[HEADER.size:HEADER.size + length]
    return None if boot is None else (boot, text)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    with open(sys.argv[1], "rb") as f:
        boots = sorted(filter(None, (read_slot(f, slot) for slot in range(SLOTS))))
    if not boots:
        sys.exit("No saved logs. 6.6 stopped before storage started, or the logger was off.")
    for boot, text in boots:
        path = out / f"boot-{boot}.txt"
        path.write_bytes(text)
        print(f"{path}: {len(text)} bytes")


if __name__ == "__main__":
    main()

"""Extract the one HFS+ filesystem from makehybrid's local release image.

A hybrid header can advertise a much larger optical disk than the app needs.
Keep the complete volume and exclude that wrapper. Never read a block device.
"""
from pathlib import Path
import stat
import struct
import sys

source, target = map(Path, sys.argv[1:])
if not stat.S_ISREG(source.lstat().st_mode) or source.stat().st_size > 128 * 1024**2:
    raise SystemExit("Expected a small, ordinary packaging file.")
image = source.read_bytes()
partitions = []
for offset in range(512, min(len(image), 64 * 512), 512):
    if image[offset:offset+2] != b"PM":
        break
    if image[offset+48:offset+80].split(b"\0", 1)[0] == b"Apple_HFS":
        start, count = struct.unpack_from(">II", image, offset+8)
        if not start or count < 8 or (start + count) * 512 > len(image):
            raise SystemExit("Volume bounds failed.")
        partitions.append(image[start*512:(start+count)*512])
if len(partitions) != 1 or partitions[0][1024:1026] != b"H+":
    raise SystemExit("Expected exactly one HFS+ volume.")
with target.open("xb") as f:
    f.write(partitions[0])

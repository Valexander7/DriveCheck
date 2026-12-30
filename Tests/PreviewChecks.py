"""Validate the synthetic preview without touching any user images."""
import struct
import sys
import zlib

data = sys.stdin.buffer.read()
assert data[:8] == b"\x89PNG\r\n\x1a\n"
i, chunks = 8, []
while i < len(data):
    size, tag = struct.unpack(">I4s", data[i:i+8])
    assert tag in (b"IHDR", b"IDAT", b"IEND"), "Unexpected metadata in preview"
    end = i + 8 + size
    assert zlib.crc32(data[i+4:end]) == int.from_bytes(data[end:end+4], "big")
    chunks.append(tag)
    i = end + 4
assert chunks[0] == b"IHDR" and chunks[-1] == b"IEND" and b"IDAT" in chunks
assert i == len(data)
print("Preview contains only PNG image data.")

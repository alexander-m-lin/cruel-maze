"""The ward eye's outline: a thin ring, white on transparency (tinted in game), 1024 x 1024.
Its line sits at 0.9 of the half-width (like the effect kit's rings), about 3 pixels wide, with a
short soft glow outside it (the lid hides everything inside).

usage: python3 ward_rim.py <out dir>
"""
import math, os, struct, sys, zlib

OUT = sys.argv[1]
S = 1024
LINE = 0.9
raw = bytearray()
for y in range(S):
    raw.append(0)
    for x in range(S):
        u, v = (x + 0.5) / S * 2 - 1, (y + 0.5) / S * 2 - 1
        d = (math.hypot(u, v) - LINE) * S / 2          # pixels from the line (+ outside)
        a = max(0.0, 1 - abs(d) / 1.6)                 # the line
        if d > 0:
            a = max(a, 0.35 * math.exp(-d / 5))        # a short glow outside
        raw += bytes((255, 255, 255, int(min(1, a) * 255 + 0.5)))


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)


png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 6, 0, 0, 0)) \
    + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
open(os.path.join(OUT, "rim.png"), "wb").write(png)
print("made rim.png")

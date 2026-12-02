#!/usr/bin/env python3
"""Draws Media/arrow.tga: the arrow that points the way to a recipe's source on Recipe Scout rows. White with a dark
edge, pointing up, so the addon can turn it and tint it. It stays inside the circle that fits the square, so nothing
is cut off when it turns. Needs nothing but Python.

    python3 tools/gen_arrow.py [preview.png]    also writes it enlarged on a dark background, to look at
"""
import math
import struct
import sys
import zlib
from pathlib import Path

MEDIA = Path(__file__).resolve().parent.parent / "Media"
SIZE, SAMPLES = 64, 6  # each pixel is the mean of 6 x 6 samples
# The dart, in pixels of the square: tip, right tail, notch, left tail.
SHAPE = ((32, 2), (53, 55), (32, 43), (11, 55))
EDGE = 2.5  # the dark edge's width, inward from the outline
FILL, DARK = 255, 60


def inside(x, y):
    hit = False
    for (ax, ay), (bx, by) in zip(SHAPE, SHAPE[1:] + SHAPE[:1]):
        if (ay > y) != (by > y) and x < ax + (y - ay) * (bx - ax) / (by - ay):
            hit = not hit
    return hit


def to_outline(x, y):
    best = math.inf
    for (ax, ay), (bx, by) in zip(SHAPE, SHAPE[1:] + SHAPE[:1]):
        t = max(0, min(1, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)))
        best = min(best, math.hypot(x - ax - t * (bx - ax), y - ay - t * (by - ay)))
    return best


def draw():
    """Rows of (gray, alpha), top row first."""
    rows = []
    for py in range(SIZE):
        row = []
        for px in range(SIZE):
            gray = alpha = 0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    x, y = px + (sx + 0.5) / SAMPLES, py + (sy + 0.5) / SAMPLES
                    if inside(x, y):
                        alpha += 1
                        gray += DARK if to_outline(x, y) < EDGE else FILL
            row.append((round(gray / alpha) if alpha else FILL, round(255 * alpha / SAMPLES ** 2)))
        rows.append(row)
    return rows


def tga(rows):
    """Uncompressed 32-bit, bottom row first, as the addon's other art is stored."""
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8)
    return head + b"".join(bytes((g, g, g, a)) for row in reversed(rows) for g, a in row)


def png(rows, scale=4, back=24, tint=(26, 255, 26)):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    lines = b""
    for row in rows:
        line = b"\0" + b"".join(bytes(round((g * t // 255) * a / 255 + back * (1 - a / 255)) for t in tint) * scale for g, a in row)
        lines += line * scale
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE * scale, SIZE * scale, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(lines)) + chunk(b"IEND", b""))


def main():
    rows = draw()
    (MEDIA / "arrow.tga").write_bytes(tga(rows))
    print(f"{SIZE}x{SIZE} -> {MEDIA / 'arrow.tga'}")
    if len(sys.argv) > 1:
        Path(sys.argv[1]).write_bytes(png(rows))
        print(f"preview -> {sys.argv[1]}")


if __name__ == "__main__":
    main()

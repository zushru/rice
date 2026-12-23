#!/usr/bin/env python3
"""Rebuild the 240x240 indexed logo mask and refresh logo.png from the theme.

The source image lives next to this script (face.png). Replace it and rerun
this script; the Noctalia theme hook only needs sync_logo.py.
"""
import colorsys
import os
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

from PIL import Image, ImageOps

D = Path(__file__).resolve().parent
N = 240  # set by setup.sh
SRC = D / "face.png"
MASK = D / "logo.mask.png"


def index(px):
    r, g, b = px
    lum = (r * 299 + g * 587 + b * 114) // 1000
    sweater = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)[2] > 0.25 and b > r + 12
    step = min(7, max(0, (lum - 10) * 8 // (110 if sweater else 170)))
    alpha = min(15, 4 + lum * 11 // 175)  # darker = more see-through (27% .. 100%)
    return (step + 8 * sweater) * 16 + alpha


# 3x3 glyphs . : - = + x # @ only nudge alpha, so detail stays per-pixel
BITS = ["000010000", "010000010", "000111000", "111000111",
        "010111010", "101010101", "101111101", "111111111"]


def asciify(data, img):
    for cy in range(0, N, 4):  # 3 px glyph + 1 px gap = 60x60 characters
        for cx in range(0, N, 4):
            r, g, b = img.crop((cx, cy, cx + 3, cy + 3)).resize((1, 1)).getpixel((0, 0))
            bits = BITS[int(min(1, (r + g + b) / 540) ** 0.7 * 7.99)]
            for k, bit in enumerate(bits):
                i = (cy + k // 3) * N + cx + k % 3
                a = data[i] % 16
                data[i] += (min(15, a + 4) if bit == "1" else max(1, a - 4)) - a
    return bytes(data)


def png_chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


def atomic_write(path, data):
    fd, tmp = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except FileNotFoundError:
            pass
        raise


def main():
    resample = getattr(Image, "Resampling", Image).LANCZOS
    src = Image.open(SRC).convert("RGB")
    small = ImageOps.fit(src, (N, N), resample)
    pixels = getattr(small, "get_flattened_data", small.getdata)()
    raw = asciify(bytearray(index(px) for px in pixels), small)
    rows = b"".join(b"\0" + raw[i:i + N] for i in range(0, N * N, N))
    png = (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 3, 0, 0, 0))
        + png_chunk(b"PLTE", bytes(768))
        + png_chunk(b"tRNS", bytes((i % 16) * 17 for i in range(256)))
        + png_chunk(b"IDAT", zlib.compress(rows, 9))
        + png_chunk(b"IEND", b"")
    )
    atomic_write(MASK, png)
    subprocess.run([sys.executable, str(D / "sync_logo.py")], check=True)
    print(f"built {MASK.name} ({N}x{N}) and synced logo.png")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"build_logo: {exc}", file=sys.stderr)
        raise SystemExit(1)

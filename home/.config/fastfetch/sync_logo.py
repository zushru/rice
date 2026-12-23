#!/usr/bin/env python3
"""Theme sync: rewrite the palette of logo.mask.png into logo.png.

Stdlib only (runs under `python3 -S` from the Noctalia post-hook).
The palette is derived from the first color (primary) in themes/face.palette.
"""
import colorsys
import os
import struct
import sys
import tempfile
import zlib
from pathlib import Path

D = Path(__file__).resolve().parent
MASK = D / "logo.mask.png"
PALETTE = D / "themes" / "face.palette"
OUTPUT = D / "logo.png"
PLTE_SIZE = 256 * 3


def hex_rgb(token):
    token = token.strip().lstrip("#")
    if len(token) != 6:
        raise ValueError(f"invalid color {token!r}")
    return bytes.fromhex(token)


def make_palette(colors, style):
    """muted: theme tone + faint complement. tri: three accents. contrast: rotated hues."""
    p, sec, ter = (colors * 3)[:3]

    def tone(rgb, light, turn=0.0, sat=None):
        h, _, s = colorsys.rgb_to_hls(*(v / 255 for v in rgb))
        return colorsys.hls_to_rgb((h + turn) % 1, light, min(s, 0.55) if sat is None else sat)

    def ramp(stops):
        for i in range(8):
            k = min(int(i / 3.5), 1)
            u = i / 3.5 - k
            yield bytes(round(255 * (x + (y - x) * u)) for x, y in zip(stops[k], stops[k + 1]))

    def flat(turn):
        s = min(colorsys.rgb_to_hls(*(v / 255 for v in p))[2], 0.28)
        return [tone(p, light, turn, s) for light in (0.36, 0.58, 0.80)]

    if style == "muted":
        zones = flat(0), flat(0.5)
    elif style == "tri":
        zones = ([tone(sec, 0.44), tone(p, 0.62), tone(ter, 0.82)],
                 [tone(ter, 0.44), tone(sec, 0.62), tone(p, 0.82)])
    else:
        zones = [[tone(c, 0.36, 0.6, 0.6), tone(c, 0.58, 0, 0.6), tone(c, 0.84, 0.12, 0.6)]
                 for c in (p, sec)]
    return b"".join(c * 16 for z in zones for c in ramp(z))


def png_chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


def replace_plte(png, palette):
    if png[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("logo.mask.png is not a PNG")
    out = bytearray(png[:8])
    pos = 8
    found = False
    last_tag = None
    while pos < len(png):
        if pos + 12 > len(png):
            raise ValueError("truncated chunk header in logo.mask.png")
        (length,) = struct.unpack(">I", png[pos:pos + 4])
        tag = png[pos + 4:pos + 8]
        end = pos + 12 + length
        if end > len(png):
            raise ValueError("truncated chunk in logo.mask.png")
        if tag == b"PLTE":
            if length != PLTE_SIZE:
                raise ValueError(f"unexpected PLTE size {length}")
            out += png_chunk(b"PLTE", palette)
            found = True
        else:
            out += png[pos:end]
        pos = end
        last_tag = tag
    if not found or last_tag != b"IEND":
        raise ValueError("incomplete PNG")
    return bytes(out)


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
    try:
        tokens = PALETTE.read_text().split()
        if not tokens:
            raise ValueError("empty palette")
        style = (D / "style").read_text().strip() if (D / "style").exists() else "contrast"
        palette = make_palette([hex_rgb(t) for t in tokens[:3]], style)
        png = replace_plte(MASK.read_bytes(), palette)
        if OUTPUT.exists() and OUTPUT.read_bytes() == png:
            return 0  # already in sync; avoid needless rewrites
        atomic_write(OUTPUT, png)
        return 0
    except Exception as exc:
        print(f"sync_logo: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())

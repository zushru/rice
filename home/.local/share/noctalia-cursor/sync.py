#!/usr/bin/env python3
"""Recolour the Catppuccin cursor set from the active Noctalia palette.

Called by a Noctalia user template whenever the resolved palette changes.  It
builds a new Xcursor/hyprcursor theme under ~/.local/share/icons and applies it
through the Cursor plugin's standalone engine (curmgr.py), which updates the
compositor, GTK, XWayland, environment.d and Flatpak layers together.

The cursor art is the user's Catppuccin Mocha Lavender theme, kept as the base
in ~/.local/share/noctalia-cursor/base-theme.  Its two flat colours (outline
#1e1e2e and fill #b4befe) are mapped to the palette's surface_container and
primary roles.  Xcursor pixels are converted with a barycentric colour mix, so
antialiased edges and the baked-in drop shadow are preserved.
"""

from __future__ import annotations

import fcntl
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

import numpy as np

HOME = Path.home()
APP_DIR = Path(__file__).resolve().parent
BASE = APP_DIR / "base-theme"
CURMGR = APP_DIR / "curmgr.py"
DATA_HOME = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
ICONS = DATA_HOME / "icons"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "noctalia-cursor"
LOG = APP_DIR / "last-run.log"

# The two flat colours in the Catppuccin Mocha Lavender source art.
SRC_OUTLINE = (0x1E, 0x1E, 0x2E)  # Catppuccin Mocha Base
SRC_FILL = (0xB4, 0xBE, 0xFE)     # Catppuccin Mocha Lavender

# Pixel sizes the Cursor engine may ask for.  Writing the marker avoids a
# needless win2xcur check on every apply; the theme itself carries 16-96 px.
SIZES_MARKER = "16 20 24 25 30 32 35 40 48 56 60 64 72 80 88 96 100 120\n"
KEEP_THEMES = 3


def log(message: str) -> None:
    try:
        with LOG.open("a") as fh:
            fh.write(message.rstrip("\n") + "\n")
    except OSError:
        pass


def hex_rgb(value: str) -> tuple[int, int, int]:
    match = re.fullmatch(r"#?([0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?", value.strip())
    if not match:
        raise ValueError(f"not an RGB hex colour: {value!r}")
    raw = match.group(1)
    return int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16)


def hex_str(rgb: tuple[int, int, int]) -> str:
    return "#{:02x}{:02x}{:02x}".format(*rgb)


def read_colours(path: Path) -> tuple[tuple[int, int, int], tuple[int, int, int], str]:
    data = json.loads(path.read_text())
    primary = hex_rgb(data["primary"])
    outline = hex_rgb(data.get("surface_container") or data["surface"])
    mode = str(data.get("mode") or "dark")
    return primary, outline, mode


def theme_name(primary: tuple[int, int, int], outline: tuple[int, int, int]) -> str:
    # Readable and deterministic: the same palette reuses the same theme.
    return f"noctalia-cursor-{hex_str(primary)[1:]}-{hex_str(outline)[1:]}"


def source_size() -> int:
    """The saved Umbriel cursor size, before/after curmgr takes ownership."""
    managed = HOME / ".config" / "umbriel" / "cursor.toml"
    if managed.is_file():
        match = re.search(r"^\s*size\s*=\s*(\d+)", managed.read_text(errors="replace"), re.M)
        if match:
            return int(match.group(1))

    config = HOME / ".config" / "umbriel" / "config.toml"
    if config.is_file():
        text = config.read_text(errors="replace")
        section = re.search(r"^\s*\[input\.cursor\]\s*$", text, re.M)
        if section:
            tail = text[section.end():]
            end = re.search(r"^\s*\[", tail, re.M)
            body = tail[:end.start()] if end else tail
            match = re.search(r"^\s*size\s*=\s*(\d+)", body, re.M)
            if match:
                return int(match.group(1))

    value = os.environ.get("XCURSOR_SIZE", "")
    return int(value) if value.isdigit() and int(value) > 0 else 24


def rewrite_svg(text: str, outline: tuple[int, int, int], fill: tuple[int, int, int]) -> str:
    text = re.sub(r"#1e1e2e\b", hex_str(outline), text, flags=re.I)
    text = re.sub(r"#b4befe\b", hex_str(fill), text, flags=re.I)
    return text


def _mix_matrix() -> np.ndarray:
    """Inverse Gram matrix for the two source colours, as float64."""
    o = np.asarray(SRC_OUTLINE, dtype=np.float64)
    f = np.asarray(SRC_FILL, dtype=np.float64)
    gram = np.array([[o @ o, o @ f], [o @ f, f @ f]], dtype=np.float64)
    return np.linalg.inv(gram)


MIX = _mix_matrix()
O = np.asarray(SRC_OUTLINE, dtype=np.float64)
F = np.asarray(SRC_FILL, dtype=np.float64)


def recolour_xcursor(path: Path, outline: tuple[int, int, int], fill: tuple[int, int, int]) -> None:
    """Recolour every image chunk in an Xcursor file in place.

    Xcursor stores little-endian premultiplied ARGB.  A source pixel is a mix of
    black (shadow), the outline and the fill: P = wo*O + wf*F.  Solving that
    least-squares mix and rebuilding it from the target colours keeps alpha,
    antialiasing and the shadow intact.
    """
    data = bytearray(path.read_bytes())
    if data[:4] != b"Xcur":
        return

    header_size, ntoc = struct.unpack_from("<II", data, 4)[0], struct.unpack_from("<I", data, 12)[0]
    new_o = np.asarray(outline, dtype=np.float64)
    new_f = np.asarray(fill, dtype=np.float64)

    for index in range(ntoc):
        _type, _subtype, pos = struct.unpack_from("<III", data, header_size + index * 12)
        if pos + 36 > len(data):
            continue
        chunk = struct.unpack_from("<IIIIIIIII", data, pos)
        hs, ctype, _sub, _ver, width, height, _xh, _yh, _delay = chunk
        if ctype != 0xFFFD0002:
            continue
        start = pos + hs
        count = width * height * 4
        if start + count > len(data) or count == 0:
            continue

        pixels = np.frombuffer(data, dtype=np.uint8, count=count, offset=start).reshape(-1, 4)
        blue = pixels[:, 0].astype(np.float64)
        green = pixels[:, 1].astype(np.float64)
        red = pixels[:, 2].astype(np.float64)

        d_o = red * O[0] + green * O[1] + blue * O[2]
        d_f = red * F[0] + green * F[1] + blue * F[2]
        wo = MIX[0, 0] * d_o + MIX[0, 1] * d_f
        wf = MIX[1, 0] * d_o + MIX[1, 1] * d_f
        np.maximum(wo, 0.0, out=wo)
        np.maximum(wf, 0.0, out=wf)

        out = np.empty_like(pixels)
        out[:, 0] = np.clip(np.rint(wo * new_o[2] + wf * new_f[2]), 0, 255).astype(np.uint8)
        out[:, 1] = np.clip(np.rint(wo * new_o[1] + wf * new_f[1]), 0, 255).astype(np.uint8)
        out[:, 2] = np.clip(np.rint(wo * new_o[0] + wf * new_f[0]), 0, 255).astype(np.uint8)
        out[:, 3] = pixels[:, 3]
        data[start:start + count] = out.tobytes()

    path.write_bytes(data)


def build_theme(name: str, primary: tuple[int, int, int], outline: tuple[int, int, int]) -> Path:
    final = ICONS / name
    if (final / "cursors").is_dir() and (final / "manifest.hl").is_file():
        return final
    if not (BASE / "cursors").is_dir():
        raise RuntimeError(f"base cursor theme is missing: {BASE}")

    ICONS.mkdir(parents=True, exist_ok=True)
    staging = ICONS / f".{name}.build-{os.getpid()}"
    if staging.exists():
        shutil.rmtree(staging)
    try:
        shutil.copytree(BASE, staging, symlinks=True)

        (staging / "index.theme").write_text(
            "[Icon Theme]\n"
            "Name=Noctalia Cursor\n"
            "Comment=Generated from the active Noctalia palette\n"
            "Inherits=Adwaita\n"
        )
        (staging / "manifest.hl").write_text(
            'name = Noctalia Cursor\n'
            'description = Generated from the active Noctalia palette\n'
            'version = "1.0"\n'
            'cursors_directory = hyprcursors\n'
        )

        for cursor in (staging / "cursors").iterdir():
            if cursor.is_symlink() or not cursor.is_file():
                continue
            recolour_xcursor(cursor, outline, primary)

        for svg in (staging / "cursors_scalable").rglob("*.svg"):
            svg.write_text(rewrite_svg(svg.read_text(errors="replace"), outline, primary))

        for source in sorted((BASE / "hyprcursors").glob("*.hlc")):
            destination = staging / "hyprcursors" / source.name
            with zipfile.ZipFile(source) as zin, zipfile.ZipFile(
                destination, "w", zipfile.ZIP_DEFLATED
            ) as zout:
                for info in zin.infolist():
                    payload = zin.read(info.filename)
                    if info.filename.lower().endswith(".svg"):
                        payload = rewrite_svg(
                            payload.decode("utf-8"), outline, primary
                        ).encode("utf-8")
                    entry = zipfile.ZipInfo(info.filename, date_time=info.date_time)
                    entry.compress_type = zipfile.ZIP_DEFLATED
                    entry.external_attr = info.external_attr
                    zout.writestr(entry, payload)

        (staging / ".curmgr-sizes").write_text(SIZES_MARKER)
        os.replace(staging, final)
    except BaseException:
        shutil.rmtree(staging, ignore_errors=True)
        raise
    return final


def prune_themes(keep: Path) -> None:
    themes = sorted(
        (p for p in ICONS.glob("noctalia-cursor-*") if p.is_dir()),
        key=lambda p: p.stat().st_mtime,
        reverse=True,
    )
    remaining = [p for p in themes if p != keep][: max(0, KEEP_THEMES - 1)]
    for old in themes:
        if old != keep and old not in remaining:
            shutil.rmtree(old, ignore_errors=True)


def apply_theme(name: str, size: int) -> None:
    proc = subprocess.run(
        [sys.executable, str(CURMGR), "apply", name, str(size)],
        capture_output=True,
        text=True,
        timeout=60,
    )
    output = (proc.stdout or "").strip()
    try:
        result = json.loads(output)
    except json.JSONDecodeError:
        result = {"ok": False, "error": output or proc.stderr.strip()}
    if proc.returncode != 0 or not result.get("ok"):
        failed = result.get("failed") or {}
        detail = result.get("error") or proc.stderr.strip() or "unknown error"
        if failed:
            detail = f"{detail}; failed layers: {failed}"
        raise RuntimeError(detail)
    log(f"{name} applied at size {size}: {output}")


def main(argv: list[str]) -> int:
    args = [a for a in argv[1:] if a != "--no-apply"]
    colours_path = Path(args[0]) if args else CACHE_DIR / "colors.json"
    do_apply = "--no-apply" not in argv[1:]

    primary, outline, _mode = read_colours(colours_path)
    name = theme_name(primary, outline)

    with (APP_DIR / ".lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        theme = build_theme(name, primary, outline)
        size = source_size()
        if do_apply:
            apply_theme(name, size)
            prune_themes(theme)
        log(
            f"{name}: primary={hex_str(primary)} outline={hex_str(outline)} "
            f"size={size} applied={do_apply}"
        )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main(sys.argv))
    except Exception as exc:  # noqa: BLE001 - Noctalia shows stderr beginning with Warning:
        message = f"Warning: Noctalia cursor sync failed: {exc}"
        log(message)
        print(message, file=sys.stderr)
        raise SystemExit(1)

#!/usr/bin/env python3
"""Процедурные текстуры ЛиАЗ-677 (салон, кузов, резина, стекло).

Пишет PNG в assets/models/vehicles/liaz-677/textures/.
Без сторонних библиотек: шум на хэше и упаковка PNG через zlib.
"""

from __future__ import annotations

import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "models" / "vehicles" / "liaz-677" / "textures"


def _hash(x: int, y: int, seed: int) -> int:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return n ^ (n >> 16)


def _noise(x: int, y: int, seed: int) -> float:
    return (_hash(x, y, seed) & 0xFFFF) / 65535.0


def _png(path: Path, w: int, h: int, rgba: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = bytearray()
    stride = w * 4
    for y in range(h):
        raw.append(0)
        raw.extend(rgba[y * stride : (y + 1) * stride])
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _fill(w: int, h: int, fn) -> bytearray:
    buf = bytearray(w * h * 4)
    i = 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = fn(x, y)
            buf[i] = r
            buf[i + 1] = g
            buf[i + 2] = b
            buf[i + 3] = a
            i += 4
    return buf


def _clamp(v: int) -> int:
    return 0 if v < 0 else 255 if v > 255 else v


def paint_cream(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x // 2, y // 2, 3)
    grit = _noise(x, y, 11)
    # Вертикальные швы панелей и лёгкая грязь к низу.
    seam = 18 if (x % 64) < 2 else 0
    dirt = int((1.0 - y / 255.0) * 16 * grit)
    base = (214, 186, 96)
    r = _clamp(base[0] + int((n - 0.5) * 18) - seam - dirt)
    g = _clamp(base[1] + int((n - 0.5) * 14) - seam - dirt)
    b = _clamp(base[2] + int((n - 0.5) * 10) - seam // 2 - dirt // 2)
    return r, g, b, 255


def paint_red(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x, y, 5)
    return _clamp(148 + int((n - 0.5) * 20)), _clamp(28 + int(n * 8)), _clamp(32 + int(n * 6)), 255


def plastic_beige(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x // 3, y // 3, 9)
    groove = 22 if (y % 28) > 24 else 0
    return _clamp(176 + int((n - 0.5) * 12) - groove), _clamp(160 + int((n - 0.5) * 10) - groove), _clamp(132 + int((n - 0.5) * 8)), 255


def linoleum(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x, y, 21)
    cell = ((x // 16) + (y // 16)) % 2
    base = (92, 78, 58) if cell == 0 else (78, 86, 62)
    spec = 28 if (x % 16 == 0 or y % 16 == 0) else 0
    wear = int(_noise(x // 8, y // 4, 4) * 18)
    return _clamp(base[0] + int((n - 0.5) * 16) + wear - spec), _clamp(base[1] + int((n - 0.5) * 12) + wear // 2 - spec), _clamp(base[2] + int((n - 0.5) * 8)), 255


def vinyl(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x, y, 17)
    rib = 14 if (y % 6) < 2 else 0
    return _clamp(92 + int((n - 0.5) * 20) - rib), _clamp(48 + int((n - 0.5) * 12)), _clamp(32 + int(n * 8)), 255


def rubber(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x, y, 13)
    groove = 26 if (x % 18) < 3 else 0
    v = _clamp(28 + int(n * 18) - groove)
    return v, v, v + 2, 255


def metal(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x // 2, y, 8)
    scratch = 20 if _noise(x, y // 3, 2) > 0.92 else 0
    v = _clamp(118 + int((n - 0.5) * 30) - scratch)
    return v, _clamp(v - 4), _clamp(v - 8), 255


def roof_dark(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x // 2, y // 2, 6)
    v = _clamp(62 + int((n - 0.5) * 16))
    return v, _clamp(v + 2), _clamp(v + 4), 255


def glass(x: int, y: int) -> tuple[int, int, int, int]:
    n = _noise(x, y, 15)
    streak = 30 if (x + y // 3) % 37 < 2 else 0
    r = _clamp(150 + int((n - 0.5) * 20) + streak)
    g = _clamp(180 + int((n - 0.5) * 16) + streak)
    b = _clamp(190 + int((n - 0.5) * 12))
    return r, g, b, 150


def lamp(x: int, y: int) -> tuple[int, int, int, int]:
    cx, cy = x - 32, y - 32
    d = (cx * cx + cy * cy) ** 0.5
    hot = 255 if d < 10 else 210 if d < 22 else 140
    return hot, _clamp(hot - 10), _clamp(int(hot * 0.7)), 255


def destination(x: int, y: int) -> tuple[int, int, int, int]:
    # Жёлтое табло; чёрная рамка. Надпись ставит Label3D поверх.
    border = x < 6 or y < 6 or x >= 506 or y >= 122
    if border:
        return 18, 16, 14, 255
    n = _noise(x, y, 19)
    return _clamp(210 + int((n - 0.5) * 10)), _clamp(176 + int((n - 0.5) * 8)), 48, 255


def main() -> None:
    specs = {
        "paint_cream.png": (256, 256, paint_cream),
        "paint_red.png": (128, 64, paint_red),
        "plastic_beige.png": (256, 256, plastic_beige),
        "linoleum.png": (256, 256, linoleum),
        "vinyl_seat.png": (128, 128, vinyl),
        "rubber.png": (128, 128, rubber),
        "metal.png": (128, 128, metal),
        "roof.png": (128, 128, roof_dark),
        "glass.png": (128, 128, glass),
        "lamp.png": (64, 64, lamp),
        "destination.png": (512, 128, destination),
    }
    for name, (w, h, fn) in specs.items():
        _png(OUT / name, w, h, _fill(w, h, fn))
        print(name)


if __name__ == "__main__":
    main()

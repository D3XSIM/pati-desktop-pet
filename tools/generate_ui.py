#!/usr/bin/env python3
"""Konuşma balonu görsellerini üretir (dış kütüphane gerekmez).

    python tools/generate_ui.py           assets/ui/*.png dosyalarını yazar
    python tools/generate_ui.py --check   CI: dosyalar piksel piksel güncel mi?

Karakterler artık 3D voxel modellerdir: bkz. tools/build_packs.py
"""
from __future__ import annotations

import os
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUTLINE = (43, 29, 46, 255)
FILL = (255, 250, 240, 255)
CLEAR = (0, 0, 0, 0)


def encode_png(width: int, height: int, rows: list[bytes]) -> tuple[bytes, bytes]:
    raw = b"".join(b"\x00" + row for row in rows)

    def chunk(kind: bytes, data: bytes) -> bytes:
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    return png, raw


def decode_pixels(path: str) -> bytes | None:
    if not os.path.exists(path):
        return None
    data = open(path, "rb").read()
    pos, idat = 8, b""
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        if data[pos + 4:pos + 8] == b"IDAT":
            idat += data[pos + 8:pos + 8 + length]
        pos += 12 + length
    return zlib.decompress(idat)


def bubble() -> tuple[int, int, list[bytes]]:
    """12x12, 1 px kontur, köşeleri yuvarlatılmış (9-slice için)."""
    size = 12
    rows = []
    for y in range(size):
        row = bytearray()
        for x in range(size):
            ex, ey = min(x, size - 1 - x), min(y, size - 1 - y)
            if ex + ey < 2:
                px = OUTLINE if (ex == 1 and ey == 1) else CLEAR
            elif ex == 0 or ey == 0:
                px = OUTLINE
            else:
                px = FILL
            row += bytes(px)
        rows.append(bytes(row))
    return size, size, rows


def tail() -> tuple[int, int, list[bytes]]:
    """8x5, aşağı bakan üçgen; üst satır balonla birleşir."""
    art = ["ownnnnwo", ".owwwwo.", "..owwo..", "...oo...", "........"]
    colors = {"o": OUTLINE, "w": FILL, "n": FILL, ".": CLEAR}
    return 8, 5, [b"".join(bytes(colors[c]) for c in line) for line in art]


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    check = "--check" in sys.argv
    stale = []
    for name, fn in (("bubble.png", bubble), ("bubble_tail.png", tail)):
        path = os.path.join(ROOT, "assets", "ui", name)
        w, h, rows = fn()
        png, raw = encode_png(w, h, rows)
        if check:
            if decode_pixels(path) != raw:
                stale.append(name)
            continue
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(png)
        print("yazıldı: assets/ui/" + name)
    if check:
        if stale:
            print("Güncel değil (python tools/generate_ui.py çalıştır):", ", ".join(stale))
            sys.exit(1)
        print("Arayüz görselleri güncel.")


if __name__ == "__main__":
    main()

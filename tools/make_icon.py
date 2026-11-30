#!/usr/bin/env python3
"""icon.png'den Windows simgesi (installer/pati.ico) üretir; kurulum programı bunu kullanır.

Piksel art bulanıklaşmasın diye boyutlar tam katlarla (en yakın komşu) üretilir:
96 px kaynaktan 16, 32, 48, 96 ve 192 px. Her boyut ICO içine PNG olarak gömülür.

Kullanım:
    python tools/make_icon.py          simgeyi üret
    python tools/make_icon.py --check  CI: dosya güncel mi?
"""
from __future__ import annotations

import os
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_ui import encode_png  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "icon.png")
OUT = os.path.join(ROOT, "installer", "pati.ico")
SIZES = (16, 32, 48, 96, 192)


def read_rgba(path: str) -> tuple[int, int, list[list[bytes]]]:
    """8 bit RGBA PNG'yi okur (tüm satır filtreleri desteklenir)."""
    data = open(path, "rb").read()
    pos, idat = 8, b""
    w = h = 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            w, h, depth, ctype = struct.unpack(">IIBB", body[:10])
            if depth != 8 or ctype != 6:
                sys.exit("icon.png 8 bit RGBA olmalı")
        elif kind == b"IDAT":
            idat += body
        pos += 12 + length
    raw = zlib.decompress(idat)
    stride = w * 4
    prev = bytearray(stride)
    rows = []
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - 4] if i >= 4 else 0
            b = prev[i]
            c = prev[i - 4] if i >= 4 else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        prev = line
        rows.append([bytes(line[x * 4:x * 4 + 4]) for x in range(w)])
    return w, h, rows


def scaled(w: int, h: int, px: list[list[bytes]], size: int) -> bytes:
    rows = []
    for y in range(size):
        sy = y * h // size
        rows.append(b"".join(px[sy][x * w // size] for x in range(size)))
    return encode_png(size, size, rows)[0]


def build() -> bytes:
    w, h, px = read_rgba(SRC)
    images = [scaled(w, h, px, s) for s in SIZES]
    out = struct.pack("<HHH", 0, 1, len(images))
    offset = 6 + 16 * len(images)
    for s, png in zip(SIZES, images):
        dim = 0 if s >= 256 else s
        out += struct.pack("<BBBBHHII", dim, dim, 0, 0, 1, 32, len(png), offset)
        offset += len(png)
    return out + b"".join(images)


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    ico = build()
    if "--check" in sys.argv:
        if not os.path.exists(OUT) or open(OUT, "rb").read() != ico:
            print("installer/pati.ico güncel değil (python tools/make_icon.py çalıştır)")
            sys.exit(1)
        print("Simge güncel.")
        return
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "wb") as f:
        f.write(ico)
    print(f"yazıldı: installer/pati.ico ({len(ico)} bayt, {', '.join(map(str, SIZES))} px)")


if __name__ == "__main__":
    main()

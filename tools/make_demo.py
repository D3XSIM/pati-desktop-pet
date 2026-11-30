#!/usr/bin/env python3
"""README için animasyonlu demo üretir: docs/images/demo.png (APNG).

Kuki ve Nane sahnede el sallar, birbirine doğru yürür, sevinir, dans eder ve uyur.
Kareler doğrudan paketlerin sprite sayfalarından alınır (packs/*/sprites.png).
GitHub, README'deki animasyonlu PNG'leri (APNG) oynatır. Dış kütüphane gerekmez.

Kullanım:  python tools/make_demo.py
"""
from __future__ import annotations

import json
import os
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pixel_art_import import read_png  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FPS = 10
SCALE = 2
W, H = 560, 200


class Pet:
    def __init__(self, pack_id):
        d = os.path.join(ROOT, "packs", pack_id)
        self.info = json.load(open(os.path.join(d, "pet.json"), encoding="utf-8"))
        _, _, self.sheet = read_png(os.path.join(d, "sprites.png"), keep_alpha=True)
        self.fw, self.fh = self.info["frame_size"]
        self.ax, self.ay = self.info["anchor"]

    def frame(self, anim, t):
        a = self.info["animations"].get(anim) or self.info["animations"]["idle"]
        n = a["frames"]
        i = int(t * a["fps"])
        i = i % n if a["loop"] else min(i, n - 1)
        x0, y0 = i * self.fw, a["row"] * self.fh
        return [row[x0:x0 + self.fw] for row in self.sheet[y0:y0 + self.fh]]


def blit(canvas, frame, x, ground, anchor, flip):
    ax, ay = anchor
    fh, fw = len(frame), len(frame[0])
    for fy in range(fh):
        for fx in range(fw):
            c = frame[fy][fw - 1 - fx if flip else fx]
            if not c:
                continue
            for sy in range(SCALE):
                for sx in range(SCALE):
                    px = int(x + (fx - ax) * SCALE + sx)
                    py = int(ground + (fy - ay) * SCALE + sy)
                    if 0 <= px < W and 0 <= py < H:
                        under = canvas[py][px]
                        a = c[3] / 255
                        if under is None or a >= 1:
                            canvas[py][px] = c if a >= 1 or under is None else c
                        else:
                            canvas[py][px] = tuple(int(c[k] * a + under[k] * (1 - a)) for k in range(3)) + \
                                             (max(c[3], under[3]),)


# (süre saniye, animasyon, kuki x başlangıç→bitiş, nane x başlangıç→bitiş)
SCENES = [
    (1.6, "wave", (90, 90), (470, 470)),
    (2.0, "walk", (90, 200), (470, 360)),
    (1.6, "happy", (200, 200), (360, 360)),
    (1.6, "dance", (200, 200), (360, 360)),
    (2.0, "sleep", (200, 200), (360, 360)),
    (0.8, "blink", (200, 200), (360, 360)),
]


def render_frames():
    kuki, nane = Pet("kuki"), Pet("nane")
    ground = H - 14
    frames = []
    for dur, anim, (k0, k1), (n0, n1) in SCENES:
        n = int(dur * FPS)
        for i in range(n):
            t = i / FPS
            k = i / max(1, n - 1)
            canvas = [[None] * W for _ in range(H)]
            blit(canvas, kuki.frame(anim, t), k0 + (k1 - k0) * k, ground, (kuki.ax, kuki.ay), False)
            blit(canvas, nane.frame(anim, t), n0 + (n1 - n0) * k, ground, (nane.ax, nane.ay), True)
            frames.append(canvas)
    return frames


def write_apng(path, frames, fps):
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    def raw(canvas):
        return zlib.compress(b"".join(b"\x00" + b"".join(bytes(c) if c else b"\x00\x00\x00\x00" for c in row)
                                      for row in canvas), 9)

    out = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0))
    out += chunk(b"acTL", struct.pack(">II", len(frames), 0))
    seq = 0
    for i, canvas in enumerate(frames):
        out += chunk(b"fcTL", struct.pack(">IIIIIHHBB", seq, W, H, 0, 0, 1, fps, 1, 0))
        seq += 1
        data = raw(canvas)
        if i == 0:
            out += chunk(b"IDAT", data)
        else:
            out += chunk(b"fdAT", struct.pack(">I", seq) + data)
            seq += 1
    out += chunk(b"IEND", b"")
    open(path, "wb").write(out)
    return len(out)


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    frames = render_frames()
    path = os.path.join(ROOT, "docs", "images", "demo.png")
    size = write_apng(path, frames, FPS)
    print(f"yazıldı: docs/images/demo.png ({len(frames)} kare, {size // 1024} KB)")
    if "--still" in sys.argv:   # kontrol için: birkaç karenin tek görselde dökümü
        idx = [0, 20, 36, 52, 68, 88]
        rows = []
        for y in range(H):
            rows.append(b"".join(b"".join(bytes(c) if c else bytes((240, 240, 246, 255)) for c in frames[i][y]) for i in idx))
        def chunk(kind, data):
            body = kind + data
            return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W * len(idx), H, 8, 6, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(b"".join(b"\x00" + r for r in rows), 6)) + chunk(b"IEND", b"")
        open(sys.argv[sys.argv.index("--still") + 1], "wb").write(png)


if __name__ == "__main__":
    main()

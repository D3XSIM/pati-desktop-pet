#!/usr/bin/env python3
"""Pati'nin piksel art karakterlerini kodla çizer (96x96, 4 tonlu gölge, koyu kontur).

Nasıl çalışır?
  - Karakter parçalardan oluşur: kuyruk, gövde, kalça, patiler, kafa, kulaklar, yüz...
  - Her parça bir "malzeme" ile boyanır. Malzemenin 4 tonu var: açık, ana, gölge, derin gölge.
    Işık sol üstten gelir, bu yüzden her parçanın sağ alt tarafı koyulaşır.
  - Her parça kendi koyu konturunu çizer. Böylece öndeki parçalar iç çizgi oluşturur.
  - Öndeki parça, arkasındaki parçaya hafif bir gölge düşürür (derinlik hissi).
  - Animasyon kareleri, aynı çizimin parametreleri (duruş, göz, ağız, kol...) değiştirilerek üretilir.

Çıktılar:
  examples/pixel/<id>/sprites.png  (her animasyon bir satır, kareler soldan sağa)
  examples/pixel/<id>/pet.json
  examples/pixel/karakterler.png
Bu örnek karakterler varsayılan olarak yüklenmez; denemek için klasörü paket klasörüne kopyala.
(Kuki elle çizilmiştir: art/kuki ve tools/build_art_packs.py)

Kullanım:
  python tools/draw_pixel_pets.py                     hepsini yaz
  python tools/draw_pixel_pets.py --check             CI: dosyalar güncel mi?
  python tools/draw_pixel_pets.py --preview shiba wave [kare] [--x 4] [--out yol.png]
"""
from __future__ import annotations

import json
import math
import os
import re
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pet_texts import PACK_INFO  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W = H = 96
GROUND = 90

# ---------------------------------------------------------------------- PNG


def png_bytes(width, height, rows):
    raw = b"".join(b"\x00" + r for r in rows)

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    out = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    out += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    return out, raw


def png_pixels(path):
    if not os.path.exists(path):
        return None
    data = open(path, "rb").read()
    pos, idat = 8, b""
    while pos < len(data):
        n = struct.unpack(">I", data[pos:pos + 4])[0]
        if data[pos + 4:pos + 8] == b"IDAT":
            idat += data[pos + 8:pos + 8 + n]
        pos += 12 + n
    return zlib.decompress(idat)


# ------------------------------------------------------------------ Renkler

def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mat(light, base, shade, deep):
    """Malzeme: (açık, ana, gölge, derin gölge)"""
    return tuple(hexc(x) for x in (light, base, shade, deep))


def darker(m):
    """Uzaktaki (arkada kalan) parçalar için bir ton koyu malzeme."""
    return (m[1], m[2], m[3], m[3])


OUTLINE = hexc("33202c")
EYE = hexc("2a1826")
IRIS = hexc("6b3847")
IRIS2 = hexc("98586a")
WHITE = (255, 255, 255)
CREAM = mat("ffffff", "fdf8f4", "ddd0df", "c2b2cc")
PINK = mat("ffd0d6", "f6a5b0", "e07f90", "c4687a")
PAD = hexc("8a4a58")
BLUSH = hexc("f9a8b4")
SHADOW_RGBA = (52, 26, 48, 64)
FX = {"h": hexc("ff5a7a"), "H": hexc("ffb0c0"), "z": hexc("a9b8ff"), "n": hexc("7cc8ff"),
      "g": hexc("e4dcf0"), "s": hexc("fff1a8"), "S": hexc("ffffff"), "q": hexc("7ccfff")}

TAN = mat("ecb780", "dc9c5e", "bf7b48", "9c5d36")
ORANGE = mat("ffc88a", "f5a557", "d88140", "b0602a")
FOXRED = mat("ff9d62", "ef6f35", "cd5424", "a33e18")
DARK = mat("6a4a50", "43292e", "301a1f", "221216")
NAVY = mat("6474cc", "4453ab", "333f88", "252e66")
BEAK = mat("ffd88a", "ffb03c", "e98c1e", "c06e10")
GREEN = mat("aaecb6", "79d28f", "56ae6e", "3c8a54")
GREEN_BELLY = mat("fbfff4", "ecfcdc", "cbe7bd", "a8cc9c")
LIME = mat("c0f49a", "92da64", "6cb844", "4c922e")
LIME_BELLY = mat("f6ffea", "e4f9cd", "c3e2a8", "a0c486")
MAGENTA = mat("ffc4e8", "ff80ca", "e0559e", "b83c80")

# Kafa yerel koordinatları: (0, 0) kafanın merkezi, x sağa, y aşağı. Yüz 3/4 sağa dönüktür.
# ear = (uç_x, uç_y, dış_taban_x, iç_taban_x, iç_taban_y)   face = beyaz yüz bölgeleri [(x, y, rx, ry)]
SPECIES = {
    "shiba": dict(rig="quad", fur=TAN, legs=CREAM, paws=CREAM, bib=CREAM, thigh=True, head=(27, 20.5),
                  ear=(20, -30, 25, 5, -17), face=[(3, 13.5, 24, 8.5), (5.5, 7, 7.5, 7)], brows=True,
                  nose=EYE, tail="curl", tilt=-15),
    "kedi": dict(rig="quad", fur=ORANGE, legs=ORANGE, paws=CREAM, bib=CREAM, head=(26, 20),
                 ear=(20, -31, 26.5, 6, -17), face=[(6.5, 11.5, 10.5, 6.5)], stripes=hexc("c5652a"),
                 nose=hexc("e7788b"), tail="long", tilt=-12),
    "tilki": dict(rig="quad", fur=FOXRED, legs=DARK, paws=DARK, bib=CREAM, head=(26, 19.5),
                  ear=(19, -35, 26, 4, -16), ear_tip=DARK, face=[(3, 13.5, 25, 8), (6, 8, 7.5, 7.5)], tufts=True,
                  nose=EYE, tail="fluffy", tilt=-13),
    "uzayli": dict(rig="quad", fur=LIME, legs=LIME, paws=LIME, bib=LIME_BELLY, head=(26, 21), ear="antenna",
                   face=[(5, 13, 14, 6)], face_mat=LIME_BELLY, nose=None, tail=None, eye_r=(5.2, 6.0), tilt=-10),
    "penguen": dict(rig="penguin", fur=NAVY),
    "kurbaga": dict(rig="frog", fur=GREEN),
}

# ------------------------------------------------------------------ Şekiller


def ellipse(cx, cy, rx, ry, angle=0.0):
    m = set()
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    rr = max(rx, ry) + 1
    for y in range(int(cy - rr) - 1, int(cy + rr) + 2):
        for x in range(int(cx - rr) - 1, int(cx + rr) + 2):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            u = (dx * ca + dy * sa) / rx
            v = (-dx * sa + dy * ca) / ry
            if u * u + v * v <= 1.0:
                m.add((x, y))
    return m


def polygon(pts):
    m = set()
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    for y in range(int(min(ys)) - 1, int(max(ys)) + 2):
        for x in range(int(min(xs)) - 1, int(max(xs)) + 2):
            px, py, inside = x + 0.5, y + 0.5, False
            j = len(pts) - 1
            for i in range(len(pts)):
                xi, yi = pts[i]
                xj, yj = pts[j]
                if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi + 1e-9) + xi:
                    inside = not inside
                j = i
            if inside:
                m.add((x, y))
    return m


def capsule(points, r0, r1=None):
    """Noktalardan geçen, kalınlığı r0'dan r1'e değişen yuvarlak uçlu şekil."""
    r1 = r0 if r1 is None else r1
    m = set()
    total = sum(math.dist(a, b) for a, b in zip(points, points[1:])) or 1.0
    walked = 0.0
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        seg = math.dist((x0, y0), (x1, y1))
        steps = int(seg * 2) + 1
        for i in range(steps + 1):
            t = i / steps
            r = r0 + (r1 - r0) * ((walked + seg * t) / total)
            m |= ellipse(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, r, r)
        walked += seg
    return m


def rot(cx, cy, dx, dy, angle):
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    return cx + dx * ca - dy * sa, cy + dx * sa + dy * ca


# ------------------------------------------------------------------ Tuval


class Canvas:
    def __init__(self):
        self.px = [[None] * W for _ in range(H)]
        self.darker = {}          # renk → bir ton koyusu (gölge düşürmek için)

    def part(self, mask, m, k=None, hl=0, outline=True, clip=None, cast=False):
        """Parçayı boyar: düz ana renk + sağ altta k piksellik hilal gölge (+ isteğe bağlı sol üst ışık).
        Kendi konturunu çizer; cast=True ise altındaki parçalara gölge düşürür."""
        if clip is not None:
            mask = mask & clip
        mask = {(x, y) for (x, y) in mask if 0 <= x < W and 0 <= y < H}
        if not mask:
            return mask
        light, base, shade, deep = m
        self.darker.update({light: base, base: shade, shade: deep, deep: deep})
        if k is None:
            xs = [p[0] for p in mask]
            ys = [p[1] for p in mask]
            d = min(max(xs) - min(xs), max(ys) - min(ys)) + 1
            k = 1 if d < 8 else 2 if d < 16 else 3 if d < 30 else 4
        if cast:
            self._cast(mask)
        if outline:
            for (x, y) in mask:
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if (nx, ny) not in mask and 0 <= nx < W and 0 <= ny < H:
                        self.px[ny][nx] = OUTLINE
        kx = max(1, round(k * 0.45)) if k else 0
        for (x, y) in mask:
            col = base
            if k and (x + kx, y + k) not in mask:
                col = shade
            elif hl and (x - hl, y - hl) not in mask:
                col = light
            self.px[y][x] = col
        return mask

    def _cast(self, mask):
        """Öndeki parçanın hemen altına düşen gölge."""
        done = set()
        for (x, y) in mask:
            for dx, dy in ((0, 2), (0, 3), (1, 3)):
                p = (x + dx, y + dy)
                if p in mask or p in done or not (0 <= p[0] < W and 0 <= p[1] < H):
                    continue
                cur = self.px[p[1]][p[0]]
                if cur in self.darker and cur != OUTLINE:
                    self.px[p[1]][p[0]] = self.darker[cur]
                    done.add(p)

    def dot(self, x, y, col):
        x, y = math.floor(x), math.floor(y)
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = col

    def fill(self, mask, col):
        for (x, y) in mask:
            if 0 <= x < W and 0 <= y < H:
                self.px[y][x] = col

    def stroke(self, pts, col, thick=1):
        """Noktalardan geçen 1 (ya da 2) piksel kalınlığında çizgi."""
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            n = int(math.dist((x0, y0), (x1, y1)) * 3) + 1
            for i in range(n + 1):
                t = i / n
                x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                self.dot(x, y, col)
                if thick > 1:
                    self.dot(x, y + 1, col)

    def stamp(self, rows, x0, y0, scale=2):
        """Küçük desen (kalp, Z, nota...) – kendi konturuyla."""
        mask = {}
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch != ".":
                    for a in range(scale):
                        for b in range(scale):
                            mask[(x0 + i * scale + a, y0 + j * scale + b)] = FX[ch]
        for (x, y) in mask:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) not in mask:
                    self.dot(nx, ny, OUTLINE)
        for (x, y), col in mask.items():
            self.dot(x, y, col)

    def rgba_row(self, y, scale=1):
        out = bytearray()
        for col in self.px[y]:
            px = (0, 0, 0, 0) if col is None else (col if len(col) == 4 else (*col, 255))
            out += bytes(px) * scale
        return bytes(out)


# --------------------------------------------------------------- Desenler

HEART = [".hh.hh.", "hHhhhhh", "hhhhhhh", ".hhhhh.", "..hhh..", "...h..."]
ZED = ["zzzz", "...z", "..z.", ".z..", "zzzz"]
SMALLZ = ["zzz", ".z.", "zzz"]
NOTE = ["..nnnn", "..n..n", "..n..n", "nnn.nnn", "nnn.nnn"]
SPARK = ["..s..", "..s..", "ssSss", "..s..", "..s.."]
TINY = [".s.", "sSs", ".s."]

# ------------------------------------------------------------------- Yüz


def draw_eye(c, kind, x, y, rx, ry, tilt, side, shift=0.0):
    """side: -1 sol göz, +1 sağ göz. (x, y) gözün merkezi."""
    P = lambda dx, dy: rot(x, y, dx, dy, tilt)
    if kind in ("open", "look", "up", "wide"):
        k = 1.15 if kind == "wide" else 1.0
        m = ellipse(x, y, rx * k, ry * k, tilt)
        c.fill(m, EYE)
        for (px, py) in m:
            lx, ly = rot(0, 0, px + 0.5 - x, py + 0.5 - y, -tilt)
            if ly > ry * 0.3:
                c.px[py][px] = IRIS if 0 <= px < W and 0 <= py < H else None
            if ly > ry * 0.66 and abs(lx) < rx * 0.62 and 0 <= px < W and 0 <= py < H:
                c.px[py][px] = IRIS2
        up = -ry * 0.18 if kind == "up" else 0.0
        hx, hy = P(-rx * 0.34 + shift, -ry * 0.42 + up)
        c.fill(ellipse(hx, hy, rx * 0.44, rx * 0.44), WHITE)
        sx_, sy_ = P(rx * 0.42 + shift, ry * 0.34 + up)
        c.fill(ellipse(sx_, sy_, 1.0, 1.0), WHITE)
    elif kind == "half":
        m = ellipse(x, y, rx, ry, tilt)
        low = {(px, py) for (px, py) in m if rot(0, 0, px + 0.5 - x, py + 0.5 - y, -tilt)[1] > -0.5}
        c.fill(low, EYE)
        c.fill({(px, py) for (px, py) in low if rot(0, 0, px + 0.5 - x, py + 0.5 - y, -tilt)[1] > ry * 0.45}, IRIS)
        c.stroke([P(-rx - 0.5, -0.5), P(rx + 0.5, -0.5)], EYE)
    elif kind == "closed":
        c.stroke([P(-rx, 0), P(-rx * 0.5, 1.6), P(0, 2.2), P(rx * 0.5, 1.6), P(rx, 0)], EYE, 2)
    elif kind == "happy":
        c.stroke([P(-rx, 2), P(-rx * 0.5, -0.8), P(0, -1.8), P(rx * 0.5, -0.8), P(rx, 2)], EYE, 2)
    elif kind == "x":
        c.stroke([P(-3.5, -3.5), P(3.5, 3.5)], EYE, 2)
        c.stroke([P(-3.5, 3.5), P(3.5, -3.5)], EYE, 2)
    elif kind == "sad":
        m = ellipse(*P(0, 1.2), rx * 0.95, ry * 0.88, tilt)
        c.fill(m, EYE)
        c.fill({(px, py) for (px, py) in m if rot(0, 0, px + 0.5 - x, py + 0.5 - y, -tilt)[1] > ry * 0.45}, IRIS)
        c.fill(ellipse(*P(-rx * 0.3, -0.2), 1.7, 1.7), WHITE)
        c.fill(ellipse(*P(rx * 0.35, ry * 0.55), 1.0, 1.0), WHITE)
        c.stroke([P(-side * 4.5, -ry - 4.6), P(side * 3.5, -ry - 2.2)], EYE, 2)


def draw_mouth(c, kind, P, wide=False, nose=True):
    """P: ağız merkezine göre (dx, dy) → ekran noktası."""
    if kind == "smile":
        if wide:
            c.stroke([P(-10, -1), P(-8, 1), P(-4, 2.2), P(0, 2.5), P(4, 2.2), P(8, 1), P(10, -1)], EYE)
        else:
            if nose:
                c.stroke([P(0, -2.5), P(0, 0.5)], EYE)
            c.stroke([P(0, 0.5), P(-1.8, 2.2), P(-4.2, 2.0), P(-5.5, 0.4)], EYE)
            c.stroke([P(0, 0.5), P(1.8, 2.2), P(4.2, 2.0), P(5.5, 0.4)], EYE)
    elif kind == "open":
        if nose and not wide:
            c.stroke([P(0, -2.5), P(0, 0)], EYE)
        c.fill(ellipse(*P(0, 3), 6 if wide else 3.8, 3.4), EYE)
        c.fill(ellipse(*P(0, 4.4), 3.6 if wide else 2.4, 1.6), PINK[1])
    elif kind == "o":
        c.fill(ellipse(*P(0, 2.2), 2.3, 2.6), EYE)
    elif kind == "frown":
        c.stroke([P(-4, 3), P(-2, 1.4), P(0, 1), P(2, 1.4), P(4, 3)], EYE)
    elif kind == "flat":
        c.stroke([P(-2.6, 1.6), P(2.8, 1.6)], EYE)


# ---------------------------------------------------------- Dört ayaklılar


def quad_head(c, s, Hc, tilt, eyes, mouth, ears, blush, look):
    fur = s["fur"]
    hx, hy = Hc
    rx, ry = s["head"]
    P = lambda dx, dy: rot(hx, hy, dx, dy, tilt)
    E = lambda dx, dy, a, b: ellipse(*P(dx, dy), a, b, tilt)

    # Kulaklar (kafanın arkasında)
    if s["ear"] == "antenna":
        for side in (-1, 1):
            base = P(side * 10, -ry + 3)
            tip = P(side * (22 if ears == "down" else 15), -ry - (1 if ears == "down" else 6))
            c.part(capsule([base, tip], 1.7, 1.3), fur, k=1)
            c.part(ellipse(tip[0], tip[1] - 1, 4.6, 4.6), MAGENTA, k=2, hl=1)
    else:
        tx, ty, ox, ix, iy = s["ear"]
        for side in (-1, 1):
            tip = P(side * 34, -8) if ears == "down" else P(side * tx, ty)
            a, b = P(side * ox, -7), P(side * ix, iy)
            c.part(polygon([a, tip, b]), fur, k=2)
            cx_, cy_ = (a[0] + b[0] + tip[0]) / 3, (a[1] + b[1] + tip[1]) / 3 + 1.5
            sh = lambda p, t: (p[0] + (cx_ - p[0]) * t, p[1] + (cy_ - p[1]) * t)
            c.part(polygon([sh(a, 0.4), sh(tip, 0.3), sh(b, 0.4)]), PINK, k=2, outline=False)
            if s.get("ear_tip"):
                c.part(polygon([tip, sh(a, -0.05), sh(b, -0.05)]) & ellipse(tip[0], tip[1], 8.5, 8.5), s["ear_tip"],
                       k=0, outline=False)

    # Kafa
    mask = E(0, 0, rx, ry) | E(0, 3.5, rx + 1, ry - 4.5)
    if s.get("tufts"):
        for side in (-1, 1):
            mask |= polygon([P(side * (rx - 3), 1), P(side * (rx + 5), 9), P(side * (rx - 6), 13)])
    head = c.part(mask, fur, k=4, hl=1, cast=True)
    face = set()
    for (dx, dy, a, b) in s.get("face", []):
        face |= E(dx, dy, a, b)
    if s.get("tufts"):
        for side in (-1, 1):
            face |= polygon([P(side * (rx - 6), 5), P(side * (rx + 5), 9), P(side * (rx - 6), 13)])
    c.part(face, s.get("face_mat", CREAM), k=3, clip=head, outline=False)
    if s.get("stripes"):
        for (x0, y0, x1, y1) in ((-5, -ry, -5, -ry + 6), (0, -ry - 1, 0, -ry + 8), (5, -ry, 5, -ry + 6),
                                 (-rx, -2, -rx + 6, -1), (-rx, 4, -rx + 5, 4), (rx, -4, rx - 5, -3), (rx, 2, rx - 4, 2)):
            c.fill(capsule([P(x0, y0), P(x1, y1)], 1.0) & head, s["stripes"])

    # Yüz (3/4 sağa dönük)
    fd = look * 2.0
    er = s.get("eye_r", (4.2, 4.8))
    el, eR = P(-6.5 + fd, 3), P(15 + fd, 1.2)
    if s.get("brows") and eyes != "sad":
        c.fill(E(-5 + fd, -6.5, 3.2, 2.2), CREAM[1])
        c.fill(E(13 + fd, -7.8, 3.2, 2.2), CREAM[1])
    kind = "open" if eyes == "look" else eyes
    draw_eye(c, kind, el[0], el[1], er[0], er[1], tilt, -1, 1.2 if eyes == "look" else 0)
    draw_eye(c, kind, eR[0], eR[1], er[0], er[1], tilt, 1, 1.2 if eyes == "look" else 0)
    np_ = P(8 + fd, 7.5)
    if s.get("nose") is not None:
        c.fill(ellipse(np_[0], np_[1], 3.1, 2.2, tilt), s["nose"])
        hl_ = P(7 + fd, 6.6)
        c.dot(hl_[0], hl_[1], (150, 120, 140) if s["nose"] == EYE else WHITE)
        draw_mouth(c, mouth, lambda dx, dy: P(8 + fd + dx, 11.5 + dy))
    else:
        draw_mouth(c, mouth, lambda dx, dy: P(6 + fd + dx, 10.5 + dy), nose=False)
    if blush:
        c.fill(E(-14 + fd, 9, 3.6, 1.8), BLUSH)
        c.fill(E(21 + fd, 7.5, 3.0, 1.8) & head, BLUSH)


def quad_tail(c, s, pose, G, wag):
    fur = s["fur"]
    tk = s.get("tail")
    if tk == "curl":
        cx, cy = {"sit": (18, G - 32), "stand": (19, G - 40), "loaf": (14, G - 19), "stretch": (35, G - 9)}[pose]
        cx += wag
        c.part(ellipse(cx, cy, 11, 12.5), CREAM, k=3)
        c.part(ellipse(cx + 2, cy + 2, 6.5, 7.5), fur, k=2, outline=False)
        c.part(ellipse(cx + 3, cy + 3.5, 2.6, 3), CREAM, k=0, outline=False)
    elif tk == "long":
        w = wag * 2
        pts = {
            "sit": [(32, G - 8), (20, G - 9), (11, G - 17), (8, G - 30), (11 + w, G - 42), (18 + w, G - 47)],
            "stand": [(24, G - 26), (15, G - 30), (10, G - 40), (12 + w, G - 50), (19 + w, G - 54)],
            "loaf": [(16, G - 8), (10, G - 5), (16, G - 3), (30, G - 3)],
            "stretch": [(47, G - 12), (45, G - 4), (41, G + 2)],
        }[pose]
        tailm = c.part(capsule(pts, 4.2, 3.4), fur, k=2)
        for i in (2, 3):
            if i < len(pts) - 1:
                c.fill(ellipse(pts[i][0], pts[i][1], 4.6, 1.6) & tailm, s["stripes"])
        c.fill(ellipse(pts[-1][0], pts[-1][1], 4.4, 4.4) & tailm, s["stripes"])
    elif tk == "fluffy":
        cx, cy, ang = {"sit": (17, G - 21, 40), "stand": (14, G - 34, 35), "loaf": (26, G - 7, 0),
                       "stretch": (37, G - 9, 100)}[pose]
        cx += wag
        tailm = c.part(ellipse(cx, cy, 16, 9, ang), fur, k=3)
        tx, ty = rot(cx, cy, -11 if pose != "loaf" else 11, 0, ang)
        c.part(ellipse(tx, ty, 8, 8) & tailm, CREAM, k=2, outline=False)


def ground_paw(c, x, y, m, rx=7.0):
    c.part(ellipse(x, y, rx, 4.2), m, k=1)
    for dx in (-2.2, 2.2):
        c.stroke([(x + dx, y + 1), (x + dx, y + 3.6)], OUTLINE)


def raised_paw(c, x, y, m):
    c.part(ellipse(x, y, 6.8, 6.8), m, k=2, cast=True)
    pad = PAD if m is CREAM else PINK[1]
    c.fill(ellipse(x + 0.3, y + 2.2, 2.7, 2.2), pad)
    for dx, dy in ((-3.3, -1.4), (0.2, -3.4), (3.6, -1.6)):
        c.fill(ellipse(x + dx, y + dy, 1.35, 1.35), pad)


def quad(c, s, G, p):
    """Gövdeyi çizer; (kafa merkezi, kafa eğimi, kafadan sonra çizilecekler) döndürür."""
    fur, legs, paws, bib = s["fur"], s["legs"], s["paws"], s["bib"]
    pose, arms, bob = p["pose"], p["arms"], p["bob"]
    after = []
    tilt = p["tilt"] if p["tilt"] is not None else s["tilt"]
    quad_tail(c, s, pose, G, 0 if p["tail"] == "down" else int(p["tail"]))

    if pose == "sit":
        if arms != "rest":
            ground_paw(c, 69, G - 5, paws, 6.2)                                     # uzak arka pati
        torso = c.part(ellipse(52, G - 24, 16.5, 21.5), fur, k=4)
        c.part(ellipse(57.5, G - 26, 12.5, 19), bib, k=3, clip=torso, outline=False)
        if arms == "rest":
            c.part(capsule([(66, G - 24), (66.5, G - 8)], 4.7), legs, k=2, cast=True)
            ground_paw(c, 67, G - 4.5, paws, 6.4)
        haunch = c.part(ellipse(37, G - 16, 13.5, 13.5), fur, k=4, hl=1, cast=True)
        if s.get("thigh"):
            c.part(ellipse(46, G - 10, 5, 8.5), CREAM, k=2, clip=haunch, outline=False)
        if s.get("stripes"):
            for dy in (-22, -17):
                c.fill(capsule([(27, G + dy), (36, G + dy - 3)], 1.0) & haunch, s["stripes"])
        ground_paw(c, 41, G - 4.5, paws, 8)
        if arms != "up":
            c.part(capsule([(55, G - 24), (54.5, G - 8)], 4.9), legs, k=2, cast=True)
            ground_paw(c, 55, G - 4.5, paws)
        if arms in ("wave1", "wave2", "up"):
            tip = (80, G - 51) if arms != "wave2" else (84.5, G - 44)
            c.part(capsule([(64, G - 33), tip], 5.6, 5.2), legs, k=2)
            after.append(lambda: raised_paw(c, tip[0] + 1.5, tip[1] - 2, paws))
        if arms == "up":
            c.part(capsule([(42, G - 33), (20, G - 47)], 5.6, 5.2), legs, k=2)
            after.append(lambda: raised_paw(c, 18, G - 49, paws))
        if arms == "chin":
            c.part(capsule([(63, G - 28), (67, G - 36)], 5.2), legs, k=2)
            after.append(lambda: raised_paw(c, 67.5, G - 38.5, paws))
        Hc = (49 + p["hdx"], G - 56 + bob + p["hdy"])

    elif pose == "stand":
        cr = p["crouch"]
        sw = [-5, -2, 2, 5, 2, -2][p["step"] % 6]
        a_f, a_r = (sw, -sw) if not p["spread"] else (p["spread"], -p["spread"])   # yakın ön, yakın arka
        b_f, b_r = (-sw, sw) if not p["spread"] else (p["spread"] - 1, -p["spread"] + 1)

        def leg(x, swing, lm, pm):
            foot = G - 4 - (max(0, swing) * 0.5 if not p["spread"] else 0)
            c.part(capsule([(x, G - 19 + cr), (x + swing, foot - 3)], 4.4), lm, k=2)
            c.part(ellipse(x + swing + 1.5, foot, 5.8, 3.6), pm, k=1)

        leg(34, b_r, darker(legs), darker(paws))                                   # uzak bacaklar
        leg(59, b_f, darker(legs), darker(paws))
        by = G - 25 + cr + bob
        body = c.part(ellipse(43, by, 22, 12.5), fur, k=4, hl=1)
        c.part(ellipse(46, by + 7, 17, 6.5), bib, k=2, clip=body, outline=False)
        c.part(ellipse(61, by - 1, 8, 11), bib, k=2, clip=body, outline=False)
        if s.get("stripes"):
            for dx in (28, 35, 42):
                c.fill(capsule([(dx, by - 13), (dx + 2, by - 6)], 1.0) & body, s["stripes"])
        leg(29, a_r, legs, paws)                                                    # yakın bacaklar
        leg(54, a_f, legs, paws)
        Hc = (57 + p["hdx"], G - 52 + cr + bob + p["hdy"])
        if p["tilt"] is None:
            tilt = -7

    elif pose == "loaf":
        c.part(ellipse(26, G - 13, 14, 12.5), fur, k=3)
        body = c.part(ellipse(42, G - 12.5, 27, 12.5), fur, k=4, hl=1)
        if s.get("stripes"):
            for dx in (26, 34, 42):
                c.fill(capsule([(dx, G - 25), (dx + 2, G - 17)], 1.0) & body, s["stripes"])
        ground_paw(c, 60, G - 4, paws, 6.4)
        ground_paw(c, 73, G - 4, paws, 6.4)
        Hc = (62 + p["hdx"], G - 23 + p["hdy"])
        if p["tilt"] is None:
            tilt = 9

    else:  # stretch: ensesinden tutulmuş, sallanıyor
        for x, dx in ((43, -1.5), (56, 1.5)):
            c.part(capsule([(x, G - 14), (x + dx, G - 3)], 4.4), legs, k=2)
            c.part(ellipse(x + dx, G - 1.5, 5, 4), paws, k=1)
        torso = c.part(ellipse(49.5, G - 26, 12.5, 20), fur, k=4)
        c.part(ellipse(51, G - 26, 9, 17), bib, k=3, clip=torso, outline=False)
        for x0, x1 in ((40, 34), (59, 65)):
            c.part(capsule([(x0, G - 35), (x1, G - 24)], 4.6), legs, k=2)
            c.part(ellipse(x1, G - 22, 5, 5), paws, k=1)
        Hc = (49 + p["hdx"], G - 55 + p["hdy"])
        if p["tilt"] is None:
            tilt = 0
    return Hc, tilt, after


# ----------------------------------------------------------------- Penguen


def penguin(c, s, G, p):
    fur = s["fur"]
    pose, arms = p["pose"], p["arms"]
    walking = pose == "stand" and not p["spread"]
    sway = [-2, -1, 0, 2, 1, 0][p["step"] % 6] if walking else 0
    lift_l = 2 if walking and p["step"] % 6 in (0, 1) else 0
    lift_r = 2 if walking and p["step"] % 6 in (3, 4) else 0
    squash = 3 if pose == "loaf" else p["crouch"]
    dangling = pose == "stretch"
    cx = 48 + sway
    for x, lf in ((cx - 9, lift_l), (cx + 9, lift_r)):
        c.part(ellipse(x, G - 2.5 - lf + (1 if dangling else 0), 7, 3.3), BEAK, k=1)
    body = c.part(ellipse(cx, G - 27 + squash, 21, 26 - squash), fur, k=4, hl=1)
    c.part(ellipse(cx + 1.5, G - 24 + squash, 15.5, 21 - squash), CREAM, k=3, clip=body, outline=False)

    up_l = arms == "up" or p["spread"] or dangling
    up_r = arms in ("up", "wave1", "wave2", "chin") or p["spread"] or dangling
    for side, up in ((-1, up_l), (1, up_r)):
        if up:
            ang = -side * (62 if (arms == "wave2" and side == 1) else 48)
            fc = (cx + side * 24, G - 40 + squash + (4 if arms == "wave2" and side == 1 else 0))
        else:
            ang = -side * 10
            fc = (cx + side * 21, G - 27 + squash)
        c.part(ellipse(fc[0], fc[1], 5.2, 13, ang), fur, k=2, cast=True)

    Hc = (cx + p["hdx"], G - 56 + squash * 2 + p["bob"] + p["hdy"])
    tilt = p["tilt"] if p["tilt"] is not None else sway * 2.5
    P = lambda dx, dy: rot(Hc[0], Hc[1], dx, dy, tilt)
    E = lambda dx, dy, a, b: ellipse(*P(dx, dy), a, b, tilt)
    head = c.part(E(0, 0, 21, 18), fur, k=4, hl=1, cast=True)
    c.part(E(-7, 2, 8.5, 10) | E(8, 2, 8.5, 10) | E(0.5, 8, 12, 7.5), CREAM, k=3, clip=head, outline=False)
    fd = p["look"] * 2.0
    kind = "open" if p["eyes"] == "look" else p["eyes"]
    sh = 1.2 if p["eyes"] == "look" else 0
    el, er = P(-7 + fd, 1), P(8 + fd, 1)
    draw_eye(c, kind, el[0], el[1], 3.7, 4.4, tilt, -1, sh)
    draw_eye(c, kind, er[0], er[1], 3.7, 4.4, tilt, 1, sh)
    opened = p["mouth"] in ("open", "o")
    c.part(polygon([P(-5 + fd, 5.5), P(6 + fd, 5.5), P(0.5 + fd, 11.5 if not opened else 9.5)]), BEAK, k=1)
    if opened:
        c.part(polygon([P(-3.5 + fd, 10.5), P(4.5 + fd, 10.5), P(0.5 + fd, 14)]), BEAK, k=1)
    if p["blush"]:
        c.fill(E(-13 + fd, 7, 3.2, 1.8) & head, BLUSH)
        c.fill(E(14 + fd, 7, 3.2, 1.8) & head, BLUSH)
    return Hc, tilt, []


# ----------------------------------------------------------------- Kurbağa


def frog(c, s, G, p):
    fur = s["fur"]
    pose, arms = p["pose"], p["arms"]
    hop = [0, 3, 6, 6, 3, 0][p["step"] % 6] if (pose == "stand" and not p["spread"]) else 0
    air = hop > 0 or p["spread"] or pose == "stretch"
    G = G - hop
    squash = 3 if pose == "loaf" else p["crouch"]
    if air:   # bacaklar uzamış
        for side in (-1, 1):
            c.part(capsule([(48 + side * 14, G - 10), (48 + side * 24, G - 1)], 5.5, 4.2), fur, k=2)
            c.part(ellipse(48 + side * 27, G + 0.5, 6, 3), fur, k=1)
    else:
        for side in (-1, 1):
            c.part(ellipse(48 + side * 22, G - 8, 12, 8.5), fur, k=3)
            c.part(ellipse(48 + side * 28, G - 2.5, 7, 3), fur, k=1)
    body = c.part(ellipse(48, G - 15 + squash, 25, 15 - squash), fur, k=4, hl=1)
    c.part(ellipse(49, G - 11 + squash, 18, 10 - squash * 0.5), GREEN_BELLY, k=3, clip=body, outline=False)
    after = []
    for side in (-1, 1):
        raised = (side == 1 and arms in ("wave1", "wave2", "chin")) or arms == "up" or p["spread"]
        if raised:
            tip = (48 + side * (30 if arms != "wave2" else 34), G - (34 if arms != "wave2" else 27))
            c.part(capsule([(48 + side * 14, G - 16), tip], 4.2, 3.8), fur, k=2)
            after.append(lambda t=tip: c.part(ellipse(t[0], t[1] - 1, 5, 5), fur, k=2))
        else:
            c.part(capsule([(48 + side * 9, G - 11), (48 + side * 10, G - 4)], 3.8), fur, k=1)
            c.part(ellipse(48 + side * 11, G - 2.5, 5.5, 2.8), fur, k=1)

    Hc = (48 + p["hdx"], G - 35 + squash * 2 + p["bob"] + p["hdy"])
    tilt = p["tilt"] if p["tilt"] is not None else 0
    P = lambda dx, dy: rot(Hc[0], Hc[1], dx, dy, tilt)
    E = lambda dx, dy, a, b: ellipse(*P(dx, dy), a, b, tilt)
    bumps = [P(-14, -12), P(14, -12)]
    for b in bumps:
        c.part(ellipse(b[0], b[1], 10, 9.5), fur, k=2)
    head = c.part(E(0, 0, 27, 16), fur, k=4, cast=True)
    for b in bumps:
        c.part(ellipse(b[0], b[1], 10, 9.5), fur, k=0, hl=1)
    c.part(E(0, 10, 21, 6.5), GREEN_BELLY, k=2, clip=head, outline=False)
    kind = "open" if p["eyes"] == "look" else p["eyes"]
    sh = 1.2 if p["eyes"] == "look" else 0
    for i, b in enumerate(bumps):
        draw_eye(c, kind, b[0] + p["look"], b[1] + 0.5, 4.8, 5.2, tilt, -1 if i == 0 else 1, sh)
    draw_mouth(c, p["mouth"], lambda dx, dy: P(dx, 4 + dy), wide=True)
    for dx in (-2, 2):
        c.dot(*P(dx, -2), fur[2])
    if p["blush"]:
        c.fill(E(-19, 5, 3.6, 1.9), BLUSH)
        c.fill(E(19, 5, 3.6, 1.9), BLUSH)
    return Hc, tilt, after


# --------------------------------------------------------------- Karakter

RIGS = {"quad": quad, "penguin": penguin, "frog": frog}


def draw(species, *, pose="sit", lift=0, bob=0, hdx=0, hdy=0, tilt=None, eyes="open", mouth="smile",
         arms="rest", tail=0, ears="up", blush=False, fx=None, fx_frame=0, look=0, step=0, spread=0, crouch=0):
    s = SPECIES[species]
    c = Canvas()
    G = GROUND + lift
    p = dict(pose=pose, bob=bob, hdx=hdx, hdy=hdy, tilt=tilt, eyes=eyes, mouth=mouth, arms=arms, tail=tail,
             ears=ears, blush=blush, look=look, step=step, spread=spread, crouch=crouch)
    if pose != "stretch" and lift > -4:
        c.fill(ellipse(48, GROUND + 1.5, 28 if pose in ("loaf", "stand") else 25, 3.2), SHADOW_RGBA)
    Hc, tilt, after = RIGS[s["rig"]](c, s, G, p)
    if s["rig"] == "quad":
        quad_head(c, s, Hc, tilt, eyes, mouth, ears, blush, look)
    for fn in after:
        fn()

    # Efektler
    top = max(1, int(Hc[1] - 24))
    if fx == "hearts":
        c.stamp(HEART, 78, max(1, top - fx_frame * 2))
        if fx_frame % 2:
            c.stamp(HEART, 3, top + 12 - fx_frame * 2)
    elif fx == "zzz":
        c.stamp(SMALLZ, 76, max(1, top + 6 - fx_frame * 2))
        if fx_frame >= 1:
            c.stamp(ZED, 84, max(1, top - 6 - fx_frame * 2))
    elif fx == "notes":
        c.stamp(NOTE, 82 if fx_frame % 2 == 0 else 2, max(1, top + 2 + (fx_frame % 3) * 3))
    elif fx == "dots":
        for k in range(fx_frame):
            c.stamp(["gg", "gg"], 76 + k * 6, max(1, top + 4 - k * 3), 2)
    elif fx == "tear":
        tx, ty = rot(Hc[0], Hc[1], -9, 9 + fx_frame * 3, tilt)
        if s["rig"] == "frog":
            tx, ty = Hc[0] - 16, Hc[1] - 4 + fx_frame * 3
        c.stamp(["q", "q"], int(tx), int(ty), 2)
    elif fx == "spark":
        c.stamp(SPARK, 4 + fx_frame, top + 30 - fx_frame, 1)
        c.stamp(TINY, 88, top + 4 + fx_frame * 2, 1)
        c.stamp(TINY, 10, top + 2 + fx_frame, 1)
    return c


# -------------------------------------------------------------- Animasyonlar
# (ad, fps, döngü, [kare parametreleri])

ANIMATIONS = [
    ("idle", 4, True, [dict(tail=0), dict(tail=1), dict(bob=1, tail=1), dict(bob=1, tail=0)]),
    ("blink", 12, False, [dict(eyes="half"), dict(eyes="closed"), dict(eyes="half")]),
    ("look", 3, True, [dict(eyes="look", look=1, tilt=-6), dict(eyes="look", look=1, tilt=-6, tail=1)]),
    ("walk", 9, True, [dict(pose="stand", step=i, bob=(1 if i in (1, 4) else 0), tail=(i % 2)) for i in range(6)]),
    ("crouch", 6, True, [dict(pose="stand", crouch=4, eyes="closed", step=2)]),
    ("jump", 10, False, [dict(pose="stand", crouch=4, eyes="closed", step=2),
                         dict(pose="stand", spread=5, lift=-3, eyes="wide", mouth="o"),
                         dict(pose="stand", spread=6, lift=-5, eyes="happy", mouth="open"),
                         dict(pose="stand", spread=4, lift=-2)]),
    ("fall", 8, True, [dict(pose="stand", spread=6, lift=-3, eyes="wide", mouth="o", tail=1),
                       dict(pose="stand", spread=5, lift=-3, eyes="wide", mouth="o", tail=-1, hdy=-1)]),
    ("dragged", 6, True, [dict(pose="stretch", lift=-4, eyes="x", mouth="flat", tail="down"),
                          dict(pose="stretch", lift=-4, eyes="x", mouth="flat", tail="down", tilt=-6, hdx=1)]),
    ("sit", 2, True, [dict(tail=1), dict(eyes="happy", tail=1, blush=True), dict(eyes="happy", tail=0, blush=True)]),
    ("sleep", 2, True, [dict(pose="loaf", eyes="closed", mouth="flat", tail="down", fx="zzz", fx_frame=i, hdy=i % 2)
                        for i in range(4)]),
    ("happy", 8, True, [dict(lift=l, eyes="happy", mouth="open", blush=True, fx="hearts", fx_frame=i, tail=(i % 2) * 2 - 1)
                        for i, l in enumerate((0, -1, -2, -1))]),
    ("sad", 3, True, [dict(eyes="sad", mouth="frown", ears="down", tail="down", hdy=2, tilt=2, fx="tear", fx_frame=i)
                      for i in range(3)]),
    ("talk", 6, True, [dict(mouth="open", tail=1), dict(mouth="smile", tail=0)]),
    ("dance", 8, True, [dict(hdx=d, lift=l, tilt=tl, eyes="happy", mouth="open", blush=True, arms=a, tail=t,
                             fx="notes", fx_frame=i)
                        for i, (d, l, tl, a, t) in enumerate(((-1, 0, -18, "wave1", -1), (-2, -1, -12, "up", -1),
                                                              (-1, 0, -4, "wave2", 0), (1, 0, 4, "wave1", 1),
                                                              (2, -1, -4, "up", 1), (1, 0, -12, "wave2", 0)))]),
    ("think", 3, True, [dict(eyes="up", mouth="flat", arms="chin", tilt=-20, fx="dots", fx_frame=i) for i in (1, 2, 3, 0)]),
    ("wave", 6, True, [dict(arms="wave1", tail=1, fx="spark", fx_frame=0),
                       dict(arms="wave2", mouth="open", tail=0, fx="spark", fx_frame=1),
                       dict(arms="wave1", eyes="happy", tail=1, fx="spark", fx_frame=2),
                       dict(arms="wave2", mouth="open", tail=0, fx="spark", fx_frame=1)]),
]

PACK_IDS = {"shiba": "kuki", "kedi": "kedi", "tilki": "tilki", "penguen": "penguen", "kurbaga": "kurbaga", "uzayli": "uzayli"}

# ------------------------------------------------------------------- Çıktı


def sheet(species):
    cols = max(len(f) for _, _, _, f in ANIMATIONS)
    rows = []
    for _, _, _, frames in ANIMATIONS:
        canvases = [draw(species, **f) for f in frames]
        for y in range(H):
            row = bytearray()
            for i in range(cols):
                row += canvases[i].rgba_row(y) if i < len(canvases) else bytes(4 * W)
            rows.append(bytes(row))
    return cols * W, len(ANIMATIONS) * H, rows


def pet_json(species):
    info = PACK_INFO[species]
    data = {
        "format": 1, "type": "sprite", "id": PACK_IDS[species], "name": info["name"], "species": info["species"],
        "author": "Pati katkıcıları", "license": "CC0-1.0", "sprite_sheet": "sprites.png", "frame_size": [W, H], "anchor": [W // 2, GROUND + 1],
        "walk_speed": info["walk_speed"],
        "animations": {name: {"row": i, "frames": len(frames), "fps": fps, "loop": loop}
                       for i, (name, fps, loop, frames) in enumerate(ANIMATIONS)},
        "personality": info["personality"], "phrases": info["phrases"],
    }
    text = json.dumps(data, ensure_ascii=False, indent="\t")
    text = re.sub(r"\{\s+(\"row\"[^}]*?)\s+\}", lambda m: "{ " + re.sub(r",\s+", ", ", m.group(1)) + " }", text)
    text = re.sub(r"\[\s+((?:-?[\d.]+,\s+)*-?[\d.]+)\s+\]", lambda m: "[" + re.sub(r",\s+", ", ", m.group(1)) + "]", text)
    text = re.sub(r"\[\s+(\"[^\"]*\"(?:,\s+\"[^\"]*\")*)\s+\]",
                  lambda m: "[" + re.sub(r"\",\s+\"", "\", \"", m.group(1)) + "]", text)
    return text + "\n"


def grid(canvases, scale):
    rows = []
    for y in range(H):
        row = b"".join(cv.rgba_row(y, scale) for cv in canvases)
        rows.extend([row] * scale)
    return len(canvases) * W * scale, H * scale, rows


def lineup():
    frames = {name: f for name, _, _, f in ANIMATIONS}
    shots = [("kedi", "idle", 1), ("tilki", "happy", 1), ("penguen", "idle", 0),
             ("kurbaga", "happy", 0), ("uzayli", "idle", 0)]
    return grid([draw(sp, **frames[a][i]) for sp, a, i in shots], 2)


def icon():
    return W, H, [draw("shiba", eyes="happy", blush=True).rgba_row(y) for y in range(H)]


def outputs():
    for sp in SPECIES:
        if sp == "shiba":      # Kuki artık elle çizildi: art/kuki → tools/build_art_packs.py
            continue
        pid = PACK_IDS[sp]
        yield os.path.join("examples", "pixel", pid, "sprites.png"), ("png", *sheet(sp))
        yield os.path.join("examples", "pixel", pid, "pet.json"), ("text", pet_json(sp))
    yield os.path.join("examples", "pixel", "karakterler.png"), ("png", *lineup())


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    args = sys.argv[1:]
    if args and args[0] == "--preview":
        sp = args[1] if len(args) > 1 else "shiba"
        anim = args[2] if len(args) > 2 else "idle"
        idx = int(args[3]) if len(args) > 3 and args[3].isdigit() else -1
        scale = int(args[args.index("--x") + 1]) if "--x" in args else 4
        frames = {n: f for n, _, _, f in ANIMATIONS}[anim]
        picks = frames if idx < 0 else [frames[idx]]
        w, h, rows = grid([draw(sp, **f) for f in picks], scale)
        out = args[args.index("--out") + 1] if "--out" in args else os.path.join(ROOT, "preview.png")
        open(out, "wb").write(png_bytes(w, h, rows)[0])
        print("önizleme:", out)
        return
    check = "--check" in args
    stale = []
    for rel, item in outputs():
        path = os.path.join(ROOT, rel)
        if item[0] == "png":
            _, w, h, rows = item
            png, raw = png_bytes(w, h, rows)
            if check:
                if png_pixels(path) != raw:
                    stale.append(rel)
                continue
            os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
            open(path, "wb").write(png)
        else:
            text = item[1]
            if check:
                old = open(path, encoding="utf-8").read().replace("\r\n", "\n") if os.path.exists(path) else ""
                if old != text:
                    stale.append(rel)
                continue
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8", newline="\n") as f:
                f.write(text)
        print("yazıldı:", rel)
    if check:
        if stale:
            print("Güncel değil (python tools/draw_pixel_pets.py çalıştır):", ", ".join(stale))
            sys.exit(1)
        print("Tüm karakter dosyaları güncel.")


if __name__ == "__main__":
    main()

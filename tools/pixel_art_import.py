#!/usr/bin/env python3
"""Büyütülmüş piksel art görsellerini (ör. 1254x1254, beyaz ya da saydam arka plan) temiz,
gerçek boyutlu piksel art'a çevirir. Dış kütüphane gerekmez.

Adımlar:
  1. Piksel ızgarasını bulur: her "çizim pikseli" kaç gerçek pikselden oluşuyor?
  2. Her hücrenin ortasındaki renkleri alır (kenar bulanıklığını atlar).
  3. Beyaz arka planı, kenarlardan başlayıp kontura kadar doldurarak siler
     (karakterin içindeki beyaz kısımlar kontur sayesinde korunur).
  4. Sıkıştırma kaynaklı renk sapmalarını birleştirir (benzer renkler tek renk olur).
  5. Boşlukları kırpar.

Kullanım:
  python tools/pixel_art_import.py girdi.png cikti.png [--period 14]   (tek görsel)
  python tools/pixel_art_import.py --analyze girdi.png        (yalnızca ızgarayı göster)

Girdi PNG olmalı. WebP/JPG için önce PNG'ye çevir (Godot ya da herhangi bir programla).
"""
from __future__ import annotations

import os
import struct
import sys
import zlib
from collections import Counter, deque

# ----------------------------------------------------------------- PNG okuma


def read_png(path, keep_alpha=False):
    """keep_alpha=False: saydam pikseller beyaz döner (arka plan ayıklama için).
    keep_alpha=True: (r,g,b,a) ya da saydamsa None döner."""
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "PNG değil"
    pos, idat = 8, b""
    width = height = depth = ctype = 0
    while pos < len(data):
        n = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            width, height, depth, ctype = struct.unpack(">IIBB", body[:10])
        elif kind == b"IDAT":
            idat += body
        pos += 12 + n
    assert depth == 8 and ctype in (2, 6), "yalnızca 8 bit RGB/RGBA destekleniyor"
    bpp = 4 if ctype == 6 else 3
    raw = zlib.decompress(idat)
    stride = width * bpp
    out = []
    prev = bytearray(stride)
    i = 0
    for _ in range(height):
        ft = raw[i]
        line = bytearray(raw[i + 1:i + 1 + stride])
        i += 1 + stride
        for x in range(stride):
            a = line[x - bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x - bpp] if x >= bpp else 0
            if ft == 1:
                line[x] = (line[x] + a) & 255
            elif ft == 2:
                line[x] = (line[x] + b) & 255
            elif ft == 3:
                line[x] = (line[x] + ((a + b) >> 1)) & 255
            elif ft == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                line[x] = (line[x] + pr) & 255
        if keep_alpha:
            out.append([(tuple(line[x * 4:x * 4 + 4]) if line[x * 4 + 3] >= 128 else None) if bpp == 4
                        else (*line[x * 3:x * 3 + 3], 255) for x in range(width)])
        elif bpp == 4:   # saydam pikseller arka plan (beyaz) sayılır
            out.append([tuple(line[x * 4:x * 4 + 3]) if line[x * 4 + 3] >= 128 else (255, 255, 255)
                        for x in range(width)])
        else:
            out.append([tuple(line[x * 3:x * 3 + 3]) for x in range(width)])
        prev = line
    return width, height, out


def write_png(path, pixels):
    """pixels: satırlar, her biri (r,g,b,a) ya da None listesi."""
    h, w = len(pixels), len(pixels[0])
    raw = b"".join(b"\x00" + b"".join(bytes(p if p else (0, 0, 0, 0)) for p in row) for row in pixels)

    def chunk(kind, d):
        body = kind + d
        return struct.pack(">I", len(d)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    open(path, "wb").write(png)


# ------------------------------------------------------------------ Izgara


def diff(a, b):
    return abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])


def edge_profile(img, w, h, axis):
    """Her sütun (axis=0) ya da satır (axis=1) için güçlü renk değişimi sayısı."""
    prof = [0] * (w if axis == 0 else h)
    if axis == 0:
        for y in range(0, h, 2):
            row = img[y]
            for x in range(1, w):
                if diff(row[x], row[x - 1]) > 90:
                    prof[x] += 1
    else:
        for y in range(1, h):
            a, b = img[y], img[y - 1]
            for x in range(0, w, 2):
                if diff(a[x], b[x]) > 90:
                    prof[y] += 1
    return prof


def best_period(prof, lo=8, hi=60):
    """Kenar konumlarına en iyi oturan (periyot, kaydırma)."""
    total = sum(prof) or 1
    best = (0.0, lo, 0.0)
    for p10 in range(int(lo * 10), int(hi * 10) + 1, 2):        # 0.2 piksel hassasiyet
        p = p10 / 10
        bins = [0.0] * 40
        for x, v in enumerate(prof):
            if v:
                bins[int((x % p) / p * 40) % 40] += v
        # kenarlar ızgara çizgisinin ±1 pikselinde toplanmalı
        win = max(1, int(round(40 * 1.5 / p)))
        score_b, off_b = 0.0, 0
        for o in range(40):
            sc = sum(bins[(o + k) % 40] for k in range(-win, win + 1))
            if sc > score_b:
                score_b, off_b = sc, o
        score = score_b / total - (2 * win + 1) / 40      # rastgeleye göre kazanç
        if score > best[0] + 0.01:
            best = (score, p, off_b / 40 * p)
    return best[1], best[2], best[0]


# ------------------------------------------------------------------ Dönüşüm


def is_bg(c):
    r, g, b = c
    return min(r, g, b) > 228 and max(r, g, b) - min(r, g, b) < 22


def convert(path, period=None, verbose=True, info=None):
    """period verilirse ızgara adımı sabitlenir, yalnızca kaydırma aranır.
    info (sözlük) verilirse kırpma bilgisi yazılır: crop = (sol, üst) ızgara hücresi, grid = (sütun, satır).
    Animasyon karelerini aynı tuval içindeki yerleriyle hizalamak için kullanılır."""
    w, h, img = read_png(path)
    lo, hi = (period, period) if period else (8, 60)
    px, ox, sx = best_period(edge_profile(img, w, h, 0), lo, hi)
    py, oy, sy = best_period(edge_profile(img, w, h, 1), lo, hi)
    p = (px + py) / 2
    if verbose:
        print(f"  ızgara: x={px:.1f} (kaydırma {ox:.1f}, güven {sx:.2f})  y={py:.1f} (kaydırma {oy:.1f}, güven {sy:.2f})")
    cols = int((w - ox) / p)
    rows = int((h - oy) / p)
    cells = []
    for j in range(rows):
        row = []
        for i in range(cols):
            x0, y0 = ox + i * p, oy + j * p
            votes = Counter()
            for fy in (0.3, 0.45, 0.6, 0.75):
                for fx in (0.3, 0.45, 0.6, 0.75):
                    xx, yy = int(x0 + p * fx), int(y0 + p * fy)
                    if 0 <= xx < w and 0 <= yy < h:
                        c = img[yy][xx]
                        votes[(c[0] // 6 * 6, c[1] // 6 * 6, c[2] // 6 * 6)] += 1
            row.append(votes.most_common(1)[0][0] if votes else (255, 255, 255))
        cells.append(row)

    # Arka planı kenarlardan doldurarak sil
    bg = [[False] * cols for _ in range(rows)]
    q = deque()
    for j in range(rows):
        for i in (0, cols - 1):
            q.append((i, j))
    for i in range(cols):
        for j in (0, rows - 1):
            q.append((i, j))
    while q:
        i, j = q.popleft()
        if not (0 <= i < cols and 0 <= j < rows) or bg[j][i] or not is_bg(cells[j][i]):
            continue
        bg[j][i] = True
        q.extend(((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)))

    # Karakterin içinde kalan kapalı boşluklar (ör. kuyruk ile gövde arası): saf beyaz ve en az
    # 6 hücrelik bölgeler de arka plandır. Göz parıltıları (1-4 hücre) bu yüzden korunur.
    white = (252, 252, 252)
    seen = [[False] * cols for _ in range(rows)]
    for j0 in range(rows):
        for i0 in range(cols):
            if bg[j0][i0] or seen[j0][i0] or cells[j0][i0] != white:
                continue
            comp, q = [], deque([(i0, j0)])
            seen[j0][i0] = True
            while q:
                i, j = q.popleft()
                comp.append((i, j))
                for ni, nj in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
                    if 0 <= ni < cols and 0 <= nj < rows and not seen[nj][ni] and not bg[nj][ni]                             and cells[nj][ni] == white:
                        seen[nj][ni] = True
                        q.append((ni, nj))
            if len(comp) >= 6:
                for i, j in comp:
                    bg[j][i] = True

    # Renkleri birleştir: sık kullanılan renkler palet olur, az kullanılanlar en yakına çekilir
    counts = Counter(cells[j][i] for j in range(rows) for i in range(cols) if not bg[j][i])
    palette = []
    for c, n in counts.most_common():
        if all(diff(c, q_) > 36 for q_ in palette):
            if n >= 3 or not palette:
                palette.append(c)
    def snap(c):
        return min(palette, key=lambda q_: diff(c, q_))

    out = [[None if bg[j][i] else (*snap(cells[j][i]), 255) for i in range(cols)] for j in range(rows)]
    # Kırp
    ys = [j for j in range(rows) if any(out[j])]
    xs = [i for i in range(cols) if any(out[j][i] for j in range(rows))]
    out = [row[min(xs):max(xs) + 1] for row in out[min(ys):max(ys) + 1]]
    if info is not None:
        info["crop"] = (min(xs), min(ys))
        info["grid"] = (cols, rows)
    if verbose:
        print(f"  sonuç: {len(out[0])}x{len(out)} piksel, {len(palette)} renk")
    return out, palette


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    args = sys.argv[1:]
    if args and args[0] == "--analyze":
        w, h, img = read_png(args[1])
        print("x:", best_period(edge_profile(img, w, h, 0)))
        print("y:", best_period(edge_profile(img, w, h, 1)))
        return
    period = float(args[args.index("--period") + 1]) if "--period" in args else None
    src, dst = args[0], args[1]
    print(os.path.basename(src))
    out, _ = convert(src, period)
    write_png(dst, out)


if __name__ == "__main__":
    main()

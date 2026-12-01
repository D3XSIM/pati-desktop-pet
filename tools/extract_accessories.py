#!/usr/bin/env python3
"""Proje sahibinin aksesuarlı çizimlerinden (art/aksesuarlar/*.png) aksesuarları keser.

Her aksesuar, çizimin içindeki bir ya da birkaç "tohum" noktasından başlayıp koyu dış
çizgiye (kontura) kadar genişleyen bir seçimle bulunur (sihirli değnek); sonra çevresindeki
kontur pikselleri de eklenir. Seçim, verilen dikdörtgenin dışına taşamaz.

Aksesuarın başa göre yeri de çizimden ölçülür: aksesuar silinmiş pozda başın tepesi bulunur
(SpritePetView.head_of ile aynı yöntem), aksesuarın alt-ortasının o noktaya göre kayması
assets/accessories/meta.json'a yazılır. Böylece fiyonk ve çiçek kulağın yanında, taç ortada durur.

Kullanım:
    python tools/extract_accessories.py          aksesuarları üret
    python tools/extract_accessories.py --check  CI: dosyalar güncel mi?
"""
from __future__ import annotations

import json
import os
import sys
from collections import deque

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pixel_art_import import convert  # noqa: E402
from generate_ui import decode_pixels, encode_png  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art", "aksesuarlar")
OUT = os.path.join(ROOT, "assets", "accessories")
PERIOD = 10            # çizimler 8'lik ızgarada; 10 ile karakter paketleriyle aynı ölçeğe gelir

# Her aksesuar bir ya da birkaç parçadan oluşur: (renk seçici, dikdörtgen (x0, y0, x1, y1)).
# Dikdörtgen içinde seçiciye uyan pikseller alınır; aradaki kapalı boşluklar (parlamalar, şeritler)
# doldurulur ve çevresine 1 piksellik kontur çekilir (çizimdeki kontur varsa o kullanılır).
def colors(*cs):
    wanted = set(cs)
    return lambda c: tuple(c[:3]) in wanted


def teal(c):
    r, g, b = c[:3]
    return g > 140 and b > 140 and r < 190


def non_outline(c):
    return not is_outline(c)


def fur(c):
    """Kuki'nin kürk ve kulak renkleri (aksesuara dahil edilmez)."""
    r, g, b = c[:3]
    # Açık turuncu kürk (g 140-200) ya da koyu turuncu gölge (g 100-140, mavi düşük);
    # parti şapkasının ponponu gibi kırmızımsı turuncular (mavi daha yüksek) kürk sayılmaz.
    orange = r > 200 and ((140 <= g <= 200 and b < 130) or (100 <= g < 140 and b < 75))
    ear_pink = r > 235 and 140 <= g <= 175 and 150 <= b <= 185
    return orange or ear_pink


def not_fur(c):
    return not is_outline(c) and not fur(c)


def noel_hat(c):
    """Noel şapkası: kırmızı kumaş, beyaz kenar ve ponpon (kürk, kulak içi ve kulak gölgesi hariç)."""
    r, g, b = c[:3]
    ear_shadow = 130 <= r <= 175 and g <= 125 and 50 <= b <= 155 and r - g < 120 and not (r > 160 and g < 30)
    return not_fur(c) and not ear_shadow


def light(c):
    r, g, b = c[:3]
    return r >= 200 and g >= 170 and b >= 150 and not fur(c)


ACCESSORIES = {
    "tac": ("06-tacli-shiba.png", [
        (colors((252, 210, 36), (228, 138, 0), (240, 168, 6), (252, 234, 186), (252, 120, 144)), (20, 0, 43, 15)),
    ]),
    "bere": ("08-kosan-shiba.png", [(not_fur, (35, 0, 61, 25))]),
    "parti": ("05-parti-sapkali-shiba.png", [(not_fur, (17, 0, 34, 20))]),
    "fiyonk": ("04-fiyonklu-shiba.png", [(colors((252, 138, 168), (222, 66, 120), (246, 168, 174)), (3, 9, 25, 34))]),
    # Noel kıyafeti: çizimi olmayan pozlarda (okuma, dans, şaşırma…) yalnızca şapka takılır.
    # Bu çizim 8'lik değil daha iri ızgarada: Kuki'nin pozlarıyla aynı boya gelmesi için adım 10.5.
    "noel": ("12-noel-shiba.png", [(noel_hat, (3, 0, 57, 20)), (light, (15, 20, 28, 27))], 10.5),
    "cicek": ("03-papatyali-shiba.png", [
        (colors((252, 246, 234), (252, 198, 54), (234, 198, 216), (252, 228, 198)), (65, 29, 79, 41)),
    ]),
}
OUTLINE = (54, 6, 42)
# Kaynak pozda baş ortada değilse (koşma, oyun daveti) ölçüm şaşar: bu aksesuarların yeri elle verilir.
# dx: başın ortasına göre yatay kayma (+ sağ), sink: aksesuarın altının baş tepesinden ne kadar aşağıda olduğu.
OVERRIDES = {
    "bere": {"dx": 0.0, "sink": 12},
    "cicek": {"dx": 13.0, "sink": 7},
    # Noel şapkasının sol kenarı başın yanından aşağı iner; ölçüm onu alt kenar sayıyor.
    "noel": {"dx": 0.0, "sink": 15},
}


def is_outline(c) -> bool:
    return c is not None and sum(c[:3]) < 200


def native(name: str, period: float = PERIOD):
    px, _ = convert(os.path.join(SRC, name), period, verbose=False)
    return len(px[0]), len(px), px


def largest_parts(region, min_size=12):
    """Başıboş tek tük pikselleri atar: 8 komşulu küçük parçalar silinir."""
    left = set(region)
    keep = set()
    while left:
        start = left.pop()
        comp = {start}
        q = deque([start])
        while q:
            x, y = q.popleft()
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    n = (x + dx, y + dy)
                    if n in left:
                        left.remove(n)
                        comp.add(n)
                        q.append(n)
        if len(comp) >= min_size:
            keep |= comp
    return keep


def select(px, parts):
    """Parçaların piksellerini seçer, kapalı boşlukları doldurur, kontur halkasını ekler.
    Dönüş: {(x, y): renk}"""
    h, w = len(px), len(px[0])
    region = set()
    for pick, (x0, y0, x1, y1) in parts:
        for y in range(max(0, y0), min(h, y1)):
            for x in range(max(0, x0), min(w, x1)):
                if px[y][x] is not None and pick(px[y][x]):
                    region.add((x, y))
    region = largest_parts(region)
    xs = [x for x, _ in region]
    ys = [y for _, y in region]
    bx0, by0, bx1, by1 = min(xs) - 1, min(ys) - 1, max(xs) + 2, max(ys) + 2
    # Kapalı boşluklar: kutunun kenarından seçim dışı yollarla ulaşılamayan pikseller
    outside = set()
    q = deque((x, y) for x in range(bx0, bx1) for y in (by0, by1 - 1))
    q.extend((x, y) for y in range(by0, by1) for x in (bx0, bx1 - 1))
    while q:
        x, y = q.popleft()
        if (x, y) in outside or (x, y) in region or not (bx0 <= x < bx1 and by0 <= y < by1):
            continue
        outside.add((x, y))
        q.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    for y in range(by0, by1):
        for x in range(bx0, bx1):
            if (x, y) not in outside and 0 <= x < w and 0 <= y < h and px[y][x] is not None:
                region.add((x, y))
    out = {(x, y): tuple(px[y][x][:3]) for x, y in region}
    # Kontur: seçimin dört yanındaki pikseller (çizimde koyuysa o renk, değilse kontur rengi)
    for x, y in list(region):
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if (nx, ny) in out:
                continue
            src = px[ny][nx] if 0 <= nx < w and 0 <= ny < h else None
            out[(nx, ny)] = tuple(src[:3]) if is_outline(src) else OUTLINE
    return out


def head_top(px):
    """SpritePetView.head_of ile aynı: (orta x, tepe y)."""
    h, w = len(px), len(px[0])
    rows = [y for y in range(h) if any(px[y][x] is not None for x in range(w))]
    top, bottom = rows[0], rows[-1]
    pose_h = bottom - top + 1
    best = (-1, -1)
    for y in range(top + int(pose_h * 0.22), top + int(pose_h * 0.5) + 1):
        xs = [x for x in range(w) if px[y][x] is not None]
        if xs and xs[-1] - xs[0] > best[1] - best[0]:
            best = (xs[0], xs[-1])
    cx = (best[0] + best[1]) // 2
    ty = next(y for y in range(top, bottom + 1) if px[y][cx] is not None)
    return cx, ty


def build():
    results = {}
    meta = {}
    for name, spec in ACCESSORIES.items():
        src, parts = spec[0], spec[1]
        w, h, px = native(src, spec[2] if len(spec) > 2 else PERIOD)
        sel = select(px, parts)
        xs = [x for x, _ in sel]
        ys = [y for _, y in sel]
        bx0, by0, bx1, by1 = min(xs), min(ys), max(xs) + 1, max(ys) + 1
        rows = []
        for y in range(by0, by1):
            row = b""
            for x in range(bx0, bx1):
                c = sel.get((x, y))
                row += bytes(c) + b"\xff" if c is not None else b"\x00\x00\x00\x00"
            rows.append(row)
        results[name] = (bx1 - bx0, by1 - by0, rows)
        # Aksesuar silinmiş pozda baş tepesi; aksesuarın alt-ortasının ona göre kayması
        bare = [[None if (x, y) in sel else px[y][x] for x in range(w)] for y in range(h)]
        cx, ty = head_top(bare)
        meta[name] = {"dx": round((bx0 + bx1) / 2.0 - cx, 1), "sink": by1 - ty}
        meta[name].update(OVERRIDES.get(name, {}))
    return results, meta


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    check = "--check" in sys.argv
    results, meta = build()
    stale = []
    for name, (w, h, rows) in results.items():
        path = os.path.join(OUT, name + ".png")
        png, raw = encode_png(w, h, rows)
        if check:
            if decode_pixels(path) != raw:
                stale.append(name)
            continue
        os.makedirs(OUT, exist_ok=True)
        with open(path, "wb") as f:
            f.write(png)
        print(f"yazıldı: assets/accessories/{name}.png ({w}x{h}) kayma={meta[name]}")
    meta_path = os.path.join(OUT, "meta.json")
    text = json.dumps(meta, indent=1, ensure_ascii=False) + "\n"
    if check:
        if not os.path.exists(meta_path) or open(meta_path, encoding="utf-8").read() != text:
            stale.append("meta.json")
        if stale:
            print("Güncel değil (python tools/extract_accessories.py çalıştır):", ", ".join(stale))
            sys.exit(1)
        print("Aksesuarlar güncel.")
        return
    with open(meta_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


if __name__ == "__main__":
    main()

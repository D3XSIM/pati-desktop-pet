#!/usr/bin/env python3
"""Şapkalı çizilmiş pozlardan şapkayı siler ve başın üstünü tamamlar.

Kuki'nin koşma kareleri bereyle çizildi. Koşarken de gardıroptaki aksesuar görünsün diye
bere karelerden silinir; aksesuar Pati içinde başın üstüne ayrıca takılır.

Yöntem (her kare için):
  1. Bere: koyu konturla çevrili, en çok kırmızı içeren renk bölgesi. Ponpon: karenin en
     üstündeki açık renk bölgesi.
  2. Kafanın tepesi alın çizgisinin (berenin alt kenarı) FOREHEAD piksel üstünden geçen,
     kenarlara doğru inen yumuşak bir kubbedir. Altı kürk rengiyle doldurulur, üstüne kontur çekilir.
  3. Berenin alt kenarındaki (alın üstündeki) kontur çizgisi kürke çevrilir; boşta kalan
     kontur parçaları silinir.
  4. Başın tepe noktası (aksesuarın oturacağı yer) yazdırılır: pack.json'da karenin "head"i.

Kullanım:
    python tools/remove_hat.py art/kuki/kosu_1.png art/kuki/kosu_1_sapkasiz.png
"""
from __future__ import annotations

import os
import sys
from collections import deque

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pixel_art_import import read_png, write_png  # noqa: E402

FOREHEAD = 7                  # alın çizgisinden kafa tepesine yükseklik (piksel)
SMOOTH = 3                    # kafa tepesini yumuşatma penceresi (her yana piksel)
DOME = 3                      # kafanın kenarlara doğru inişi (piksel)
CRUMB = 60                    # gövdeden kopuk bu kadardan küçük parçalar silinir
FUR = (252, 162, 84, 255)     # Kuki'nin kürk turuncusu
FUR_SHADE = (234, 114, 66, 255)
OUTLINE = (54, 6, 36, 255)


def is_outline(c) -> bool:
    return c is not None and sum(c[:3]) < 200


def is_red(c) -> bool:
    return c is not None and c[0] >= 160 and c[1] <= 70 and c[2] <= 110


def components(px):
    """Kontur olmayan piksellerin 4 komşulu bölgeleri."""
    h, w = len(px), len(px[0])
    seen = [[False] * w for _ in range(h)]
    comps = []
    for y0 in range(h):
        for x0 in range(w):
            if seen[y0][x0] or px[y0][x0] is None or is_outline(px[y0][x0]):
                continue
            comp, q = [], deque([(x0, y0)])
            seen[y0][x0] = True
            while q:
                x, y = q.popleft()
                comp.append((x, y))
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny][nx] and px[ny][nx] is not None                             and not is_outline(px[ny][nx]):
                        seen[ny][nx] = True
                        q.append((nx, ny))
            comps.append(comp)
    return comps


def is_pink(c) -> bool:
    """Kulak içi pembesi (berenin desenindeki açık pembe bundan daha açıktır)."""
    return c is not None and c[0] >= 240 and 140 <= c[1] <= 185 and c[2] >= 150


def hat_red(c) -> bool:
    return c is not None and (is_red(c) or (c[0] >= 140 and c[1] <= 40 and c[2] <= 80))


def light(c) -> bool:
    return c is not None and c[0] >= 200 and c[1] >= 170 and c[2] >= 150


MIN_PART = 12   # berenin ayrı kırmızı parçası en az bu kadar piksel
GAP = 4    # sütunda iki kırmızı arasındaki desen şeridi en fazla bu kadar kalın


def detect(px):
    """Bereyi ve ponponu bulur. Dönüş: (bere pikselleri, ponpon pikselleri)"""
    h, w = len(px), len(px[0])

    def near_pink(x, y):
        return any(0 <= x + dx < w and 0 <= y + dy < h and is_pink(px[y + dy][x + dx])
                   for dx in (-1, 0, 1) for dy in (-1, 0, 1))

    # Bere: kırmızıların (örgü dokusunun koyu kırmızısı dahil) en büyük 4 komşulu kümesi.
    # Kulak içi pembesine değen kırmızılar kulağın gölgesidir, alınmaz.
    ok = {(x, y) for y in range(h) for x in range(w) if hat_red(px[y][x]) and not near_pink(x, y)}
    seen, reds, comps = set(), set(), []
    for start in sorted(ok, key=lambda p: (p[1], p[0])):
        if start in seen:
            continue
        comp, q = set(), deque([start])
        seen.add(start)
        while q:
            x, y = q.popleft()
            comp.add((x, y))
            for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if n in ok and n not in seen:
                    seen.add(n)
                    q.append(n)
        comps.append(comp)
    # Bere desenli şeritlerle birkaç kırmızı parçaya bölünür: en büyük parça ve ona yakın
    # (en az MIN_PART piksellik) parçaların hepsi beredir.
    comps.sort(key=len, reverse=True)
    if comps:
        reds = set(comps[0])
        for comp in comps[1:]:
            if len(comp) >= MIN_PART:
                reds |= comp
    # Desen şeritleri: aynı sütunda iki kırmızı arasında kalan ince bantlar da beredir
    hat = set(reds)
    by_col = {}
    for x, y in reds:
        by_col.setdefault(x, []).append(y)
    for x, ys in by_col.items():
        ys.sort()
        for a, b in zip(ys, ys[1:]):
            if 1 < b - a <= GAP + 1:
                hat.update((x, y) for y in range(a + 1, b) if px[y][x] is not None)
    # Desenin içinde kalan tek tük pikseller: çevresinin çoğu bere olanlar da beredir
    for _ in range(3):
        add = set()
        for y in range(h):
            for x in range(w):
                if (x, y) in hat or px[y][x] is None:
                    continue
                n = sum(1 for dx in (-1, 0, 1) for dy in (-1, 0, 1) if (x + dx, y + dy) in hat)
                if n >= 5 or (hat_red(px[y][x]) and n >= 3):
                    add.add((x, y))
        hat |= add
    # Ponpon: berenin üstündeki açık renk bölge
    # Ponpon konturla birkaç parçaya bölünmüş olabilir: berenin sütunlarında, berenin üstündeki
    # tüm açık renk pikseller ponpondur (kulaklar turuncu ve pembedir, açık renk değildir).
    hat_top = min(y for _, y in hat)
    hx0 = min(x for x, _ in hat) - 2
    hx1 = max(x for x, _ in hat) + 2
    pompom = {(x, y) for y in range(hat_top) for x in range(max(0, hx0), min(w, hx1 + 1))
              if light(px[y][x]) and (x, y) not in hat}
    # Ponponun alt gölgeleri (pembe, turuncu): ponpona konturla ayrılmadan bitişik olan her renk
    # ponpondur. Kulaklar ponpondan koyu konturla ayrıldığı için bu büyüme kulağa geçmez.
    if pompom:
        low = max(y for _, y in pompom) + 2
        for _ in range(4):
            grow = set()
            for x, y in pompom:
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if not (0 <= nx < w and 0 <= ny <= low) or (nx, ny) in pompom or (nx, ny) in hat:
                        continue
                    c = px[ny][nx]
                    if c is not None and not is_outline(c):
                        grow.add((nx, ny))
            pompom |= grow
    return hat, pompom


def remove_hat(px):
    """Dönüş: (yeni pikseller, (baş_x, baş_y), üstten kırpılan satır)"""
    h, w = len(px), len(px[0])
    px = [list(r) for r in px]
    hat, pompom = detect(px)
    span = {}
    for x, y in hat:
        a, b = span.get(x, (h, -1))
        span[x] = (min(a, y), max(b, y))
    xs = sorted(span)
    # Başın yeni tepesi: alın çizgisinin (berenin alt kenarı) FOREHEAD piksel üstü, yumuşatılmış.
    # Bere kafadan çok daha yüksektir; berenin üstünü izlemek kafayı uzun ve topak yapar.
    raw = {x: span[x][1] - FOREHEAD for x in xs}
    top = {}
    for x in xs:
        win = [raw[k] for k in range(x - SMOOTH, x + SMOOTH + 1) if k in raw]
        top[x] = int(round(sum(win) / len(win)))
    # Kenarlara doğru kubbe: ortadan uzaklaştıkça tepe biraz iner
    mid = (xs[0] + xs[-1]) / 2.0
    half = max(1.0, (xs[-1] - xs[0]) / 2.0)
    for x in xs:
        top[x] += int(round(DOME * ((x - mid) / half) ** 2))
    # Yeni kafa tepesinin üstünde kalan açık renk pikseller de ponponun parçasıdır
    pompom |= {(x, y) for x in xs for y in range(0, top[x]) if light(px[y][x]) and (x, y) not in hat}
    # Berenin alt kenarı (alındaki kontur çizgisi): altında yüz varsa kürke dönecek
    brow = set()
    for x, (a, b) in span.items():
        y = b + 1
        if y + 1 < h and is_outline(px[y][x]) and px[y + 1][x] is not None and not is_outline(px[y + 1][x]):
            brow.add((x, y))
    removed = set(hat) | pompom
    # Silinenin çevresindeki kontur halkası: başka hiçbir şeye değmiyorsa (ponponun ve berenin
    # dış çizgisi) o da silinir
    changed = True
    while changed:
        changed = False
        for y in range(h):
            for x in range(w):
                if (x, y) in removed or (x, y) in brow or not is_outline(px[y][x]):
                    continue
                near_removed = False
                near_body = False
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        nx, ny = x + dx, y + dy
                        if not (0 <= nx < w and 0 <= ny < h) or (dx == 0 and dy == 0):
                            continue
                        if (nx, ny) in removed:
                            near_removed = True
                        elif px[ny][nx] is not None and not is_outline(px[ny][nx]):
                            near_body = True
                if near_removed and not near_body:
                    removed.add((x, y))
                    changed = True
    for x, y in removed:
        px[y][x] = None
    # Kafa: yeni tepenin altı kürk. Üstü yalnızca dışarıya açıksa saydam olur (kulak ile yüz
    # arasında delik kalmasın); dışarıya ulaşamayan boşluklar da kürkle dolar.
    above = {(x, y) for x, y in removed if x not in top or y < top[x]}
    outside = set()
    q = deque((x, y) for y in range(h) for x in range(w) if px[y][x] is None and
              (x in (0, w - 1) or y in (0, h - 1)))
    while q:
        x, y = q.popleft()
        if (x, y) in outside or not (0 <= x < w and 0 <= y < h) or px[y][x] is not None:
            continue
        if (x, y) in removed and (x, y) not in above:
            continue
        outside.add((x, y))
        q.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    for x, y in removed:
        if (x, y) not in outside and (x, y) not in pompom:
            px[y][x] = FUR
    # Ponponun yerinde kalan kontur: hiçbir dolu piksele değmiyorsa silinir.
    # Yalnızca ponponun yakınına bakılır (gözbebeğinin koyu ortası gibi yerler korunur).
    near_pompom = {(x + dx, y + dy) for x, y in pompom for dx in range(-3, 4) for dy in range(-3, 4)}
    changed = True
    while changed:
        changed = False
        for x, y in near_pompom:
            if 0 <= x < w and 0 <= y < h:
                if not is_outline(px[y][x]):
                    continue
                if not any(0 <= x + dx < w and 0 <= y + dy < h and px[y + dy][x + dx] is not None
                           and not is_outline(px[y + dy][x + dx])
                           for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                    px[y][x] = None
                    changed = True
    for x, y in brow:
        px[y][x] = FUR
    # Kürkün içinde kalan kontur kırıntıları (berenin iç çizgileri): iki karşı yanı kürkse kürk olur
    for _ in range(3):
        for y in range(1, h - 1):
            for x in range(1, w - 1):
                if not is_outline(px[y][x]):
                    continue
                if not any((x + dx, y + dy) in removed for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                    continue
                lr = px[y][x - 1] == FUR and px[y][x + 1] == FUR
                ud = px[y - 1][x] == FUR and px[y + 1][x] == FUR
                if lr or ud:
                    px[y][x] = FUR
    # Yeni kafanın tepesinde kalan bere kırıntıları (kırmızı, pembe, açık renk tek tük pikseller):
    # yeni kürke bitişik olanlar kürk olur
    filled = {(x, y) for x, y in removed if px[y][x] == FUR}
    for _ in range(2):
        for x in xs:
            for y in range(max(0, top[x] - 2), min(h, top[x] + 3)):
                c = px[y][x]
                if (x, y) in removed or c is None or is_outline(c):
                    continue
                if not (hat_red(c) or is_pink(c) or light(c)):
                    continue
                if any((x + dx, y + dy) in filled for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    px[y][x] = FUR
                    removed.add((x, y))
                    filled.add((x, y))
    # Yeni kürkün dışa bakan kenarına kontur
    for x, y in removed:
        if px[y][x] != FUR:
            continue
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h and px[ny][nx] is None:
                px[y][x] = OUTLINE
                break
    # Alnın tepesine hafif gölge
    for x, y in removed:
        if px[y][x] == FUR and y > 0 and px[y - 1][x] == OUTLINE and (x + y) % 2 == 0:
            px[y][x] = FUR_SHADE
    # Gövdeye bağlı olmayan küçük parçalar (ponponun eski çizgisinden kalan kırıntılar) silinir
    seen = set()
    for y0 in range(h):
        for x0 in range(w):
            if px[y0][x0] is None or (x0, y0) in seen:
                continue
            comp, q = [], deque([(x0, y0)])
            seen.add((x0, y0))
            while q:
                x, y = q.popleft()
                comp.append((x, y))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and px[ny][nx] is not None:
                            seen.add((nx, ny))
                            q.append((nx, ny))
            if len(comp) < CRUMB:
                for x, y in comp:
                    px[y][x] = None
    # Baş noktası: berenin yatay ortası, o sütundaki yeni tepe (kontur)
    hx = int(round(mid))
    hy = h
    for x in xs:
        if abs(x - hx) <= 2:
            for y in range(h):
                if px[y][x] is not None:
                    hy = min(hy, y)
                    break
    ys = [y for y in range(h) if any(c is not None for c in px[y])]
    cut = ys[0]
    px = px[cut:ys[-1] + 1]
    return px, (hx, hy - cut), cut


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    _, _, raw = read_png(sys.argv[1], keep_alpha=True)
    out, head, cut = remove_hat(raw)
    write_png(sys.argv[2], out)
    print(f"yazıldı: {sys.argv[2]} ({len(out[0])}x{len(out)}), üstten kırpılan {cut}, baş {head}")


if __name__ == "__main__":
    main()

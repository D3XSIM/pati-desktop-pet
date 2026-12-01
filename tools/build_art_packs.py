#!/usr/bin/env python3
"""Elle çizilmiş piksel art pozlarından Pati paketi üretir.

Klasör yapısı:
  art/<id>/pack.json     ad, kişilik, cümleler ve animasyonlar (pozlardan kare listesi)
  art/<id>/<poz>.png     pozlar: saydam arka planlı, gerçek piksel boyutunda
  art/<id>/kaynak/       (isteğe bağlı) orijinal büyük görseller

Büyük bir görseli (ör. 1254x1254) poza çevirmek için:
  python tools/pixel_art_import.py buyuk.png art/<id>/<poz>.png --period 14

Çıktılar:
  packs/<id>/sprites.png + packs/<id>/pet.json
  docs/images/<id>-pozlar.png   (pozların önizlemesi)
  icon.png                      (yalnızca "icon": true olan paket için)

Kullanım:
  python tools/build_art_packs.py           tüm art/* paketlerini üret
  python tools/build_art_packs.py --check   CI: dosyalar güncel mi?
"""
from __future__ import annotations

import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pixel_art_import import read_png  # noqa: E402
from draw_pixel_pets import FX, HEART, NOTE, SMALLZ, SPARK, TINY, ZED, png_bytes, png_pixels  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHADOW = (52, 26, 48, 64)

# Proje sahibinin çizdiği efekt görselleri (art/_fx/): nota.png müzik notası.
FX_DIR = os.path.join(ROOT, "art", "_fx")
_FX_CACHE = {}


def fx_image(name):
    """art/_fx/<name>.png (yoksa None)."""
    if name not in _FX_CACHE:
        path = os.path.join(FX_DIR, name + ".png")
        _FX_CACHE[name] = load_pose(path) if os.path.exists(path) else None
    return _FX_CACHE[name]

# Kulaklık renkleri (notanın paletinden): lacivert kontur, turkuaz, koyu turkuaz, parlak.
HP_OUT = (30, 48, 72, 255)
HP_MAIN = (95, 211, 198, 255)
HP_DARK = (40, 150, 155, 255)
HP_SHINE = (210, 250, 242, 255)

# Duygu efektleri: üzgünken başının üstünde yağmur bulutu, şaşırınca ünlem.
FX.setdefault("C", (184, 191, 216))   # bulut üstü
FX.setdefault("c", (140, 147, 179))   # bulut altı (gölge)
FX.setdefault("d", (90, 168, 255))    # yağmur damlası
CLOUD = [".....CCC.....",
         "...CCCCCCC.CC",
         ".CCCCCCCCCCCC",
         "CCCCCCCCCCCCC",
         ".ccccccccccc."]
DROP = ["d", "d"]
BANG = ["h", "h", "h", ".", "h"]


def load_pose(path):
    w, h, px = read_png(path, keep_alpha=True)
    return px


def outline_color(pose):
    """Pozdaki en koyu renk: efektlerin konturu bununla çizilir."""
    best = None
    for row in pose:
        for c in row:
            if c and (best is None or sum(c[:3]) < sum(best[:3])):
                best = c
    return best[:3] if best else (50, 25, 40)


def breathe(pose):
    """Nefes: alttaki 12 satır (patiler) sabit, üst kısım 1 piksel aşağı çöker."""
    h = len(pose)
    cut = max(1, h - 12)
    out = [list(r) for r in pose]
    for y in range(cut, 0, -1):
        out[y] = list(pose[y - 1])
    out[0] = [None] * len(pose[0])
    return out


class Frame:
    def __init__(self, w, h, outline):
        self.w, self.h = w, h
        self.px = [[None] * w for _ in range(h)]
        self.outline = outline

    def put(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def shadow(self, cx, cy, rx, ry):
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1:
                    self.put(x, y, SHADOW)

    def blit(self, pose, left, top):
        for y, row in enumerate(pose):
            for x, c in enumerate(row):
                if c:
                    self.put(left + x, top + y, c)

    def stamp(self, rows, x0, y0, scale=2):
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
                    self.put(nx, ny, (*self.outline, 255))
        for (x, y), c in mask.items():
            self.put(x, y, (*c, 255))

    def row(self, y):
        return b"".join(bytes(c if c else (0, 0, 0, 0)) if c is None or len(c) == 4 else bytes((*c, 255))
                        for c in self.px[y])


def head_geometry(pose):
    """Önden duran bir pozda başın yanları ve tepesi: (sol_x, sağ_x, kulaklık_y, tepe_y).
    Kulaklıklar başın en geniş olduğu satıra (yanaklar), bant başın tepesine oturur."""
    h = len(pose)
    best = None
    for y in range(int(h * 0.22), int(h * 0.5)):
        xs = [x for x, c in enumerate(pose[y]) if c]
        if xs and (best is None or xs[-1] - xs[0] > best[1] - best[0]):
            best = (xs[0], xs[-1], y)
    left, right, cup_y = best
    cx = (left + right) // 2
    top = next((y for y in range(h) if pose[y][cx]), 0)
    return left, right, cup_y, top


def draw_headphones(f, pose, ox, oy):
    """Poza kulaklık çizer: başın üstünden geçen bant + iki yanda yuvarlak kulaklık."""
    left, right, cup_y, top = head_geometry(pose)
    cx = (left + right) / 2.0
    band_y0 = cup_y - 7
    apex = top - 1
    # Bant: iki uç ve tepe noktasından geçen parabol, 2 piksel kalın, konturlu.
    pts = []
    for x in range(left + 1, right):
        t = (x - cx) / ((right - left) / 2.0)
        pts.append((x, round(apex + (band_y0 - apex) * t * t)))
    for x, y in pts:
        for dy in (-1, 2):
            f.put(ox + x, oy + y + dy, HP_OUT)
    for x, y in pts:
        f.put(ox + x, oy + y, HP_MAIN)
        f.put(ox + x, oy + y + 1, HP_DARK)
    # Bant ile kulaklık arasındaki dikey parça
    for side_x in (left + 1, right - 1):
        for y in range(band_y0, cup_y - 3):
            for dx in (-1, 0, 1):
                f.put(ox + side_x + dx, oy + y, HP_OUT if dx else HP_MAIN)
    # Kulaklıklar: 7x11, köşeleri yuvarlak
    for side_x in (left, right):
        x0, y0 = side_x - 3, cup_y - 5
        for y in range(11):
            for x in range(7):
                corner = (x in (0, 6)) and (y in (0, 10))
                if corner:
                    continue
                edge = x in (0, 6) or y in (0, 10) or ((x in (1, 5)) and (y in (1, 9)) and False)
                if edge:
                    c = HP_OUT
                elif x == 1 or y == 1:
                    c = HP_SHINE if (x == 1 and 2 <= y <= 5) else HP_MAIN
                elif x >= 4 or y >= 8:
                    c = HP_DARK
                else:
                    c = HP_MAIN
                f.put(ox + x0 + x, oy + y0 + y, c)


def build_frame(cfg, poses, spec, outline):
    fw, fh = cfg["frame_size"]
    ax, ay = cfg["anchor"]
    pose = poses[spec["pose"]]
    if spec.get("breath"):
        pose = breathe(pose)
    w, h = len(pose[0]), len(pose)
    f = Frame(fw, fh, outline)
    if cfg.get("shadow", True):
        f.shadow(ax, ay + 1.5, w * 0.42, 2.6)
    left = ax - w // 2 + int(spec.get("dx", 0))
    top = ay + 1 - h + int(spec.get("dy", 0))
    f.blit(pose, left, top)
    if spec.get("headphones"):
        draw_headphones(f, pose, left, top)

    fx, i = spec.get("fx"), int(spec.get("fx_frame", 0))
    right = min(fw - 16, left + w - 4)
    if fx == "hearts":
        f.stamp(HEART, right, max(1, top - 2 - i * 2))
        if i % 2:
            f.stamp(HEART, max(1, left - 10), top + 10 - i * 2)
    elif fx == "zzz":
        f.stamp(SMALLZ, right - 4, max(1, top - 4 - i * 2))
        if i >= 1:
            f.stamp(ZED, min(fw - 10, right + 4), max(1, top - 14 - i * 2))
    elif fx == "notes":
        note = fx_image("nota")
        if note:
            nw = len(note[0])
            x = min(fw - nw, left + w - 8) if i % 2 == 0 else max(0, left - nw + 10)
            f.blit(note, x, max(0, top - 4 - (i % 3) * 3))
        else:
            f.stamp(NOTE, right if i % 2 == 0 else max(1, left - 12), max(1, top + 2 - (i % 3) * 3))
    elif fx == "dots":
        for k in range(i):
            f.stamp(["gg", "gg"], right - 6 + k * 6, max(1, top - k * 3), 2)
    elif fx == "rain":
        cx = max(1, min(fw - 28, ax - 13))
        cy = max(1, top - 18)
        for k, ox in enumerate((4, 12, 20)):
            f.stamp(DROP, cx + ox, cy + 11 + (i * 2 + k * 3) % 7, 2)
        f.stamp(CLOUD, cx, cy, 2)
    elif fx == "bang":
        f.stamp(BANG, right + 2, max(1, top - 4 - (i % 2) * 2), 2)
    elif fx == "spark":
        f.stamp(SPARK, max(1, left - 8 + i), top + 26 - i, 1)
        f.stamp(TINY, min(fw - 4, right + 8), top + 4 + i * 2, 1)
        f.stamp(TINY, max(1, left - 2), top + i, 1)
    return f


def head_points(cfg, poses, anim):
    """Karelerin baş tepesi noktaları (kare koordinatında): aksesuar buraya takılır.
    pack.json'da karenin "head": [x, y] değeri pozun içindeki yerdir; build_frame'deki yerleşimle çevrilir.
    Değeri olmayan kare için null yazılır (oyun başı pozdan kendisi bulur)."""
    ax, ay = cfg["anchor"]
    out = []
    for spec in anim["frames"]:
        if "head" not in spec:
            out.append(None)
            continue
        pose = poses[spec["pose"]]
        w, h = len(pose[0]), len(pose)
        left = ax - w // 2 + int(spec.get("dx", 0))
        top = ay + 1 - h + int(spec.get("dy", 0))
        out.append([left + int(spec["head"][0]), top + int(spec["head"][1])])
    return out


def build(pack_dir):
    cfg = json.load(open(os.path.join(pack_dir, "pack.json"), encoding="utf-8"))
    names = {fr["pose"] for a in cfg["animations"].values() for fr in a["frames"]}
    poses = {n: load_pose(os.path.join(pack_dir, n + ".png")) for n in names}
    outline = min((outline_color(poses[n]) for n in sorted(poses)), key=sum)   # sabit sonuç için sıralı
    fw, fh = cfg["frame_size"]
    anims = list(cfg["animations"].items())
    cols = max(len(a["frames"]) for _, a in anims)
    rows = []
    for _, a in anims:
        frames = [build_frame(cfg, poses, spec, outline) for spec in a["frames"]]
        for y in range(fh):
            rows.append(b"".join(fr.row(y) for fr in frames) + bytes(4 * fw * (cols - len(frames))))
    sheet = (cols * fw, len(anims) * fh, rows)

    pet = {
        "format": 1, "type": "sprite", "id": cfg["id"], "name": cfg["name"], "species": cfg["species"],
        "author": cfg.get("author", ""), "license": cfg.get("license", ""), "sprite_sheet": "sprites.png",
        "frame_size": cfg["frame_size"], "anchor": cfg["anchor"], "walk_speed": cfg.get("walk_speed", 40),
        "animations": {name: {"row": i, "frames": len(a["frames"]), "fps": a["fps"], "loop": a["loop"],
                              **({"heads": head_points(cfg, poses, a)} if any("head" in f for f in a["frames"]) else {})}
                       for i, (name, a) in enumerate(anims)},
        "personality": cfg["personality"], "phrases": cfg["phrases"],
    }
    # İngilizce arayüz için (varsa): species_en, personality_en, phrases_en
    for key in ("species_en", "personality_en", "phrases_en"):
        if key in cfg:
            pet[key] = cfg[key]
    text = json.dumps(pet, ensure_ascii=False, indent="\t")
    text = re.sub(r"\{\s+(\"row\"[^}]*?)\s+\}", lambda m: "{ " + re.sub(r",\s+", ", ", m.group(1)) + " }", text)
    text = re.sub(r"\[\s+((?:-?[\d.]+,\s+)*-?[\d.]+)\s+\]", lambda m: "[" + re.sub(r",\s+", ", ", m.group(1)) + "]", text)
    # Baş noktaları listesi tek satır: "heads": [[59, 28], [60, 32], ...]
    text = re.sub(r"\[\s+((?:\[[^\]]*\]|null)(?:,\s+(?:\[[^\]]*\]|null))*)\s+\]",
                  lambda m: "[" + re.sub(r",\s+", ", ", m.group(1)) + "]", text)
    text = re.sub(r"\[\s+(\"[^\"]*\"(?:,\s+\"[^\"]*\")*)\s+\]",
                  lambda m: "[" + re.sub(r"\",\s+\"", "\", \"", m.group(1)) + "]", text)

    # Pozların önizlemesi (2x, yan yana)
    order = sorted(names)
    S = 2
    ph = max(len(poses[n]) for n in order)
    prow = []
    for y in range(ph):
        line = b""
        for n in order:
            p = poses[n]
            off = ph - len(p)
            for x in range(len(p[0])):
                c = p[y - off][x] if y >= off else None
                line += bytes(c if c else (0, 0, 0, 0)) * S
            line += bytes(4 * 6 * S)
        prow.extend([line] * S)
    preview = (len(prow[0]) // 4, len(prow), prow)

    out = {
        os.path.join("packs", cfg["id"], "sprites.png"): ("png", *sheet),
        os.path.join("packs", cfg["id"], "pet.json"): ("text", text + "\n"),
        os.path.join("docs", "images", cfg["id"] + "-pozlar.png"): ("png", *preview),
    }
    if cfg.get("icon"):
        idle = build_frame(cfg, poses, cfg["animations"]["idle"]["frames"][0], outline)
        out["icon.png"] = ("png", fw, fh, [idle.row(y) for y in range(fh)])
    return out


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    check = "--check" in sys.argv
    art = os.path.join(ROOT, "art")
    stale = []
    for name in sorted(os.listdir(art)):
        d = os.path.join(art, name)
        if not os.path.isfile(os.path.join(d, "pack.json")):
            continue
        for rel, item in build(d).items():
            path = os.path.join(ROOT, rel)
            if item[0] == "png":
                png, raw = png_bytes(item[1], item[2], item[3])
                if check:
                    if png_pixels(path) != raw:
                        stale.append(rel)
                    continue
                os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
                open(path, "wb").write(png)
            else:
                if check:
                    old = open(path, encoding="utf-8").read().replace("\r\n", "\n") if os.path.exists(path) else ""
                    if old != item[1]:
                        stale.append(rel)
                    continue
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w", encoding="utf-8", newline="\n") as f:
                    f.write(item[1])
            print("yazıldı:", rel)
    if check:
        if stale:
            print("Güncel değil (python tools/build_art_packs.py çalıştır):", ", ".join(stale))
            sys.exit(1)
        print("Elle çizilmiş paketler güncel.")


if __name__ == "__main__":
    main()

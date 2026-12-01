#!/usr/bin/env python3
"""README ve sosyal medya için vitrin görselleri üretir (Pillow gerekir).

  docs/images/showcase.gif        Masaüstünde gezen Kuki ve Nane: kar, sohbet, ajan, dans, uyku
  docs/images/social-preview.png  GitHub "Social preview" görseli (1280x640)

Kareler doğrudan paketlerin sprite sayfalarından alınır (packs/*/sprites.png).

Kullanım:  python tools/make_showcase.py
"""
from __future__ import annotations

import json
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "images")
W, H = 800, 360
FPS = 10
SCALE = 2
TASKBAR = 34
GROUND = H - TASKBAR - 4


def font(size, bold=True):
    names = ["segoeuib.ttf", "arialbd.ttf", "DejaVuSans-Bold.ttf"] if bold else ["segoeui.ttf", "arial.ttf", "DejaVuSans.ttf"]
    for n in names:
        for d in ["C:/Windows/Fonts", "/usr/share/fonts/truetype/dejavu", "/Library/Fonts"]:
            p = os.path.join(d, n)
            if os.path.exists(p):
                return ImageFont.truetype(p, size)
    return ImageFont.load_default()


class Pet:
    def __init__(self, pack_id):
        d = os.path.join(ROOT, "packs", pack_id)
        self.info = json.load(open(os.path.join(d, "pet.json"), encoding="utf-8"))
        self.sheet = Image.open(os.path.join(d, "sprites.png")).convert("RGBA")
        self.fw, self.fh = self.info["frame_size"]
        self.ax, self.ay = self.info["anchor"]

    def frame(self, anim, t):
        a = self.info["animations"].get(anim) or self.info["animations"]["idle"]
        n = a["frames"]
        i = int(t * a["fps"])
        i = i % n if a["loop"] else min(i, n - 1)
        im = self.sheet.crop((i * self.fw, a["row"] * self.fh, (i + 1) * self.fw, (a["row"] + 1) * self.fh))
        return im.resize((self.fw * SCALE, self.fh * SCALE), Image.NEAREST)

    def draw(self, canvas, anim, t, x, flip=False, y=GROUND):
        im = self.frame(anim, t)
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        ax = (self.fw - self.ax if flip else self.ax) * SCALE
        canvas.alpha_composite(im, (int(x - ax), int(y - self.ay * SCALE)))
        return (int(x - ax), int(y - self.ay * SCALE))


def wallpaper():
    bg = Image.new("RGBA", (W, H))
    px = bg.load()
    for y in range(H):
        k = y / H
        c = (int(38 + 40 * k), int(52 + 60 * k), int(102 + 50 * k), 255)
        for x in range(W):
            px[x, y] = c
    d = ImageDraw.Draw(bg)
    # uzak tepeler
    for i, (col, base, amp) in enumerate([((70, 96, 150), 250, 30), ((88, 120, 170), 280, 22)]):
        pts = [(0, H)] + [(x, base - amp * math.sin(x / (90 + 40 * i) + i)) for x in range(0, W + 10, 10)] + [(W, H)]
        d.polygon(pts, fill=col + (255,))
    # masaüstü simgeleri
    f = font(11, False)
    for i, name in enumerate(["Documents", "Games", "Notes"]):
        x, y = 22, 18 + i * 74
        d.rounded_rectangle((x + 6, y, x + 46, y + 40), 6, fill=(240, 196, 92, 255) if i != 2 else (230, 236, 246, 255))
        d.text((x + 26, y + 46), name, font=f, fill=(255, 255, 255, 255), anchor="mt")
    # görev çubuğu
    d.rectangle((0, H - TASKBAR, W, H), fill=(28, 32, 46, 240))
    for i in range(5):
        cx = W // 2 - 80 + i * 40
        d.rounded_rectangle((cx - 12, H - TASKBAR + 7, cx + 12, H - 7), 5,
                            fill=[(80, 140, 240), (240, 190, 80), (110, 200, 140), (220, 100, 110), (170, 130, 230)][i] + (255,))
    d.text((W - 16, H - TASKBAR // 2), "21:24", font=font(12, False), fill=(230, 234, 245, 255), anchor="rm")
    return bg


def bubble(canvas, text, cx, bottom):
    d = ImageDraw.Draw(canvas)
    f = font(15)
    w = int(d.textlength(text, font=f)) + 26
    h = 34
    x0 = max(8, min(W - w - 8, cx - w // 2))
    y0 = bottom - h - 10
    d.rounded_rectangle((x0 + 3, y0 + 3, x0 + w + 3, y0 + h + 3), 9, fill=(0, 0, 0, 70))
    d.rounded_rectangle((x0, y0, x0 + w, y0 + h), 9, fill=(255, 252, 244, 255), outline=(60, 44, 52, 255), width=2)
    tx = max(x0 + 14, min(x0 + w - 14, cx))
    d.polygon([(tx - 7, y0 + h - 1), (tx + 7, y0 + h - 1), (tx, y0 + h + 9)], fill=(255, 252, 244, 255))
    d.line([(tx - 7, y0 + h), (tx, y0 + h + 9), (tx + 7, y0 + h)], fill=(60, 44, 52, 255), width=2)
    d.text((x0 + w // 2, y0 + h // 2), text, font=f, fill=(50, 36, 44, 255), anchor="mm")


def chat_box(canvas, text, cx, top, caret):
    d = ImageDraw.Draw(canvas)
    f = font(14, False)
    w = 260
    x0 = max(8, min(W - w - 8, cx - w // 2))
    d.rounded_rectangle((x0, top, x0 + w, top + 30), 8, fill=(255, 255, 255, 245), outline=(120, 130, 170, 255), width=2)
    shown = text + ("|" if caret else "")
    d.text((x0 + 10, top + 15), shown, font=f, fill=(40, 40, 60, 255), anchor="lm")


def caption(canvas, text):
    d = ImageDraw.Draw(canvas)
    f = font(16)
    w = int(d.textlength(text, font=f)) + 24
    d.rounded_rectangle((W - w - 12, 12, W - 12, 42), 15, fill=(20, 22, 36, 190))
    d.text((W - 12 - w // 2, 27), text, font=f, fill=(255, 255, 255, 255), anchor="mm")


class Snow:
    def __init__(self, n=70, seed=7):
        r = random.Random(seed)
        self.flakes = [(r.uniform(0, W), r.uniform(0, H), r.uniform(18, 40), r.choice([2, 2, 3, 4]), r.uniform(0, 6))
                       for _ in range(n)]

    def draw(self, canvas, t):
        d = ImageDraw.Draw(canvas)
        for x, y, v, s, ph in self.flakes:
            yy = (y + v * t) % (H - TASKBAR)
            xx = (x + 8 * math.sin(t * 1.3 + ph)) % W
            d.rectangle((xx, yy, xx + s - 1, yy + s - 1), fill=(255, 255, 255, 230))


def lerp(a, b, k):
    return a + (b - a) * max(0.0, min(1.0, k))


def render():
    kuki, nane = Pet("kuki"), Pet("nane")
    bg = wallpaper()
    snow = Snow()
    frames = []

    # (süre, sahne fonksiyonu)  sahne fonksiyonu: (tuval, yerel t, k 0..1, genel t)
    def s_enter(c, t, k, T):
        x = lerp(-60, 300, k)
        kuki.draw(c, "walk", t, x)
        caption(c, "Pati: your pixel desktop pet")

    def s_wave(c, t, k, T):
        kuki.draw(c, "wave", t, 300)
        bubble(c, "Hi! I'm Kuki. Let's hang out!", 300, GROUND - 170)
        caption(c, "Pati: your pixel desktop pet")

    def s_type(c, t, k, T):
        kuki.draw(c, "think" if k > 0.75 else "idle", t, 300)
        msg = "Kuki, open YouTube"
        chat_box(c, msg[:int(len(msg) * min(1, k / 0.7))], 300, GROUND - 210, int(T * 3) % 2 == 0)
        caption(c, "Talks with your own local LLM")

    def s_agent(c, t, k, T):
        kuki.draw(c, "happy", t, 300)
        bubble(c, "Opening YouTube for you!", 300, GROUND - 170)
        caption(c, "AI agent: apps, sites, files, notes")

    def s_friend(c, t, k, T):
        kuki.draw(c, "idle", t, 300)
        nane.draw(c, "walk", t, lerp(W + 70, 470, k), flip=True)
        caption(c, "Friends visit each other")

    def s_hello(c, t, k, T):
        kuki.draw(c, "happy", t, 300)
        nane.draw(c, "wave", t, 470, flip=True)
        bubble(c, "Nane! You came!", 300, GROUND - 170)
        caption(c, "Friends visit each other")

    def s_dance(c, t, k, T):
        kuki.draw(c, "dance", t, 300)
        nane.draw(c, "dance", t, 470, flip=True)
        caption(c, "Snow, fireworks, dances...")

    def s_sleep(c, t, k, T):
        kuki.draw(c, "sleep", t, 300)
        nane.draw(c, "sleep", t, 470, flip=True)
        caption(c, "Free, open source, runs offline")

    scenes = [(2.4, s_enter), (2.2, s_wave), (2.6, s_type), (2.0, s_agent),
              (2.0, s_friend), (1.6, s_hello), (2.2, s_dance), (2.4, s_sleep)]
    T = 0.0
    for dur, fn in scenes:
        n = int(dur * FPS)
        for i in range(n):
            t = i / FPS
            c = bg.copy()
            snow.draw(c, T)
            fn(c, t, i / max(1, n - 1), T)
            frames.append(c.convert("RGB"))
            T += 1 / FPS
    return frames


def save_gif(frames, path):
    # Tek ortak palet: kareler arası renk titremesi olmasın
    strip = Image.new("RGB", (W, H * 4))
    for i, f in enumerate(frames[:: max(1, len(frames) // 4)][:4]):
        strip.paste(f, (0, i * H))
    pal = strip.quantize(colors=255, method=Image.Quantize.MEDIANCUT)
    q = [f.quantize(palette=pal, dither=Image.Dither.NONE) for f in frames]
    q[0].save(path, save_all=True, append_images=q[1:], duration=int(1000 / FPS), loop=0, optimize=True)
    return os.path.getsize(path)


def social_preview(path):
    w, h = 1280, 640
    kuki, nane = Pet("kuki"), Pet("nane")
    c = Image.new("RGBA", (w, h))
    px = c.load()
    for y in range(h):
        k = y / h
        col = (int(36 + 36 * k), int(48 + 56 * k), int(98 + 48 * k), 255)
        for x in range(w):
            px[x, y] = col
    d = ImageDraw.Draw(c)
    r = random.Random(3)
    for _ in range(120):
        x, y, s = r.uniform(0, w), r.uniform(0, h), r.choice([3, 3, 4, 6])
        d.rectangle((x, y, x + s, y + s), fill=(255, 255, 255, r.randint(120, 230)))
    d.rectangle((0, h - 120, w, h), fill=(30, 34, 50, 255))
    for p, anim, x, flip in [(kuki, "wave", 880, False), (nane, "wave", 1130, True)]:
        im = p.frame(anim, 0.0).resize((p.fw * 4, p.fh * 4), Image.NEAREST)
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        ax = (p.fw - p.ax if flip else p.ax) * 4
        c.alpha_composite(im, (x - ax, h - 120 - p.ay * 4 + 8))
    d.text((80, 150), "Pati", font=font(130), fill=(255, 255, 255, 255))
    d.text((84, 310), "A pixel-art desktop pet", font=font(36), fill=(255, 230, 170, 255))
    d.text((84, 362), "that chats with your own local LLM", font=font(36), fill=(255, 230, 170, 255))
    d.text((84, h - 60), "Godot 4  ·  LM Studio / llama.cpp / API keys  ·  MIT", font=font(28, False),
           fill=(210, 216, 235, 255), anchor="lm")
    c.convert("RGB").save(path, optimize=True)


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    frames = render()
    size = save_gif(frames, os.path.join(OUT, "showcase.gif"))
    print(f"yazıldı: docs/images/showcase.gif ({len(frames)} kare, {size // 1024} KB)")
    social_preview(os.path.join(OUT, "social-preview.png"))
    print("yazıldı: docs/images/social-preview.png")
    if "--still" in sys.argv:
        idx = [10, 35, 65, 85, 110, 160]
        sheet = Image.new("RGB", (W * 2, H * 3))
        for j, i in enumerate(idx):
            sheet.paste(frames[min(i, len(frames) - 1)], ((j % 2) * W, (j // 2) * H))
        sheet.save(sys.argv[sys.argv.index("--still") + 1])


if __name__ == "__main__":
    main()

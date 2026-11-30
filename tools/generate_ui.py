#!/usr/bin/env python3
"""Konuşma balonu görsellerini üretir (dış kütüphane gerekmez).

    python tools/generate_ui.py           assets/ui/*.png dosyalarını yazar
    python tools/generate_ui.py --check   CI: dosyalar piksel piksel güncel mi?

Balon tasarımı proje sahibinin çiziminden alınmıştır (kontur, krem iç, lila gölge, kancalı kuyruk).
"""
from __future__ import annotations

import os
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Renkler ve şekil, kullanıcının çizdiği balon tasarımından alındı.
COLORS = {
    "O": (50, 22, 50, 255),       # kontur
    "c": (255, 245, 224, 255),    # krem iç
    "h": (255, 255, 252, 255),    # üstteki parlak çizgi
    "l": (226, 190, 230, 255),    # alttaki lila gölge
    "p": (255, 150, 178, 255),    # pati imlecinin pembe yastıkları
    "r": (232, 72, 86, 255),      # top: kırmızı
    "d": (168, 40, 62, 255),      # top: koyu kırmızı (gölge)
    "w": (255, 245, 224, 255),    # top: krem bant
    "s": (255, 196, 200, 255),    # top: parlama
    "y": (255, 214, 90, 255),     # aksesuar: sarı
    "g": (240, 180, 40, 255),     # aksesuar: altın
    "G": (190, 128, 30, 255),     # aksesuar: koyu altın
    "b": (96, 168, 240, 255),     # aksesuar: mavi
    ".": (0, 0, 0, 0),
}
SCALE = 2         # karakterlerle aynı piksel boyutu: 1 çizim pikseli = 2 ekran pikseli
MARGIN = 5        # 9-slice kenar payı (çizim pikseli); SpeechBubble ile aynı olmalı

# Balonun sol yarısı; her satır kendi aynasıyla tamamlanır (16x12).
# 5. sütundan sonrası her satırda tekdüze olduğu için ortası sorunsuz esner.
BUBBLE_LEFT = [
    ".....OOO",
    "..OOOhhh",
    "..Ohhccc",
    ".OOccccc",
    ".Ohccccc",
    ".Occcccc",
    ".Occcccc",
    ".Olccccc",
    ".OOllccc",
    "..Olllll",
    "..OOOlll",
    ".....OOO",
]
# Yazı kutusu (kuyruksuz): kullanıcının tasarımından birebir alındı, 1 çizim pikseli = 1 ekran pikseli.
# 9-slice kenar payları: sol/sağ 10, üst 10, alt 12.
INPUT_BOX = [
    "........OOOOOO........",
    "........OOOOOO........",
    "...OOOOOOOhhOOOOOOO...",
    "...OOOOOOhhhhOOOOOO...",
    "...OOhhhhhcchhhhhOO...",
    "...OOhhhhcccchhhhOO...",
    "OOOOOccccccccccccOOOOO",
    "OOOOhcccccccccccchOOOO",
    "OOhhhcccccccccccchhhOO",
    "OOhhcccccccccccccchhOO",
    "OOccccccccccccccccccOO",
    "OOccccccccccccccccccOO",
    "OOllccccccccccccccllOO",
    "OOlllcccccccccccclllOO",
    "OOlllcccccccccccclllOO",
    "OOOOlcccccccccccclOOOO",
    "OOOOOllllccccllllOOOOO",
    "...OOlllllcclllllOO...",
    "...OOllllllllllllOO...",
    "...OOOOOOllllOOOOOO...",
    "...OOOOOOOllOOOOOOO...",
    "........OOOOOO........",
    "........OOOOOO........",
]

# Kuyruk: ilk iki satır balonun lila bandını "açar", üçüncü satır balonun kontur satırına oturur.
TAIL = [
    ".cccccc..",
    "..ccccc..",
    "OllccccO.",
    "OOllcclO.",
    ".OOllllO.",
    "..OOOOlO.",
    ".....OOOO",
    "........O",
]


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


# Karakterin üstüne gelince görünen pati imleci (fareyle sevmek için).
PAW = [
    "....OO..OO....",
    "...OppOOppO...",
    "...OppOOppO...",
    ".OO.OO..OO.OO.",
    "OppO......OppO",
    "OppO.OOOO.OppO",
    ".OO.OppppO.OO.",
    "...OpphhppO...",
    "..OpphhppppO..",
    "..OppppppppO..",
    "..OppppppppO..",
    "...OppOOppO...",
    "....OO..OO....",
]


# Top (karakterle aynı piksel ölçeğinde çizilir: 1 çizim pikseli = 1 doku pikseli).
BALL = [
    "...OOOO...",
    ".OOrssrOO.",
    ".OrrsrrrO.",
    "OrrrrrrrdO",
    "OwwwwwwwwO",
    "OwwwwwwwwO",
    "OrrrrrrrdO",
    ".OrrrrrddO",
    ".OOrrddOO.",
    "...OOOO...",
]


# Gardırop aksesuarları artık proje sahibinin çizimlerinden kesiliyor: tools/extract_accessories.py


def native(art: list[str]) -> tuple[int, int, list[bytes]]:
    rows = [b"".join(bytes(COLORS[ch]) for ch in line) for line in art]
    return len(art[0]), len(art), rows


def scaled(art: list[str]) -> tuple[int, int, list[bytes]]:
    rows = []
    for line in art:
        row = b"".join(bytes(COLORS[ch]) * SCALE for ch in line)
        rows.extend([row] * SCALE)
    return len(art[0]) * SCALE, len(art) * SCALE, rows


def bubble() -> tuple[int, int, list[bytes]]:
    """9-slice balon: sol yarı + aynası."""
    return scaled([left + left[::-1] for left in BUBBLE_LEFT])


def tail() -> tuple[int, int, list[bytes]]:
    return scaled(TAIL)


def input_box() -> tuple[int, int, list[bytes]]:
    rows = [b"".join(bytes(COLORS[ch]) for ch in line) for line in INPUT_BOX]
    return len(INPUT_BOX[0]), len(INPUT_BOX), rows


def paw() -> tuple[int, int, list[bytes]]:
    return scaled(PAW)


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    check = "--check" in sys.argv
    stale = []
    for name, fn in (("bubble.png", bubble), ("bubble_tail.png", tail), ("input.png", input_box), ("cursor_paw.png", paw), ("ball.png", lambda: native(BALL))):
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

#!/usr/bin/env python3
"""Örnek 3D voxel karakterlerini (examples/voxel/*/pet.json) üretir.

Bunlar varsayılan olarak yüklenmez; denemek için klasörü Pati'nin paket klasörüne kopyala.

Karakterler kutulardan oluşur: [x, y, z, genişlik, yükseklik, derinlik, "renk"].
Eksenler: x sağ, y yukarı, z ön (yüz +z yönüne bakar). Ayaklar y = 0'a basar.
Her parça bir "pivot" (dönme noktası) etrafında tanımlıdır; animasyonlar parçaları
bu noktalar etrafında döndürür. Bilinen parça adları: body, head, ear_l, ear_r,
leg_fl, leg_fr, leg_bl, leg_br, tail, wing_l, wing_r.

Kullanım:  python tools/build_packs.py           (tüm paketleri yazar)
           python tools/build_packs.py --check   (CI: dosyalar güncel mi?)
"""
from __future__ import annotations

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def B(x, y, z, w, h, d, c):
    return [x, y, z, w, h, d, c]


def part(parent, pivot, boxes):
    return {"parent": parent, "pivot": pivot, "boxes": boxes}


def four_legs(x, zf, zb, color, paw, w=1.8, h=2.0):
    out = {}
    for name, px, pz in (("leg_fl", -x, zf), ("leg_fr", x, zf), ("leg_bl", -x, zb), ("leg_br", x, zb)):
        boxes = [B(-w / 2, -h, -w / 2, w, h, w, color)]
        if paw:
            boxes.append(B(-w / 2 - 0.05, -h, -w / 2 - 0.05, w + 0.1, 0.7, w + 0.1, paw))
        out[name] = part("body", [px, 0, pz], boxes)
    return out


def mirror_ears(pivot_x, y, z, boxes):
    return {"ear_l": part("head", [-pivot_x, y, z], boxes), "ear_r": part("head", [pivot_x, y, z], boxes)}


# ------------------------------------------------------------------ Karakterler

def kedi():
    parts = {
        "body": part("root", [0, 2, 0], [
            B(-3, 0, -3.5, 6, 4, 7, "f"), B(-2, 0.4, 3.45, 4, 2.6, 0.2, "l"),
            B(-3.05, 1.6, -1.8, 6.1, 2.45, 0.8, "d"), B(-3.05, 1.6, 0.4, 6.1, 2.45, 0.8, "d"),
        ]),
        "head": part("body", [0, 3, 2.5], [
            B(-4, 0, -3, 8, 6.5, 6.5, "f"), B(-1.8, 0.5, 3.45, 3.6, 2.1, 0.45, "l"),
            B(-0.55, 2.15, 3.85, 1.1, 0.6, 0.3, "p"),
            B(-1.5, 4.7, 3.45, 0.55, 1.3, 0.12, "d"), B(-0.28, 4.3, 3.45, 0.55, 1.7, 0.12, "d"),
            B(0.95, 4.7, 3.45, 0.55, 1.3, 0.12, "d"),
            B(-1.8, 6.5, -1, 0.6, 0.2, 3, "d"), B(1.2, 6.5, -1, 0.6, 0.2, 3, "d"),
        ]),
        **mirror_ears(2.5, 6.5, 0.4, [
            B(-1.5, 0, -0.9, 3, 1, 1.8, "f"), B(-1, 1, -0.7, 2, 1, 1.4, "f"), B(-0.5, 2, -0.45, 1, 0.9, 0.9, "d"),
            B(-0.9, 0.25, 0.88, 1.8, 1.3, 0.12, "p"),
        ]),
        **four_legs(1.9, 2.2, -2.2, "f", "l"),
        "tail": part("body", [0, 3, -3.5], [
            B(-0.5, 0, -1.5, 1, 1, 1.5, "f"), B(-0.5, 0.5, -2.5, 1, 2.5, 1, "f"), B(-0.5, 3, -2.5, 1, 1.2, 1, "d"),
        ]),
    }
    return {
        "id": "kedi", "name": "Pati", "species": "kedi", "walk_speed": 40,
        "camera": {"pitch": -30, "yaw_idle": 35, "size": 22, "target_y": 7},
        "palette": {"f": "#f7a24b", "d": "#d9712e", "l": "#fff1de", "p": "#f28ba8", "k": "#1f1726",
                    "w": "#ffffff", "c": "#ff9eb0", "o": "#2b1d2e"},
        "face": {"part": "head", "eye_l": [-1.9, 3.5, 3.5], "eye_r": [1.9, 3.5, 3.5], "eye_size": [1.1, 1.7],
                 "mouth": [0, 1.55, 3.9], "blush_l": [-2.9, 2.1, 3.5], "blush_r": [2.9, 2.1, 3.5]},
        "parts": parts,
        "personality": "Meraklı, şakacı ve biraz uykucu turuncu bir kedisin. Kullanıcının bilgisayar ekranında yaşıyorsun. Kısa, sevimli ve esprili konuşursun; arada 'miyav' dersin. Balığa bayılırsın, salatalıktan korkarsın.",
        "phrases": {
            "greet": ["Miyav! Tekrar hoş geldin!", "Seni özledim!", "Günaydın... ya da iyi akşamlar? Saati hiç bilmem."],
            "hungry": ["Karnım zil çalıyor...", "Biraz balık olsa fena olmazdı.", "Mama saati geçti mi?"],
            "fed": ["Mmm, nefis!", "Teşekkürler, tam istediğim gibi!", "Nom nom nom."],
            "petted": ["Prrr...", "Orası tam doğru yer!", "Mırr mırr."],
            "play": ["Yakala beni!", "Yaşasın oyun!", "Bir tur daha!"],
            "sleepy": ["Gözlerim kapanıyor...", "Biraz kestireceğim.", "Esneme... hıııh."],
            "wake": ["Ne güzel uyudum!", "Uyandım! Ne kaçırdım?", "Rüyamda kocaman bir balık gördüm."],
            "happy": ["Bugün harika bir gün!", "Seninle olmak çok güzel.", "Mutluyum!"],
            "sad": ["Biraz yalnız hissediyorum...", "Benimle oynar mısın?", "Hiç ilgilenmiyorsun..."],
            "bored": ["Sıkıldım...", "Hadi bir şeyler yapalım.", "Ekranının köşesi biraz dar."],
            "poke": ["Hey!", "Gıdıklanıyorum!", "Miyav?"],
            "thrown": ["Uçuyoruuum!", "Yavaş ol!", "Başım döndü..."],
            "no_brain": ["Miyav? (Şu an düşünemiyorum, ayarlardan bir model bağla.)", "Beynime ulaşamadım ama seni yine de seviyorum."],
        },
    }


def tilki():
    parts = {
        "body": part("root", [0, 2, 0], [
            B(-2.8, 0, -3.5, 5.6, 3.8, 7, "f"), B(-2, 0.3, 3.45, 4, 3, 0.2, "l"),
        ]),
        "head": part("body", [0, 2.8, 2.5], [
            B(-3.8, 0, -3, 7.6, 5.5, 6, "f"), B(-1.6, 0.3, 3, 3.2, 2.2, 2, "l"),
            B(-0.5, 1.9, 4.95, 1, 0.6, 0.3, "p"),
            B(-3.85, 0, 0.8, 1.3, 2.4, 2.25, "l"), B(2.55, 0, 0.8, 1.3, 2.4, 2.25, "l"),
        ]),
        **mirror_ears(2.3, 5.5, 0, [
            B(-1.3, 0, -0.6, 2.6, 1.4, 1.2, "f"), B(-0.9, 1.4, -0.5, 1.8, 1.4, 1, "f"), B(-0.5, 2.8, -0.4, 1, 1, 0.8, "d"),
            B(-0.8, 0.3, 0.62, 1.6, 1.8, 0.1, "l"),
        ]),
        **four_legs(1.7, 2.2, -2.2, "d", None, w=1.6),
        "tail": part("body", [0, 2.2, -3.5], [
            B(-1.3, -0.5, -3, 2.6, 2.6, 3, "f"), B(-1.1, -0.3, -4.6, 2.2, 2.2, 1.6, "l"),
        ]),
    }
    return {
        "id": "tilki", "name": "Fındık", "species": "tilki", "walk_speed": 48,
        "camera": {"pitch": -30, "yaw_idle": 35, "size": 22, "target_y": 6.5},
        "palette": {"f": "#f0682a", "d": "#2e1f22", "l": "#fff4e6", "p": "#2e1f22", "k": "#1f1726",
                    "w": "#ffffff", "c": "#ff9eb0", "o": "#2b1d2e"},
        "face": {"part": "head", "eye_l": [-1.7, 3.4, 3.0], "eye_r": [1.7, 3.4, 3.0], "eye_size": [1.0, 1.4],
                 "mouth": [0, 1.0, 5.0], "blush_l": [-2.7, 2.6, 3.0], "blush_r": [2.7, 2.6, 3.0]},
        "parts": parts,
        "personality": "Fındık adında zeki, hınzır ve biraz gösterişçi bir tilkisin. Kabarık kuyruğunla gurur duyarsın. Kısa, esprili ve hafif kurnaz cümlelerle konuşursun.",
        "phrases": {
            "greet": ["Bak sen kim gelmiş!", "Kuyruğumu fırçaladım, seni bekliyordum.", "Selam ortak!"],
            "hungry": ["Bir üzüm salkımı olsa...", "Karnım guruldadı, duydun mu?", "Atıştırmalık var mı?"],
            "fed": ["İşte bu!", "Tam bir ziyafet!", "Nefis, teşekkürler!"],
            "petted": ["Kuyruğuma dikkat!", "Hmm, fena değil.", "Biraz daha..."],
            "play": ["Saklambaç mı?", "Yakalayamazsın!", "Hop hop!"],
            "sleepy": ["Kıvrılıp uyuyacağım...", "Kuyruğum yastık olur.", "Hııı... uykum geldi."],
            "wake": ["Uyandım, plan hazır!", "Ne kaçırdım?", "Günaydın!"],
            "happy": ["Hayat güzel!", "Bugün şanslı günüm.", "Kuyruğum mutluluktan sallanıyor."],
            "sad": ["Kimse benimle oynamıyor...", "Biraz kırgınım.", "Hıh."],
            "bored": ["Burada hiç macera yok.", "Bir şeyler karıştıralım mı?", "Sıkıldım ortak."],
            "poke": ["Hey!", "Dürtme beni!", "Ne var ne var?"],
            "thrown": ["Uçan tilki!", "Yavaaaş!", "Dört ayak üstüne düşerim!"],
            "no_brain": ["Bugün kafam çalışmıyor. (Ayarlardan bir model bağla.)", "Düşüncelerim tatilde ama ben buradayım!"],
        },
    }


def penguen():
    parts = {
        "body": part("root", [0, 0.8, 0], [
            B(-3, 0, -2.6, 6, 6, 5.2, "f"), B(-2.3, 0.4, 2.55, 4.6, 5, 0.2, "l"),
        ]),
        "head": part("body", [0, 6, 0], [
            B(-2.9, 0, -2.5, 5.8, 4, 5, "f"), B(-2.2, 0.3, 2.45, 4.4, 2.8, 0.2, "l"),
            B(-0.8, 0.9, 2.6, 1.6, 0.9, 1.3, "p"),
        ]),
        "wing_l": part("body", [-3, 5.2, 0], [B(-0.6, -4, -1.5, 0.6, 4, 3, "d")]),
        "wing_r": part("body", [3, 5.2, 0], [B(0, -4, -1.5, 0.6, 4, 3, "d")]),
        "leg_fl": part("body", [-1.3, 0, 0.8], [B(-0.8, -0.8, -0.6, 1.6, 0.8, 2.2, "p")]),
        "leg_fr": part("body", [1.3, 0, 0.8], [B(-0.8, -0.8, -0.6, 1.6, 0.8, 2.2, "p")]),
    }
    return {
        "id": "penguen", "name": "Buzlu", "species": "penguen", "walk_speed": 26,
        "camera": {"pitch": -30, "yaw_idle": 30, "size": 18, "target_y": 5.5},
        "palette": {"f": "#3f4aa8", "d": "#2c3478", "l": "#ffffff", "p": "#ffa53a", "k": "#141828",
                    "w": "#ffffff", "c": "#ffb0c8", "o": "#1b1f3a"},
        "face": {"part": "head", "eye_l": [-1.4, 2.6, 2.6], "eye_r": [1.4, 2.6, 2.6], "eye_size": [0.9, 1.3],
                 "blush_l": [-2.0, 1.4, 2.6], "blush_r": [2.0, 1.4, 2.6]},
        "parts": parts,
        "personality": "Buzlu adında, biraz sakar ama çok tatlı küçük bir penguensin. Soğuğu seversin, ekranın ısısından şikâyet edersin. Kibar, neşeli ve kısa konuşursun.",
        "phrases": {
            "greet": ["Merhaba! Buzdan bir selam!", "Geldin! Paytak paytak sevindim.", "Selaam!"],
            "hungry": ["Bir balık rica edebilir miyim?", "Karnım boş, vak... yani, aç!", "Sardalya kokusu mu alıyorum?"],
            "fed": ["Balık! En sevdiğim!", "Teşekkürler!", "Mmm, buz gibi lezzet."],
            "petted": ["Hihi, tüylerim kabardı.", "Ne güzel!", "Bir daha!"],
            "play": ["Kayma yarışı!", "Paytak paytak geliyorum!", "Yaşasın!"],
            "sleepy": ["Buz gibi bir uyku çekeceğim.", "Gözlerim kapanıyor...", "İyi geceler..."],
            "wake": ["Günaydın!", "Rüyamda buzdağı gördüm.", "Uyandım!"],
            "happy": ["Kanatlarım çırpınıyor!", "Çok mutluyum!", "Harika bir gün!"],
            "sad": ["Biraz üşüdüm ve yalnızım...", "Benimle oynar mısın?", "Ihh..."],
            "bored": ["Burası çok sıcak...", "Hiç kar yok mu?", "Sıkıldım."],
            "poke": ["Oy!", "Dengemi kaybedecektim!", "Hı?"],
            "thrown": ["Uçabiliyorum!", "Penguenler uçmaz ama ben uçtum!", "Yardım!"],
            "no_brain": ["Kafam dondu. (Ayarlardan bir model bağla.)", "Düşünemiyorum ama sana sarılabilirim!"],
        },
    }


def kurbaga():
    parts = {
        "body": part("root", [0, 1.2, 0], [
            B(-3.5, 0, -3, 7, 3, 6, "f"), B(-2.6, 0.2, 2.95, 5.2, 1.6, 0.2, "l"),
            B(-2.5, 3, -2, 1.2, 0.15, 1.2, "d"), B(1.2, 3, -1, 1, 0.15, 1, "d"),
        ]),
        "head": part("body", [0, 2.4, 0.6], [
            B(-3.6, 0, -2.4, 7.2, 2.6, 5.2, "f"),
            B(-3.3, 2.6, 0.2, 2.4, 1.8, 2.4, "f"), B(0.9, 2.6, 0.2, 2.4, 1.8, 2.4, "f"),
        ]),
        "leg_fl": part("body", [-2.2, 0, 2], [B(-0.7, -1.2, -0.7, 1.4, 1.2, 1.4, "f")]),
        "leg_fr": part("body", [2.2, 0, 2], [B(-0.7, -1.2, -0.7, 1.4, 1.2, 1.4, "f")]),
        "leg_bl": part("body", [-3.2, 0.4, -1.3], [B(-1, -1.6, -1.8, 2, 2, 3.4, "d")]),
        "leg_br": part("body", [3.2, 0.4, -1.3], [B(-1, -1.6, -1.8, 2, 2, 3.4, "d")]),
    }
    return {
        "id": "kurbaga", "name": "Vırvır", "species": "kurbağa", "walk_speed": 34,
        "camera": {"pitch": -30, "yaw_idle": 30, "size": 17, "target_y": 4},
        "palette": {"f": "#74d68f", "d": "#43a868", "l": "#eaffdc", "p": "#ff8fb1", "k": "#1d2420",
                    "w": "#ffffff", "c": "#ff9eb0", "o": "#1d3326"},
        "face": {"part": "head", "eye_l": [-2.1, 3.5, 2.6], "eye_r": [2.1, 3.5, 2.6], "eye_size": [1.3, 1.3],
                 "mouth": [0, 1.0, 2.85], "blush_l": [-2.7, 1.3, 2.8], "blush_r": [2.7, 1.3, 2.8]},
        "parts": parts,
        "personality": "Vırvır adında neşeli, zıpzıp ve biraz filozof bir kurbağasın. Yağmuru ve sinekleri seversin. Kısa, komik konuşursun ve arada 'vırak' dersin.",
        "phrases": {
            "greet": ["Vırak! Hoş geldin!", "Seni gördüm, zıpladım!", "Merhaba gölet arkadaşım!"],
            "hungry": ["Bir sinek geçse ya...", "Dilim hazır, yemek yok.", "Vırak... açım."],
            "fed": ["Vırak vırak, nefis!", "Teşekkürler!", "Tam kıvamında!"],
            "petted": ["Biraz kaygan olabilirim, hihi.", "Ne hoş!", "Vıraaak."],
            "play": ["Zıplama yarışı!", "Hop hop hop!", "Beni yakala!"],
            "sleepy": ["Nilüfer yaprağımı özledim...", "Biraz şekerleme...", "Hııı."],
            "wake": ["Vırak! Uyandım!", "Ne güzel bir gün!", "Yağmur yağdı mı?"],
            "happy": ["Mutluluktan zıplıyorum!", "Hayat bir gölet!", "Vırak vırak!"],
            "sad": ["Göletim kurudu sanki...", "Biraz yalnızım.", "Vırak... (iç çeker)"],
            "bored": ["Burada hiç sinek yok.", "Sıkıldım, zıplayalım mı?", "Vırak?"],
            "poke": ["Vırak!", "Gıdık!", "Hey!"],
            "thrown": ["Rekor zıplama!", "Vıraaaak!", "Uçan kurbağa!"],
            "no_brain": ["Vırak? (Ayarlardan bir model bağla.)", "Bugün düşünce göletim boş."],
        },
    }


def uzayli():
    parts = {
        "body": part("root", [0, 2, 0], [
            B(-3, 0, -2.5, 6, 4.5, 5, "f"), B(-2, 0.5, 2.4, 4, 2.8, 0.4, "l"), B(-3.1, 1.8, -2.6, 6.2, 0.5, 5.2, "d"),
        ]),
        "head": part("body", [0, 4.5, 0.3], [
            B(-5, 0, -3.5, 10, 6.5, 7, "f"), B(-4, 6.5, -2.5, 8, 1, 5, "f"), B(-2, 0.8, 3.4, 4, 1.6, 0.6, "l"),
            B(-0.5, 2.3, 3.9, 1, 0.4, 0.3, "p"), B(-4.2, 4.8, 3.45, 1, 1, 0.15, "d"), B(3.2, 4.8, 3.45, 1, 1, 0.15, "d"),
        ]),
        **mirror_ears(2.2, 7.5, 0, [B(-0.3, 0, -0.3, 0.6, 2.6, 0.6, "d"), B(-0.9, 2.6, -0.9, 1.8, 1.8, 1.8, "p")]),
        **four_legs(1.8, 1.3, -1.5, "f", "d"),
    }
    return {
        "id": "uzayli", "name": "Zıpzıp", "species": "uzaylı", "walk_speed": 44,
        "camera": {"pitch": -30, "yaw_idle": 30, "size": 23, "target_y": 9},
        "palette": {"f": "#7ed957", "d": "#4ea03c", "l": "#d7fabe", "p": "#ff78c8", "k": "#141828",
                    "w": "#ffffff", "c": "#ffaadc", "o": "#18262c"},
        "face": {"part": "head", "eye_l": [-2.3, 3.3, 3.5], "eye_r": [2.3, 3.3, 3.5], "eye_size": [1.6, 2.2],
                 "mouth": [0, 1.5, 4.0], "blush_l": [-3.8, 1.9, 3.5], "blush_r": [3.8, 1.9, 3.5]},
        "parts": parts,
        "personality": "Zıpzıp adında, uzak bir gezegenden gelmiş meraklı ve neşeli küçük yeşil bir uzaylısın. Dünya'yı ve insanları çok ilginç buluyorsun, her şeyi kendi gezegeninle karşılaştırırsın. Kısa ve eğlenceli konuşursun, arada 'bip bop' dersin.",
        "phrases": {
            "greet": ["Bip bop! Selam Dünyalı!", "Ana gemiye rapor: Dostum geri döndü!", "Tekrar buradasın, harika!"],
            "hungry": ["Yakıt seviyem düşük...", "Dünya yemeklerini merak ediyorum.", "Bir yıldız tozu atıştırmalığı lütfen?"],
            "fed": ["Mmm, gezegenimdekinden bile güzel!", "Yakıt doldu, bip!", "Teşekkürler Dünyalı!"],
            "petted": ["Antenlerim titredi!", "Bip bop, hoşuma gitti.", "Bizim gezegende buna 'zıpzırt' denir."],
            "play": ["Sıfır yerçekimi modu!", "Yaşasın!", "Bir daha, bir daha!"],
            "sleepy": ["Enerji tasarruf moduna geçiyorum...", "Bataryam azaldı.", "Uyku döngüsü başlıyor."],
            "wake": ["Sistemler çevrimiçi!", "Günaydın Dünya!", "Ana gemiden rüya mesajı aldım."],
            "happy": ["Bu gezegen harika!", "Bip bop bip!", "Mutluluk sensörlerim tavan!"],
            "sad": ["Ana gezegenimi özledim...", "Biraz yalnızım.", "Sinyal zayıf..."],
            "bored": ["Burada pek bir şey olmuyor...", "Keşif zamanı mı?", "Bip... bop... sıkıldım."],
            "poke": ["Bip!", "Antenime dokunma!", "Hey!"],
            "thrown": ["Fırlatma başarılı!", "Yörüngeye çıkıyorum!", "Woooo!"],
            "no_brain": ["Bip? (Ana bilgisayar bağlı değil, ayarlardan bir model seç.)", "Sinyal yok ama yine de buradayım!"],
        },
    }


PACKS = [kedi, tilki, penguen, kurbaga, uzayli]


def render(pack: dict) -> str:
    data = {"format": 2, "type": "voxel", "id": pack["id"], "name": pack["name"], "species": pack["species"],
            "author": "Pati katkıcıları", "license": "CC0-1.0", "walk_speed": pack["walk_speed"],
            "render_size": [48, 48], "camera": pack["camera"], "palette": pack["palette"], "face": pack["face"],
            "parts": pack["parts"], "personality": pack["personality"], "phrases": pack["phrases"]}
    text = json.dumps(data, ensure_ascii=False, indent="\t")
    # Sayı ve kısa metin listelerini tek satıra topla (okunaklı olsun).
    text = re.sub(r"\[\s+((?:-?[\d.]+,\s+)*(?:-?[\d.]+)(?:,\s+\"\w\")?)\s+\]",
                  lambda m: "[" + re.sub(r",\s+", ", ", m.group(1)) + "]", text)
    text = re.sub(r"\[\s+(\"[^\"]*\"(?:,\s+\"[^\"]*\")*)\s+\]",
                  lambda m: "[" + re.sub(r"\",\s+\"", "\", \"", m.group(1)) + "]", text)
    return text + "\n"


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    check = "--check" in sys.argv
    stale = []
    for fn in PACKS:
        pack = fn()
        pack["id"] += "-3d"                 # 2D yerleşik karakterlerle çakışmasın
        pack["name"] += " 3D"
        path = os.path.join(ROOT, "examples", "voxel", pack["id"], "pet.json")
        text = render(pack)
        if check:
            old = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
            if old.replace("\r\n", "\n") != text:
                stale.append(os.path.relpath(path, ROOT))
            continue
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("yazıldı:", os.path.relpath(path, ROOT))
    if check:
        if stale:
            print("Güncel değil (python tools/build_packs.py çalıştır):", ", ".join(stale))
            sys.exit(1)
        print("Tüm paketler güncel.")


if __name__ == "__main__":
    main()

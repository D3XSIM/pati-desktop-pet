# Pati Paketi formatı

Bir Pati Paketi, içinde `pet.json` bulunan bir klasördür. İki tür karakter desteklenir:

| Tür | Ne gerekir | Yerleşik örnekler |
|---|---|---|
| **`sprite`** (önerilen) | `sprites.png` + `pet.json` | Kuki ve Nane (`packs/`), 5 örnek (`examples/pixel/`) |
| **`voxel`** | yalnızca `pet.json` (kutu listesi) | `examples/voxel/` |

## Paketi ekleme

1. Klasörü Pati'nin kullanıcı paket klasörüne koy. Bu klasörü açmak için: *Ayarlar → Genel → Paket klasörünü aç*. Windows'ta yolu genellikle şudur:

   ```
   %APPDATA%\Godot\app_userdata\Pati\packs\
   ```

2. Pati'yi yeniden başlat.
3. *Ayarlar → Genel → Karakter* listesinden seç.

---

## 1. Piksel art karakter (`"type": "sprite"`)

```
benim-karakterim/
├─ pet.json
└─ sprites.png
```

### sprites.png

- Her kare aynı boyutta. Yerleşik karakterler **96×96** kullanır.
- **Her animasyon bir satır**, kareler soldan sağa dizilir.
- Arka plan saydam olmalı.
- Karakter **sağa bakacak** şekilde çizilir; sola dönerken otomatik çevrilir.
- Önerilen araçlar: [Aseprite](https://www.aseprite.org), [LibreSprite](https://libresprite.github.io), [Piskel](https://www.piskelapp.com).

### pet.json

```json
{
  "format": 1,
  "type": "sprite",
  "id": "tavsan",
  "name": "Boncuk",
  "species": "tavşan",
  "author": "senin adın",
  "license": "CC0-1.0",
  "sprite_sheet": "sprites.png",
  "frame_size": [96, 96],
  "anchor": [48, 91],
  "walk_speed": 40,
  "animations": {
    "idle": { "row": 0, "frames": 4, "fps": 4, "loop": true },
    "walk": { "row": 1, "frames": 6, "fps": 8, "loop": true },
    "wave": { "row": 2, "frames": 4, "fps": 6, "loop": true }
  },
  "personality": "Utangaç ama meraklı bir tavşansın...",
  "phrases": { "greet": ["Selam!"], "fed": ["Havuç! Teşekkürler!"] }
}
```

`anchor`, karenin içinde ayakların yere bastığı noktadır (piksel).

**İsteğe bağlı `heads`**: Gardıroptaki aksesuar (şapka, taç…) başın tepesine takılır. Baş normalde
karenin piksellerinden otomatik bulunur; baş karenin ortasında değilse (ör. yandan koşu) animasyona her
karenin baş tepesini (kare içinde, piksel) yazabilirsin. `null` olan karede baş yine otomatik bulunur:

```json
"walk": { "row": 1, "frames": 3, "fps": 10, "loop": true, "heads": [[59, 28], [60, 32], null] }
```

### Animasyonlar

**Zorunlu**: `idle`. Eksik animasyonların yerine `idle` oynatılır.

| Ad | Ne zaman |
|---|---|
| `blink` | Boştayken arada (`loop: false`) |
| `look` | Maskot modunda imlece bakarken |
| `walk` | Yürürken |
| `crouch`, `jump`, `fall` | Zıplarken ve düşerken (`jump` için `loop: false`) |
| `dragged` | Fareyle tutulurken |
| `sit`, `sleep` | Otururken ve uyurken |
| `happy`, `sad`, `dance`, `talk`, `think` | Duygular ve yapay zekâ cevapları |
| `wave` | Açılışta el sallarken |

---

## 2. 3D voxel karakter (`"type": "voxel"`)

Resim yerine renkli kutulardan bir 3D model tanımlarsın. Pati onu izometrik açıdan çizer ve animasyonları kendisi üretir. Örnekler `examples/voxel/` klasöründe; denemek için bir klasörü paket klasörüne kopyala.

## Koordinatlar

- **x** sağa, **y** yukarı, **z** öne doğru artar. Karakterin yüzü **+z** yönüne bakar.
- Ayaklar **y = 0** düzlemine basar.
- 1 birim = 1 voxel. Örnek karakterler yaklaşık 8 birim genişliğinde ve 12-15 birim boyundadır.

### pet.json (voxel)

```json
{
  "format": 2,
  "type": "voxel",
  "id": "tavsan",
  "name": "Boncuk",
  "species": "tavşan",
  "author": "senin adın",
  "license": "CC0-1.0",
  "walk_speed": 40,
  "render_size": [48, 48],
  "camera": { "pitch": -30, "yaw_idle": 35, "size": 22, "target_y": 7 },
  "palette": {
    "f": "#ffffff", "d": "#d8d8e8", "l": "#ffe4ec", "p": "#ff8fb1",
    "k": "#1f1726", "w": "#ffffff", "c": "#ff9eb0", "o": "#2b1d2e"
  },
  "face": {
    "part": "head",
    "eye_l": [-1.9, 3.5, 3.5], "eye_r": [1.9, 3.5, 3.5], "eye_size": [1.1, 1.7],
    "mouth": [0, 1.55, 3.9],
    "blush_l": [-2.9, 2.1, 3.5], "blush_r": [2.9, 2.1, 3.5]
  },
  "parts": {
    "body":   { "parent": "root", "pivot": [0, 2, 0],     "boxes": [[-3, 0, -3.5, 6, 4, 7, "f"]] },
    "head":   { "parent": "body", "pivot": [0, 3, 2.5],   "boxes": [[-4, 0, -3, 8, 6.5, 6.5, "f"]] },
    "ear_l":  { "parent": "head", "pivot": [-2, 6.5, 0],  "boxes": [[-0.7, 0, -0.5, 1.4, 4, 1, "f"]] },
    "ear_r":  { "parent": "head", "pivot": [2, 6.5, 0],   "boxes": [[-0.7, 0, -0.5, 1.4, 4, 1, "f"]] },
    "leg_fl": { "parent": "body", "pivot": [-1.9, 0, 2.2], "boxes": [[-0.9, -2, -0.9, 1.8, 2, 1.8, "f"]] },
    "leg_fr": { "parent": "body", "pivot": [1.9, 0, 2.2],  "boxes": [[-0.9, -2, -0.9, 1.8, 2, 1.8, "f"]] },
    "leg_bl": { "parent": "body", "pivot": [-1.9, 0, -2.2], "boxes": [[-0.9, -2, -0.9, 1.8, 2, 1.8, "f"]] },
    "leg_br": { "parent": "body", "pivot": [1.9, 0, -2.2],  "boxes": [[-0.9, -2, -0.9, 1.8, 2, 1.8, "f"]] },
    "tail":   { "parent": "body", "pivot": [0, 2, -3.5],  "boxes": [[-1, 0, -1.5, 2, 2, 1.5, "d"]] }
  },
  "personality": "Utangaç ama meraklı bir tavşansın...",
  "phrases": {
    "greet": ["Selam!"],
    "fed": ["Havuç! Teşekkürler!"]
  }
}
```

### Parçalar (`parts`)

Her parçanın üç alanı var:

- `parent`: Bağlı olduğu parça (`"root"` = karakterin kendisi).
- `pivot`: Ebeveyne göre dönme noktası. Kafa bu noktadan eğilir, bacak bu noktadan sallanır.
- `boxes`: Kutu listesi. Her kutu `[x, y, z, genişlik, yükseklik, derinlik, "renk"]` biçimindedir ve konumu pivot'a göredir.

**Zorunlu parçalar**: `body`, `head`.

**Animasyonun tanıdığı parçalar** (varsa hareket ederler):

| Parça | Hareketi |
|---|---|
| `leg_fl`, `leg_fr`, `leg_bl`, `leg_br` | Yürürken çapraz sallanır, düşerken açılır, uyurken katlanır. İki ayaklılar için yalnızca `leg_fl` ve `leg_fr` yeterli. |
| `ear_l`, `ear_r` | Üzgünken düşer, mutluyken oynar. Anten olarak da kullanılabilir. |
| `tail` | Sallanır. |
| `wing_l`, `wing_r` | Mutluyken, dans ederken ve düşerken çırpılır. |

Başka adlarla da parça ekleyebilirsin (ör. `horn`, `hat`). Bunlar ebeveynleriyle birlikte hareket eder.

### Renkler (`palette`)

Tek harfli anahtarlar kutularda kullanılır. Yüz için şu anahtarlar özel anlam taşır:

| Anahtar | Ne için |
|---|---|
| `k` | Gözler ve ağız |
| `w` | Göz parıltısı |
| `p` | Ağız içi |
| `c` | Yanak allığı |
| `o` | Kontur (ayarlardan açılırsa) |

### Yüz (`face`)

- Gözler, ağız ve allık `part` ile belirtilen parçaya (genelde `head`) eklenir.
- Konumlar o parçaya göredir. `z` değeri kafanın ön yüzü olmalı.
- İfadeler (açık, kapalı, mutlu ^^, şaşkın, X, üzgün) otomatik çizilir.
- `mouth` yazmazsan ağız çizilmez. Örneğin gagalı penguende ağız yoktur.

### Kamera (`camera`)

| Alan | Anlamı |
|---|---|
| `pitch` | Kameranın aşağı bakma açısı (izometrik görünüm için -30) |
| `yaw_idle` | Boştayken karakterin dönük durduğu açı |
| `size` | Görünen alanın birim cinsinden yüksekliği; küçük değer = büyük karakter |
| `target_y` | Kameranın baktığı yükseklik (karakterin ortası) |

## Cümleler (`phrases`) — her iki tür için

| Kategori | Ne zaman söylenir |
|---|---|
| `greet` | Açılışta |
| `hungry`, `sleepy`, `sad`, `happy`, `bored` | Ruh hâline göre arada bir |
| `fed`, `petted`, `play` | Menüden besleyince, sevince, oynayınca |
| `wake` | Uyanınca |
| `poke` | Tıklanınca |
| `thrown` | Fırlatılınca |
| `no_brain` | Yapay zekâ kapalıyken sohbet edilince |

`personality`, yapay zekâya karakterin kim olduğunu anlatır. 2-4 cümle yeterli.

## Kontrol ve önizleme

```bash
godot --path . -- --sheet=onizleme.png --pack=tavsan --scale=2
```

Bu komut tüm animasyonları tek bir görselde gösterir. Pati, hatalı bir paketi yüklemez ve hatayı konsola yazar: eksik parça, palette olmayan renk, parçalar arasında döngü gibi.

## Büyük görsellerden paket üretmek

Elinde büyütülmüş piksel art görseller varsa (ör. 1254×1254, her çizim pikseli 14 gerçek piksel), elle kesmene gerek yok:

```bash
python tools/pixel_art_import.py oturuyor.png art/<id>/oturuyor.png --period 14
python tools/build_art_packs.py
```

Ayrıntılar ve örnek: `art/kuki/pack.json` ve [CONTRIBUTING.md](../CONTRIBUTING.md).

## Paylaşmak

1. Repoyu fork'la.
2. Karakterini `packs/` altına ekle (ya da `tools/draw_pixel_pets.py` içinde kodla çiz).
3. Pull request aç.

Lütfen kendi tasarımını kullan. Var olan oyun, çizgi film ya da marka karakterlerini kopyalama.

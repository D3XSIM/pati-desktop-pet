# Katkı rehberi

Pati'ye katkı yapmak istediğin için teşekkürler! 🐾

## Başlamadan önce

- Büyük bir değişiklik için önce bir **Issue** aç ve fikrini anlat.
- `good first issue` etiketli işler yeni başlayanlar için uygundur.

## Geliştirme ortamı

1. [Godot 4.7+](https://godotengine.org/download) (standart sürüm, .NET değil) kur.
2. Repoyu klonla, Godot'da `project.godot` dosyasını içe aktar.
3. F5 ile çalıştır.

Yapay zekâyı model kurmadan denemek için:

```bash
python tools/mock_llm_server.py
```

Sonra Pati'de *Özel OpenAI uyumlu sunucu* seç → adres `http://127.0.0.1:8765/v1`.

## Çalışma düzeni

1. `main`'den bir branch aç: `feature/kisa-aciklama` ya da `fix/kisa-aciklama`.
2. Küçük, anlamlı commit'ler at. [Conventional Commits](https://www.conventionalcommits.org/tr/) kullan:
   - `feat: maskot modunda imlece bakma`
   - `fix: sürüklerken pencere dışına çıkınca takılma`
   - `docs: model kurulum rehberi`
   - `test: ResponseParser için bozuk JSON testi`
3. Testleri çalıştır:

   ```bash
   godot --headless --path . res://tests/run_tests.tscn
   ```

4. Pull Request aç ve şablonu doldur. CI yeşil olmalı.

## Kod kuralları

- GDScript için [resmi stil rehberi](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html) geçerli. Girinti tab'larla yapılır.
- Türleri yaz: `var hiz := 10.0`, `func f(x: int) -> String`.
- Saf mantığı (hesaplar, kararlar) arayüzden ayır ve test yaz.
- Kullanıcıya görünen metinler Türkçe.
- API anahtarlarını asla log'a, hata mesajına ya da dosyaya düz metin yazma.
- Yeni bir OpenAI uyumlu sağlayıcı eklemek için `scripts/brain/provider_presets.gd` dosyasına bir satır ekle.

## Karakterler

### Kendi çizimini eklemek (önerilen)

Kuki ve Nane bu yolla eklendi: `art/kuki/`, `art/nane/`.

1. Her poz için bir görsel hazırla: oturuyor, uyuyor, koşuyor... Arka plan saydam ya da düz beyaz olsun, karakter sağa baksın.
2. Büyük görseli gerçek piksel boyutuna çevir:

   ```bash
   python tools/pixel_art_import.py buyuk.png art/<id>/<poz>.png --period 14
   ```

   `--period`, bir çizim pikselinin kaç gerçek pikselden oluştuğudur. Bilmiyorsan önce `--analyze` ile bak.
3. `art/<id>/pack.json` dosyasında hangi animasyonun hangi pozlardan oluştuğunu yaz (örnek: `art/kuki/pack.json`).
4. Paketi üret:

   ```bash
   python tools/build_art_packs.py
   ```

### Kodla çizilen örnek karakterler

`examples/pixel/` altındaki örnek karakterler `tools/draw_pixel_pets.py` ile kodla çizilir (parçalar, hilal gölge, kontur). Değiştirdiysen:

```bash
python tools/draw_pixel_pets.py                               # examples/pixel/
python tools/draw_pixel_pets.py --preview shiba wave --x 4    # büyütülmüş önizleme
godot --path . -- --sheet=kontrol.png --pack=kuki --scale=2   # uygulamada tüm animasyonlar
```

3D örnek karakterler `tools/build_packs.py` ile üretilir (`examples/voxel/`).

CI, üretilen dosyaların güncel olduğunu kontrol eder.

## Yeni karakter (Pati Paketi)

[docs/pet-pack-format.md](docs/pet-pack-format.md) dosyasına bak. Yalnızca kendi çizdiğin ya da açık lisanslı görselleri kullan.

<div align="center">

# Pati 🐾

**Ekranında yaşayan, piksel art, yapay zekâlı masaüstü evcil hayvanı.**

Arka planda çalışır (görev çubuğunu kirletmez), ekranın köşesinde yürür, zıplar, uyur, acıkır. İstersen **kendi bilgisayarındaki modelle**
(LM Studio, llama.cpp…) ya da **kendi API anahtarınla** (OpenAI, Claude, Gemini…) seninle sohbet eder.

![Kuki ve Nane masaüstünde](docs/images/showcase.gif)

*A pixel-art desktop pet that lives on your screen, chats with **your own local LLM** (LM Studio, llama.cpp) or API key, and can open apps, sites and files for you. Free, open source, works offline. [English ↓](#english)*

[![İndir / Download](https://img.shields.io/github/v/release/D3XSIM/pati-desktop-pet?label=%C4%B0ndir%20%2F%20Download&style=for-the-badge&color=f0a040)](../../releases/latest)

![Kuki ve Nane](docs/images/demo.png)

| Kuki | Nane |
|:---:|:---:|
| ![Kuki ekranda](docs/images/pati-ekranda.png) | ![Nane ekranda](docs/images/nane-ekranda.png) |

![Kuki'nin pozları](docs/images/kuki-pozlar.png)

![Nane'nin pozları](docs/images/nane-pozlar.png)

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)
![Godot 4](https://img.shields.io/badge/Godot-4.7-478cbf?logo=godotengine&logoColor=white)
![Lisans: MIT](https://img.shields.io/badge/lisans-MIT-green)
![GitHub stars](https://img.shields.io/github/stars/D3XSIM/pati-desktop-pet?style=social)

[Özellikler](#özellikler) · [Kurulum](#kurulum) · [Modelini bağla](#yapay-zekâ-kendi-modelini-bağla) · [Kendi karakterin](#kendi-karakterini-yap) · [Geliştirme](#geliştirme) · [English](#english)

</div>

---

## Özellikler

- **İki elle çizilmiş maskot**:
  - **Kuki**: neşeli bir Shiba köpek.
  - **Nane**: henüz ateş püskürtemeyen, nane yeşili bir bebek ejderha.
- **Tıkla ve konuş**: Karaktere tıkla, başının üstünde bir yazı kutusu açılır. Yaz, Enter'a bas; cevap konuşma balonunda görünür. Esc ile kapanır.
- **Canlı animasyonlar**: El sallama, yürüme (Nane uçarak ilerler), zıplama, uyuma, dans, düşünme, sevinme... Açılışta sana el sallar, maskot modunda imlecine bakar.
- **Arka plan uygulaması**: Görev çubuğunda ve Alt+Tab'da görünmez (Windows). Tepsi ikonundan ya da sağ tıklayarak yönetilir.
- **Örnek karakterler**: `examples/` klasöründe kodla çizilmiş 5 piksel art karakter (kedi, tilki, penguen, kurbağa, uzaylı) ve 5 tane 3D voxel karakter var. Varsayılan olarak yüklenmezler; denemek için klasörü paket klasörüne kopyala.
- **İki mod**:
  - **Maskot modu**: Ekranın köşesinde durur, imlece bakar, göz kırpar.
  - **Gezgin modu**: Ekranda dolaşır, zıplar, oturur.
- **Fizik**: Fareyle tutup fırlat; yerçekimiyle düşer ve seker.
- **Canlı gibi**: Açlık, enerji ve mutluluk zamanla değişir. Sağ tıkla besle, sev, oyna, uyut. Kapalıyken geçen süre de hesaba katılır.
- **Ekranı kilitlemez**: Yalnızca Pati'nin üstü tıklanabilir. Ekranın geri kalanı her zamanki gibi çalışır.
- **Yapay zekâ isteğe bağlı**: Model bağlamazsan Pati hazır cümleleriyle yine konuşur.
- **İstediğin modeli bağla**: LM Studio, llama.cpp (`llama-server` ya da terminal komutu), KoboldCpp, Jan, Ollama, OpenAI, Anthropic Claude, Google Gemini, OpenRouter, Groq, DeepSeek, Mistral.
- **Bilgisayarı yormaz**: Pati model yüklemez, arka planda yapay zekâ çağırmaz. Boştayken CPU kullanımı ~%0,1.
- **Ekranı anlar**: Müzik açınca dans eder, makale okurken ya da kod yazarken gözlük takar, uzaklaşınca uyuyakalır, dönünce sevinir. (Windows; ekran görüntüsü almaz, hiçbir şey kaydetmez.) "Ekranıma bak" dersen görebilen bir modele ekranını gösterir.
- **Fareyle sev**: İmleci karakterin üstüne getir, pati imleci çıkar; sağa-sola sev, kalpler uçuşsun.
- **Duyguları anlar, hatırlar**: Üzücü bir şey anlatınca o da üzülür (başında yağmur bulutu), sevinince sevinir. Eski konuşmaları ve senin anlattıklarını hatırlar.
- **Eski sohbetler**: Tüm sohbetlerin gün gün saklanır; sohbet geçmişi penceresinde açıp arayabilir, aynı konudaki eski sohbetlere bağlantılardan geçebilirsin.
- **E-posta**: "Yeni mailim var mı?" de, okunmamışları söylesin; "Ayşe'ye mail yaz" de, taslağı hazırlasın. Sen "Gönder"e basmadan hiçbir şey gitmez.
- **Bilgisayarda iş yapar (ajan)**: "Spotify'ı aç", "YouTube'da lofi aç", "İndirilenler'deki faturayı bul ve aç", "Masaüstümü düzenle", "Alışveriş listesi diye bir not yaz: süt, ekmek", "Fotosentezi araştır ve nota yaz". Birkaç adımlı istekleri sırayla yapar. Dosya taşımadan önce izin ister, hiçbir şey silmez, program dosyalarını açmaz.
- **Kış ve yılbaşı**: Aralık'ta ekranda kar yağar (sağ tık → Kar yağsın). Yılbaşı gecesi Kuki seninle geri sayar, gece yarısı havai fişek atar.
- **Araçlar**: Saati söyler, hatırlatıcı kurar ("10 dakika sonra su içmeyi hatırlat"), hesap yapar, internette arar (Wikipedia; istersen Brave Search, kendi SearXNG sunucun ya da Claude'un kendi araması).
- **Gizlilik**: Telemetri yok. Sohbet hafızası yalnızca senin bilgisayarında durur. API anahtarları şifreli dosyada saklanır. İnternette arama açıksa seçtiğin arama servisine yalnızca arama sorgusu gider, sohbetin gitmez. Ayarlardan kapatılabilir.
- **Pati Paketleri**: Kendi karakterini ekle: piksel art sprite sayfası + `pet.json` (ya da 3D voxel model).
- **Windows, Linux ve macOS** ([Godot 4](https://godotengine.org) ile).

## Kurulum

**Windows (önerilen):** [Releases](../../releases) sayfasından `Pati-vX.Y.Z-windows-setup.exe` dosyasını indir ve çalıştır. Yönetici izni istemez; Pati Başlat menüsüne eklenir ve yeni sürüm çıkınca kendini günceller (Sağ tık → Güncelle).

**Zip ile (kurulumsuz):**

1. [Releases](../../releases) sayfasından işletim sistemine uygun zip'i indir.
2. Zip'i bir klasöre çıkar.
3. `Pati.exe` dosyasını çalıştır (Linux: `Pati.x86_64`, macOS: `Pati.app`).

Pati ekranın sağ alt köşesinde belirir. Görev çubuğunda görünmez; ona **tepsi ikonundan** (saatin yanı) ulaşırsın.

- **Tıkla**: yazı kutusunu aç, onunla konuş.
- **Sağ tıkla**: menüyü aç.
- **Çift tıkla**: sev.
- **Sürükle**: tutup fırlat.
- **Kapatmak için**: Sağ tık → Çıkış.

> macOS'ta uygulama imzalı olmadığı için ilk açılışta *Sağ tık → Aç* demen gerekebilir.

## Yapay zekâ: kendi modelini bağla

Sağ tık → **Ayarlar…** → **Yapay Zekâ** sekmesi → bir sağlayıcı seç → **Bağlantıyı test et**.

| Yol | Nasıl | PC'yi yorar mı? |
|---|---|---|
| **LM Studio** (önerilen) | LM Studio'da küçük bir model indir (ör. *Qwen2.5 1.5B Instruct*). *Developer* sekmesinden sunucuyu başlat. Pati'de "LM Studio (yerel)" seç. | Model yalnızca LM Studio açıkken bellekte durur. |
| **llama.cpp sunucusu** | Terminalde: `llama-server -m model.gguf --port 8080`. Pati'de "llama.cpp llama-server" seç. | Sunucu açık kaldıkça bellekte durur. |
| **Terminal komutu** | Ayarlara bir komut yaz: `llama-cli -m model.gguf -no-cnv --no-display-prompt -n 120 -p "{prompt}"` | Komut her mesajda çalışıp kapanır, arka planda hiçbir şey kalmaz (ama yavaştır). |
| **API anahtarı** | OpenAI, Claude, Gemini, OpenRouter, Groq, DeepSeek ya da Mistral seç, anahtarını yapıştır. | Hiç yormaz (işlem bulutta yapılır). |

Ayrıntılı rehber: [docs/model-setup.md](docs/model-setup.md)

**Öneri:** 1–3 milyar parametrelik küçük "instruct" modeller yeterli ve hızlı (Qwen2.5 1.5B, Llama 3.2 1B, Gemma 3 1B gibi).

### API anahtarları hakkında dürüst not

- Anahtarlar `secrets.cfg` dosyasında bu bilgisayara özgü bir parolayla **şifreli** tutulur, düz metin olarak okunamaz.
- Ama bu bir parola kasası değildir: bilgisayarına erişimi olan biri anahtarı çözebilir.
- Daha güvenli seçenek: `PATI_API_KEY` ortam değişkenini kullan.
- Bulut sağlayıcı seçtiğinde sohbet mesajların o sağlayıcıya gönderilir ve ücret senin API hesabına yansır.

## Kendi karakterini yap

Bir klasör oluştur, içine `sprites.png` (her animasyon bir satır) ve `pet.json` koy, klasörü Pati'nin paket klasörüne at. İstersen resim yerine 3D voxel model de tanımlayabilirsin. Paket klasörünü açmak için: *Ayarlar → Genel → Paket klasörünü aç*.

Format, animasyon listesi ve örnekler: [docs/pet-pack-format.md](docs/pet-pack-format.md).

Yaptığın karakteri [Pati Paketi önerisi](../../issues/new?template=pet_pack.md) ile paylaşabilirsin.

## Geliştirme

```bash
# 1) Godot 4.7+ kur: https://godotengine.org
# 2) Projeyi aç: Godot → Import → project.godot
# 3) F5 ile çalıştır

# Testler (komut satırından)
python tools/mock_llm_server.py &                      # model kurmadan HTTP testleri için
godot --headless --path . res://tests/run_tests.tscn

# Elle çizilmiş karakterlerden (art/) paket üret
python tools/build_art_packs.py

# Kodla çizilen karakterleri yeniden çiz
python tools/draw_pixel_pets.py
python tools/draw_pixel_pets.py --preview shiba wave --x 4    # büyütülmüş önizleme

# Bir karakterin tüm animasyonlarını uygulamada tek görselde gör
godot --path . -- --sheet=animasyonlar.png --pack=kuki --scale=2
```

- Mimari: [docs/architecture.md](docs/architecture.md)
- Katkı rehberi: [CONTRIBUTING.md](CONTRIBUTING.md)
- Yol haritası: [docs/ROADMAP.md](docs/ROADMAP.md)

```
scripts/
├─ main.gd              şeffaf pencere, tıklama geçirgenliği, menü, olaylar
├─ pet/                 Pet, PetStats, durum makinesi ve durumlar
│  ├─ sprite_pet_view.gd  2D piksel art görüntüleyici
│  └─ voxel/            3D voxel görüntüleyici (isteğe bağlı paketler için)
├─ brain/               yapay zekâ: sağlayıcılar, kişilik, hafıza, anahtar saklama
├─ ui/                  konuşma balonu, sohbet ve ayarlar pencereleri
├─ packs/               Pati Paketi yükleyici
└─ save/                ayarlar, kayıt, otomatik başlatma, görev çubuğundan gizleme
```

## Lisans

Kod [MIT](LICENSE). Yerleşik karakterler (`packs/`) CC0: dilediğin gibi kullan.

---

## English

**Pati** is a pixel-art desktop pet with two hand-drawn mascots, Kuki (a Shiba) and Nane (a baby dragon), that lives in the corner of your screen. It runs in the background: no taskbar button, just a tray icon.

- It walks, jumps, sleeps and gets hungry.
- You can feed, pet and throw it around with your mouse.
- AI chat is **optional**. Connect a local model (LM Studio, llama.cpp server or CLI, KoboldCpp, Jan, Ollama) or bring your own API key (OpenAI, Anthropic Claude, Gemini, OpenRouter, Groq, DeepSeek, Mistral).
- Pati never loads models itself and doesn't call AI in the background (~0.1% CPU when idle).
- Only the pet itself is clickable; the rest of the screen stays usable.
- Add your own characters: a pixel-art sprite sheet + `pet.json`, or a 3D voxel model ([format](docs/pet-pack-format.md)).
- Built with Godot 4 and GDScript. MIT licensed.

If you like Pati, a ⭐ on GitHub helps a lot!

**Install:** on Windows, download `Pati-vX.Y.Z-windows-setup.exe` from [Releases](../../releases) (no admin rights needed; it adds a Start menu shortcut and updates itself via right-click → Update). Zips for Windows, Linux and macOS are there too.

The UI is available in Turkish and English (Settings → General → Language). The pet answers in the language you write to it. More translations are welcome!

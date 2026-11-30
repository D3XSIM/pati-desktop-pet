# Değişiklik günlüğü

Biçim [Keep a Changelog](https://keepachangelog.com/tr-TR/1.1.0/) tabanlıdır ve sürümler [SemVer](https://semver.org/lang/tr/) kullanır.

## [Yayınlanmadı]

### Eklendi

- Gerçek bir yerel modelle (LM Studio + Qwen2.5 1.5B) test edildi. Bulunan sorunlar için:
  - Destekleyen sunucularda cevap JSON şemasına zorlanıyor (structured output); model artık her cevapta bir hareket seçiyor.
  - Emoji, model artıkları ve asistan kalıbı cümleler temizleniyor; anlamsız cevapta karakterin hazır cümlesi kullanılıyor.
  - Kişilik istemi "asistan değilsin" kuralı ve örnek cevapla güçlendirildi.
  - `--ai=<sağlayıcı> --ask="..."` geliştirici seçeneği ile yapay zekâ uçtan uca denenebiliyor.

- Şeffaf, her zaman üstte pencere ve tıklama geçirgenliği (yalnızca Pati tıklanabilir).
- Kodla çizilmiş 96×96 piksel art karakterler (kontur + hilal gölge; oturma, yürüme ve uyuma duruşları): **Kuki** (Shiba), **Pati** (kedi), **Fındık** (tilki), **Buzlu** (penguen), **Vırvır** (kurbağa), **Zıpzıp** (uzaylı).
- 16 animasyon, açılışta el sallama.
- **Kuki** proje sahibinin kendi çizimiyle yenilendi (8 poz).
- Yeni karakter: **Nane**, nane yeşili bebek ejderha (10 poz, proje sahibinin çizimi).
- Uygulamada yalnızca elle çizilmiş maskotlar (Kuki, Nane) var; kodla çizilen 5 karakter `examples/pixel/` klasörüne taşındı. Büyük görselleri temiz piksel art'a çeviren (kapalı arka plan boşluklarını da silen) `tools/pixel_art_import.py` ve pozlardan paket üreten `tools/build_art_packs.py` eklendi.
- 3D voxel paket desteği (izometrik, prosedürel animasyon) ve `examples/voxel/` altında 5 örnek karakter.
- Arka plan uygulaması: Windows'ta görev çubuğunda ve Alt+Tab'da görünmez.
- Maskot modu (köşede durur, imlece bakar) ve gezgin modu.
- Fizik: sürükle, fırlat, düş, sek.
- Açlık / enerji / mutluluk; kapalıyken geçen süre hesaba katılır.
- Sağ tık menüsü, konuşma balonu, tepsi ikonu.
- Ayarlar ve sohbet pencereleri.
- Yapay zekâ sağlayıcıları:
  - Yerel: LM Studio, llama.cpp sunucusu, KoboldCpp, Jan, Ollama.
  - Terminal komutu.
  - Bulut (kendi API anahtarınla): OpenAI, Anthropic Claude, Gemini, OpenRouter, Groq, DeepSeek, Mistral.
- Şifreli API anahtarı saklama ve `PATI_API_KEY` ortam değişkeni desteği.
- Pati Paketleri (kendi karakterini ekleme).
- Bağımlılıksız test çalıştırıcı, sahte LLM sunucusu, CI ve Release iş akışları.

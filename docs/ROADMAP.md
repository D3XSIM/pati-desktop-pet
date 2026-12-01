# Yol haritası

Her madde GitHub'da bir **Issue** olur ve ilgili **Milestone**'a bağlanır.
Her iş kendi branch'inde yapılır (`feature/...`), Pull Request ile birleştirilir.

## v0.1 "Yürüyen Pati"

- [x] Şeffaf, her zaman üstte pencere + tıklama geçirgenliği
- [x] Piksel maskot (idle, blink, walk) + Nearest filtre, tam sayı ölçek
- [x] Maskot modu ve gezgin modu
- [x] Yürüme, sürükleme, fırlatma, düşme
- [x] Tepsi ikonu

## v0.2 "Canlı Pati"

- [x] Durum makinesi (her durum ayrı dosya)
- [x] Açlık / enerji / mutluluk + kapalıyken geçen süre
- [x] Sağ tık menüsü, konuşma balonu, hazır cümleler
- [x] Ayarlar penceresi, otomatik başlatma
- [x] Testler

## v0.3 "Düşünen Pati"

- [x] Sağlayıcılar: OpenAI uyumlu, Anthropic, terminal komutu
- [x] API anahtarı (şifreli saklama, ortam değişkeni, maskeleme)
- [x] Kişilik prompt'u, kısa hafıza, sohbet penceresi
- [x] Sahte LLM sunucusu ve HTTP testleri

## v1.0.0 "Yayın"

- [x] Pati Paketleri (2D sprite ve 3D voxel)
- [x] Elle çizilmiş maskotlar: **Kuki** (Shiba) ve **Nane** (bebek ejderha)
- [x] Büyük görselleri temiz piksel art'a çeviren araç (`tools/pixel_art_import.py`)
- [x] Arka plan uygulaması (Windows'ta görev çubuğunda görünmez)
- [x] CI (testler) + Release (Windows / Linux / macOS) iş akışları
- [x] README için animasyonlu demo (`tools/make_demo.py`) ve vitrin GIF + paylaşım görseli (`tools/make_showcase.py`)
- [x] GitHub etiket / milestone / issue betiği (`tools/github_setup.py`)
- [x] GitHub deposu, ilk commit, etiketler, milestone'lar ve issue'lar
- [ ] Gerçek bir yerel modelle (LM Studio) elle test — #1
- [ ] `v1.0.0` tag'i ve ilk Release — #2

## v1 sonrası fikirler (good first issue adayları)

- [ ] Diğer pencerelerin üstüne oturma (Windows API ile pencere konumları)
- [ ] Çoklu monitör desteği
- [ ] İngilizce arayüz (çeviri dosyaları)
- [ ] Ses efektleri (miyav, adım sesi)
- [ ] Mini oyunlar (top yakalama)
- [ ] Sesli konuşma (Whisper / Piper, isteğe bağlı)
- [ ] Birden fazla hayvanın birbiriyle etkileşmesi
- [ ] Ekran kenarına tırmanma animasyonu
- [ ] Paket galerisi
- [ ] Kuki ve Nane için üzgün poz, Kuki için tek patiyle el sallama
- [ ] MagicaVoxel (.vox) dosyalarından karakter içe aktarma
- [ ] Linux/macOS'ta da görev çubuğundan gizleme

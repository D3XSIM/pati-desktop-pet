# Değişiklik günlüğü

Biçim [Keep a Changelog](https://keepachangelog.com/tr-TR/1.1.0/) tabanlıdır ve sürümler [SemVer](https://semver.org/lang/tr/) kullanır.

## [1.0.0] - 2026-11-30

### Eklendi

- Karakterin üstünde açılan yazı kutusu (Codex maskotundaki gibi): tıkla, yaz, Enter → cevap konuşma balonunda. Eski sohbet penceresi menüde "Sohbet geçmişi…" olarak duruyor.
- Konuşma balonu ve yazı kutusu proje sahibinin piksel art tasarımlarıyla yenilendi.
- Uzun cevaplar balonda en fazla 5 satır gösterilir; tekerlek, kaydırma çubuğu ya da sürükleyerek okunur. Fare balonun üstündeyken balon kaybolmaz.
- Duygu algılama: Pati mesajındaki duyguyu anlar (üzgün, mutlu, sevgi, şaşkın, korku, yorgun, dans...) ve ona göre tepki verir. Kuki ve Nane'ye üzgün (yağmur bulutu), sevgi (kalpler) ve şaşkın (ünlem) animasyonları eklendi. Yapay zekâ kapalıyken de duyguya uygun cevap verir.
- Uzun süreli hafıza: Pati eski konuşmaları hatırlar. Kullanıcının yaşını, şehrini, anlattığı önemli anları ("kedimin adı Pamuk", "yarın sınavım var") saklar; konuyla ilgili olanları modele hatırlatır, eski mesajlarda arama yapar, uzun bir aradan sonra üzücü bir olayın nasıl geçtiğini sorar. Hepsi yalnızca bu bilgisayarda (`user://memory.json`); sohbet geçmişi penceresinde "Neleri hatırlıyor?" ve "Hafızayı temizle" düğmeleri var.
- Araç çağırma (tool calling): yapay zekâ saat/tarih öğrenebilir, hatırlatıcı kurup listeleyip iptal edebilir, hesap yapabilir ve hafızada arama yapabilir. OpenAI uyumlu sunucular (LM Studio dahil) ve Anthropic Claude desteklenir. Araçlar yalnızca Pati'nin içinde çalışır (dosya, internet, komut yok). Yerel modellerde araçlar yalnızca mesaj gerektiriyorsa sunulur, böylece normal sohbet yavaşlamaz; küçük model aracı çağırmayı unutursa Pati işi kendisi yapar. Hatırlatıcılar uygulama kapansa da kaybolmaz; zamanı gelince Pati zıplayıp söyler. Yapay zekâ kapalıyken de "saat kaç", "10 dakika sonra ... hatırlat" ve basit hesaplar çalışır. Ayarlardan kapatılabilir.
- Ekranı anlama (Windows): Pati öndeki pencereye ve hoparlörden ses gelip gelmediğine bakarak ne yaptığını tahmin eder. Müzik çalınca dans eder ve ritme uyar (notalar), makale/PDF okurken ya da kod yazarken gözlük takar (Kuki'nin yeni gözlüklü pozu, proje sahibinin çizimi), video açılınca o da izler, 5 dakika uzaklaşınca uyuyakalır, dönünce sevinip selam verir, gece geç saatte esneyip uyumanı söyler. Ekran görüntüsü alınmaz; pencere başlıkları yalnızca bellekte değerlendirilir, kaydedilmez ve gönderilmez (modele en fazla "müzik dinliyor" gibi etkinliğin adı gider). Ayarlar → Genel'den kapatılabilir.
- "Ekranıma bak": istenince ekran görüntüsü alınıp görüntü anlayabilen modele gösterilir (OpenAI uyumlu sunucular ve Claude). Model göremiyorsa ne yapılması gerektiği söylenir. Yalnızca kullanıcı isteyince çalışır; ayarlardan kapatılabilir.
- Tekrar eden görevler (rutinler): her gün, hafta içi, haftanın seçili günleri ya da her X dakikada/saatte bir; hatırlatma, e-posta kontrolü, e-posta taslağı (yine kullanıcı onaylar) ya da yapay zekâya soru ("her sabah günün sözünü söyle"). Sohbetten Türkçe cümleyle ("her gün 9'da maillerimi kontrol et", "salı ve cumaları 18'de spora gitmemi hatırlat") ya da sağ tık → "Görevler…" penceresinden kurulur. Pati kapalıyken kaçırılan görev son 12 saat içindeyse açılışta bir kez çalışır. Küçük modeller şaşırmasın diye her mesajda yalnızca ilgili araçlar sunulur.
- Müzik çalarken kulaklık: dans ve dinleme animasyonları yenilendi; karakter kulaklık takıp ritme sallanır, yanında proje sahibinin çizdiği nota çıkar (art/_fx/nota.png). Kulaklık her pozun baş şekline göre otomatik çizilir.
- Okuma animasyonunda gözlüksüz göz kırpma karesi kaldırıldı (gözlük artık kaybolmuyor); boşta göz kırpma daha seyrek.
- Eski sohbetler: 5000 mesaja kadar saklanır, gün gün sohbetlere ayrılır. Sohbet geçmişi penceresinde tüm eski sohbetler listelenir, aranabilir; her sohbetin altında aynı konudan bahseden "ilgili sohbetler" bağlantıları vardır.
- E-posta: okunmamış postaları kontrol etme (IMAP, salt okunur) ve taslak hazırlama. Yapay zekâ e-posta gönderemez; taslak bir pencerede gösterilir, kullanıcı "Gönder"e basınca SMTP ile gider (ya da e-posta uygulamasında açılır). İsteğe bağlı: yeni e-posta gelince haber verme. Gmail, Yandex, Yahoo, iCloud uygulama şifresiyle; şifre şifreli saklanır. Testler için `tools/mock_mail_server.py`.
- Fareyle sevme: imleç karakterin üstüne gelince pati imlecine dönüşür; sağa-sola sevince kalpler çıkar, mutluluğu artar, arada bir mırıldanır.
- İnternette arama (`web_search` aracı): varsayılan olarak Wikipedia (anahtarsız, ücretsiz); istenirse Brave Search (kendi anahtarınla), kendi SearXNG sunucun ya da Claude seçiliyse Anthropic'in sunucu tarafı web araması. Servise yalnızca arama sorgusu gider. "İnternette ara" denince ve yerel modellerde "nedir/kimdir" sorularında arama modeli beklemeden yapılır; model bulunan bilgiyi kullanmazsa Pati ilk sonucu kendisi söyler. Yapay zekâ kapalıyken de "internette ... ara" çalışır.
- Yerel sunucu adresinin sonuna `/v1` yazılmamışsa otomatik ekleniyor (LM Studio bu durumda yanıltıcı bir hata döndürüyordu).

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

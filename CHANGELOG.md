# Değişiklik günlüğü

Biçim [Keep a Changelog](https://keepachangelog.com/tr-TR/1.1.0/) tabanlıdır ve sürümler [SemVer](https://semver.org/lang/tr/) kullanır.

## [1.4.1] - 2026-12-01

### Düzeltildi

- "10 dakika sonra su içmeyi hatırlat" deyince hatırlatıcı kuruluyor ama Kuki alakasız bir "Hatırlıyorum! …" cevabı veriyordu ("hatırlat" hafıza sorusu sanılıyordu).
- Ajan: tek başına "geri al" artık son klasör düzenlemesini geri alıyor (önceden model hiçbir şey yapmadan "geri alındı" diyebiliyordu).
- Ajan: "Google'da hava durumu ara" Google'da arama açıyor (önceden Wikipedia'da "Google" aranıyordu); "chrome u aç" gibi eki ayrı yazılmış adlar anlaşılıyor; "İndirilenlerdeki ders notları dosyasını aç" klasörü değil dosyayı açıyor; program dosyası istenirse açılmadığı açıkça söyleniyor.
- Ajan: dosya araması içinde proje bulunan klasörlerde 20-30 saniye sürüp Pati'yi donduruyordu; artık 0,1 saniyenin altında.
- İzin penceresi ekran boyunca uzun açılıyordu; artık sabit ve küçük.

## [1.4.0] - 2026-12-01

### Eklendi

- **Ajan: Kuki bilgisayarda iş yapıyor.** "Spotify'ı aç", "YouTube'da lofi müzik aç", "İndirilenler'deki fatura dosyasını bul ve aç", "Masaüstümü düzenle" (dosyaları türüne göre alt klasörlere taşır; önce izin ister, hiçbir şey silmez, "geri al" denebilir), "Alışveriş listesi diye bir not yaz: süt, ekmek", "Alışveriş notuma yumurta ekle", "Notlarımda ne var?", "Fotosentezi araştır ve Fotosentez adlı nota yaz". Notlar `Belgeler\Pati Notları` klasörüne yazılır.
  - **Çok adımlı görevler**: "… nota yaz. Sonra 30 dakika sonra bana hatırlat" gibi istekler adım adım yapılır; bulut modelleri araçları sırayla kendisi çağırır (en fazla 6 tur).
  - **Yerel küçük modellerde de çalışır**: Gemma 3 gibi araç çağıramayan modellerde Pati isteği kendisi anlar ve yapar; model yapmadığı bir işi "yaptım" derse dürüst bir cevapla değiştirilir.
  - **Ekrana bakıp yardım**: "Ekranıma bak, bu hatayı nasıl çözerim?" dersen ekrandaki yazıları okuyup yardım eder (görebilen bir model gerekir; görüntü yalnızca sen isteyince alınır).
  - **Güvenlik**: yalnızca kullanıcı klasörlerine (Masaüstü, Belgeler, İndirilenler, Resimler, Müzik, Videolar) dokunur; program ve betik dosyalarını açmaz; program yalnızca Başlat menüsünden açılır; yerel ağdaki adresleri okumaz. Dosya taşıma ve notun üzerine yazma için izin penceresi çıkar. Ayarlar → Yapay zekâ → "Bilgisayarda iş yapabilsin" ile kapatılabilir.
- **Noel kıyafeti** (proje sahibinin çizimleri, Kuki ve Nane için): Noel Baba şapkası ve atkıyla 8 karelik koşu, oturma, el sallama, uyuma, düşünme/üzgün ve oyun daveti pozları. Dolaptan "Noel kıyafeti" seçilince bu hareketlerde kıyafetli çizimler oynar; çizimi olmayan hareketlerde (okuma, dans, şaşırma, sevinme) Noel şapkası üstten takılır. "Kışın kendiliğinden giyinsin" açıksa 1 Aralık–15 Ocak arasında kendiliğinden giyer, sonra Şubat sonuna kadar bere takar. Paketlerde `<kıyafet>_<animasyon>` adlı animasyonlar (ör. `noel_walk`) kıyafet giyilince normalinin yerine oynar.
- **Kar yağışı**: 1 Aralık–15 Ocak arasında ekranda hafif kar yağar. Sağ tık → "Kar yağsın" ile açılıp kapanır.
- **Yılbaşı**: 31 Aralık'ta Kuki gece yarısı birlikte geri saymayı teklif eder; 23:59:50'den itibaren 10'dan geriye sayar, gece yarısı havai fişeklerle "Mutlu yıllar!" der ve dans eder. Gece yarısını kaçırırsan 1 Ocak'ta ilk açılışta kutlar.

### Değişti

- **İnternette arama daha akıllı**: sorudaki "olacak", "da", "için" gibi kelimeler aramadan atılıyor; soruyla ilgisiz Wikipedia sonuçları eleniyor; bulamazsa daha kısa sorguyla ve İngilizce Wikipedia'da yeniden deneniyor. Türkçe harfsiz yazım da eşleşiyor ("odul" = "ödül"). Hiçbir şey bulunamazsa Kuki bunu söylüyor, tahmin ederse tahmin olduğunu belirtiyor.
- Kuki'nin yana bakan utangaç oturuş pozu kaldırıldı: fareye bakarken, otururken, üzgünken ve sevgi gösterirken normal oturuş pozu kullanılıyor.

## [1.3.0] - 2026-12-01

### Değişti

- **Koşarken de aksesuar**: Kuki koşarken artık hep bere takmıyor; gardıroptan ne seçildiyse (taç, bere, fiyonk, çiçek, parti şapkası) koşarken de başında o duruyor, hiçbir şey seçilmediyse başı açık. Koşma karelerindeki bere `tools/remove_hat.py` ile silindi, başın üstü ve kulaklar tamamlandı (`art/kuki/kosu_N_sapkasiz.png`).
- `pet.json` animasyonlarına isteğe bağlı `heads`: her karede başın tepesi; aksesuar oraya takılır (baş karenin ortasında olmayan koşu gibi animasyonlar için). Önceki `"hat": true` bayrağı kaldırıldı.

## [1.2.0] - 2026-12-01

### Değişti

- **Kuki'nin yeni koşma animasyonu**: proje sahibinin çizdiği 8 karelik, bereli koşu (`art/kuki/kosu_1-8.png`). Kareler çizimdeki yerleriyle hizalanır; sıçrarken havalanır. Bu animasyonda Kuki kendi beresini taktığı için gardıroptaki aksesuar koşarken gizlenir, durunca geri gelir (pet.json'da animasyona `"hat": true`).
- `tools/pixel_art_import.py` kırpma bilgisini de verebiliyor (animasyon karelerini hizalamak için).

## [1.1.1] - 2026-11-30

### Düzeltildi

- **Windows'ta Pati.exe artık kendi simgesini ve adını taşıyor.** Önceki sürümlerde exe'de Godot'nun simgesi ve "Godot Engine" adı kalıyordu; Başlat menüsü kısayolunda ve Görev Yöneticisi'nde öyle görünüyordu. Dosya özelliklerinde sürüm de artık doğru yazıyor.
- Yayın iş akışı exe'nin adını ve sürümünü denetliyor; yanlışsa yayın durur.

## [1.1.0] - 2026-11-30

### Eklendi

- **Windows kurulum programı**: `Pati-v1.1.0-windows-setup.exe`. Yönetici izni istemez, Başlat menüsüne kısayol ekler (masaüstü kısayolu isteğe bağlı), "Uygulamalar" listesinden kaldırılabilir. Kaldırınca "açılışta başlat" kaydı da silinir; anılar ve ayarlar kalır. Kaynak: `installer/pati.iss` (Inno Setup).
- **Otomatik güncelleme**: Kurulum programıyla kurulmuş Pati yeni sürüm çıkınca "Sağ tık → Güncelle" der; basınca kurulum dosyasını indirir, GitHub'ın verdiği SHA-256 özetiyle doğrular (tutmazsa siler ve çalıştırmaz), sessizce kurar ve yeniden açılır. Zip sürümünde sürüm sayfası açılır.
- **winget paketi** dosyaları: `tools/winget_manifest.py` (`packaging/winget/`).
- **Top oyunu**: Sağ tık → Oyna ya da topu fareyle tutup fırlat; karakter koşup ağzıyla yakalar, sana getirip bırakır.
- **Gardırop**: Bere, parti şapkası, taç, fiyonk ve çiçek; proje sahibinin aksesuarlı çizimlerinden (`art/aksesuarlar/`) kesilir (`tools/extract_accessories.py`) ve her pozda başın üstüne ya da kulağın yanına, çizimdeki yerine göre oturur. Kışın kendiliğinden bere takabilir. Sağ tık → Dolap ve başarımlar.
- **Seviye ve başarımlar**: Sevmek, beslemek, sohbet, top, odak ve görevler XP kazandırır; seviye atladıkça aksesuarların kilidi açılır. 13 başarım (İlk sohbet, Top ustası, Odak ustası, Can dostu…).
- **İki hayvan bir arada**: Sağ tık → Arkadaşını çağır. Kuki ile Nane yan yana durur, kendi aralarında sohbet eder, birlikte dans eder; müzikte ikisi de dans eder, uzaklaşınca ikisi de uyur.
- **Günün özeti**: Akşam (varsayılan 21:00) ya da "günün özeti" deyince: kaç kez sohbet ettiniz, top oynadınız, kaç odak turu bitirdin, en çok ne yaptın (kod, müzik, okuma…). Yapay zekâ bağlıysa kendi ağzından anlatır.
- **Odak modu (Pomodoro)**: 25 dakika odak, 5 dakika mola (ayarlanabilir), 4 turda bir uzun mola. Karakter gözlüğüyle sessizce bekler, başının üstünde geri sayım; "25 dakika odaklanmam lazım" demek de yeter.
- **Hava durumu** (Open-Meteo, anahtarsız): "İstanbul'da hava nasıl?", "yarın yağmur var mı?"; şemsiye/soğuk/sıcak uyarıları. "Her sabah 8'de hava durumunu söyle" görevi.
- **Takvim**: Google/Outlook/Apple takviminin gizli iCal adresiyle yaklaşan etkinlikleri söyler, 10 dakika önce hatırlatır. "Takvimimde bugün ne var?"
- **Pil uyarısı** (dizüstü): %20 ve %10'da uyarır, şarja takınca teşekkür eder.
- **Güncelleme kontrolü**: Günde bir kez GitHub'a bakar; yeni sürüm varsa söyler ve menüye ekler. Ayarlardan kapatılabilir.
- **İngilizce arayüz**: Ayarlar → Genel → Dil / Language (Otomatik, Türkçe, English). Menüler, pencereler, konuşma balonları, karakterlerin cümleleri İngilizce olur; yapay zekâ İngilizce cevap verir. Çeviri listesi `scripts/i18n/en_strings.gd`, eksik çeviri CI'da yakalanır (`tools/i18n_extract.py --check`).
- **Karakter yap**: Sağ tık → Karakter yap… Kendi çizimlerini (PNG/WEBP/JPG, büyük ya da piksel art) seç; Pati onları temiz piksel art'a çevirip tüm animasyonlarıyla yeni bir karakter paketi yapar.

### Değişti

- Ekran izleyici artık Windows'un hazır .NET derleyicisiyle küçük bir programa derleniyor: bellek kullanımı ~83 MB'tan ~25 MB'a indi (derleyici yoksa PowerShell'e döner).
- Tıklanabilir bölge birden fazla parçadan oluşabiliyor (top ve ikinci hayvan için); aradaki masaüstü tıklanabilir kalıyor.
- JSON olmayan cevaplar (ör. takvim .ics) artık JSON olarak çözülmeye çalışılmıyor.
- Yayın iş akışı kurulum programını Windows'ta derleyip kurarak ve kaldırarak dener; etiket `project.godot` sürümüyle aynı değilse yayın durur.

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

# Pati 1.4.1 🐾

Kış geldi: ekranda kar yağıyor, Kuki ve Nane Noel kıyafeti giyiyor, yılbaşı gecesi birlikte geri sayıyorsunuz. Kuki artık bilgisayarında iş de yapıyor. Top oynuyor, şapka takıyor, seviye atlıyor; Windows'ta tek tıkla kuruluyor ve kendini güncelliyor.

## İndir ve çalıştır

| Sistem | Dosya | Çalıştır |
|---|---|---|
| **Windows (önerilen)** | `Pati-v1.4.1-windows-setup.exe` | Çalıştır, kur. Yönetici izni istemez, Başlat menüsüne eklenir |
| Windows (kurulumsuz) | `Pati-v1.4.1-windows.zip` | Zip'i çıkar, `Pati.exe` |
| Linux | `Pati-v1.4.1-linux.zip` | Zip'i çıkar, `./Pati.x86_64` |
| macOS | `Pati-v1.4.1-macos.zip` | `Pati.app` (imzasız: sağ tık → Aç) |

> Windows SmartScreen "tanınmayan uygulama" diyebilir: **Ek bilgi → Yine de çalıştır**. Uygulama imzasız olduğu için böyle; kaynak kodu bu depoda.

Eski bir sürüm kullanıyorsan anıların, ayarların ve görevlerin aynen kalır; kurulum programını çalıştırman ya da yeni zip'i açman yeter.

## 1.4.1'de düzeltilen

- Hatırlatıcı kurarken Kuki artık alakasız cevap vermiyor.
- Ajan: "geri al", "Google'da … ara", "… dosyasını aç" doğru çalışıyor; dosya araması çok daha hızlı; izin penceresi düzgün boyutta.

## 1.4.0'da yeni

- **Kuki bilgisayarda iş yapıyor**: "Spotify'ı aç", "YouTube'da lofi aç", "İndirilenler'deki faturayı bul ve aç", "Masaüstümü düzenle", "Alışveriş listesi diye bir not yaz: süt, ekmek", "Fotosentezi araştır ve nota yaz". Birkaç adımlı istekleri sırayla yapar. Dosya taşımadan önce izin ister, hiçbir şeyi silmez, program dosyalarını açmaz. Ayarlar → Yapay zekâ'dan kapatılabilir.
- **Noel kıyafeti** (Kuki ve Nane): Dolap → Noel kıyafeti. Koşarken, otururken, el sallarken, uyurken Noel Baba şapkası ve atkıyla. Aralık'ta kendiliğinden giyilir.
- **Kar yağışı**: Aralık'ta ekranda kar yağar; sağ tık → "Kar yağsın" ile açılıp kapanır.
- **Yılbaşı**: 31 Aralık gecesi Kuki seninle 10'dan geri sayar, gece yarısı havai fişek atar.
- **Daha akıllı arama**: Soruyla ilgisiz sonuçlar elenir, bulamazsa yeniden denenir; hiçbir şey bulunamazsa Kuki uydurmaz, "bulamadım" der.

## 1.3.0'da yeni

- **Koşarken de aksesuar**: Kuki koşarken artık hep bere takmıyor. Gardıroptan ne seçtiysen koşarken de başında o duruyor; hiçbir şey seçmediysen başı açık.
- Kurulum programıyla kurduysan Kuki sana haber verir: **Sağ tık → Güncelle**.

## 1.2.0'da yeni

- **Yeni koşma animasyonu**: Kuki 8 karelik yeni bir koşuyla koşuyor; sıçrarken havalanıyor.

## 1.1.1'de düzeltilen

- Windows'ta `Pati.exe` artık kendi simgesini ve adını taşıyor (Başlat menüsünde Godot logosu yerine Kuki görünür).

## 1.1 ile gelenler

- **Kurulum programı ve otomatik güncelleme**: Yeni sürüm çıkınca Kuki söyler; *Sağ tık → Güncelle* deyince indirir, GitHub'daki SHA-256 özetiyle doğrular, kurar ve yeniden açılır.
- **Top oyunu**: *Sağ tık → Oyna* ya da topu fareyle fırlat; Kuki koşup yakalar ve geri getirir.
- **Gardırop**: Bere, parti şapkası, taç, fiyonk, çiçek. Seviye atladıkça açılır; *Sağ tık → Dolap ve başarımlar*.
- **Seviye ve 13 başarım**: Sevmek, beslemek, sohbet, top ve odak XP kazandırır.
- **İki hayvan**: *Sağ tık → Arkadaşını çağır*. Kuki ile Nane kendi aralarında sohbet eder, birlikte dans eder.
- **Odak modu (Pomodoro)**: 25 dk odak, 5 dk mola; "25 dakika odaklanmam lazım" demen yeter.
- **Günün özeti**: Akşam ne yaptığınızı anlatır.
- **Hava durumu** (anahtarsız) ve **takvim** (iCal adresi): "Yarın yağmur var mı?", "Takvimimde bugün ne var?"
- **Pil uyarısı** (dizüstü) ve **güncelleme kontrolü**.
- **İngilizce arayüz**: Ayarlar → Genel → Dil / Language.
- **Karakter yap**: Kendi çizimlerinden yeni bir karakter paketi.

## Gizlilik

Telemetri yok. Güncelleme kontrolü yalnızca GitHub'dan en son sürümün bilgisini okur (Ayarlar'dan kapatılabilir); kurulum dosyası yalnızca sen "Güncelle"ye basınca indirilir.

Tüm değişiklikler: [CHANGELOG.md](https://github.com/D3XSIM/pati-desktop-pet/blob/main/CHANGELOG.md)

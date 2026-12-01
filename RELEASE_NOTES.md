# Pati 1.3.0 🐾

Kuki koşarken de gardırobundaki aksesuarı takıyor: taç, bere, fiyonk, çiçek ya da parti şapkası. Top oynuyor, şapka takıyor, seviye atlıyor; Windows'ta tek tıkla kuruluyor ve kendini güncelliyor.

## İndir ve çalıştır

| Sistem | Dosya | Çalıştır |
|---|---|---|
| **Windows (önerilen)** | `Pati-v1.3.0-windows-setup.exe` | Çalıştır, kur. Yönetici izni istemez, Başlat menüsüne eklenir |
| Windows (kurulumsuz) | `Pati-v1.3.0-windows.zip` | Zip'i çıkar, `Pati.exe` |
| Linux | `Pati-v1.3.0-linux.zip` | Zip'i çıkar, `./Pati.x86_64` |
| macOS | `Pati-v1.3.0-macos.zip` | `Pati.app` (imzasız: sağ tık → Aç) |

> Windows SmartScreen "tanınmayan uygulama" diyebilir: **Ek bilgi → Yine de çalıştır**. Uygulama imzasız olduğu için böyle; kaynak kodu bu depoda.

Eski bir sürüm kullanıyorsan anıların, ayarların ve görevlerin aynen kalır; kurulum programını çalıştırman ya da yeni zip'i açman yeter.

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

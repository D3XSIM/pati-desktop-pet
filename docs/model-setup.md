# Pati'ye model bağlama rehberi

Pati'nin yapay zekâsı **isteğe bağlıdır**. Bağlamazsan hazır cümleleriyle konuşur.
Bağlamak için: sağ tık → **Ayarlar…** → **Yapay Zekâ**.

## 1. LM Studio (önerilen, en kolayı)

1. [LM Studio](https://lmstudio.ai)'yu kur.
2. *Discover* sekmesinden küçük bir model indir. Örnekler: `Qwen2.5 1.5B Instruct`, `Llama 3.2 1B Instruct`, `Gemma 3 1B`.
3. *Developer* sekmesine geç, modeli yükle ve **Start Server** de. Varsayılan adres `http://localhost:1234/v1`.
4. Pati ayarlarında **LM Studio (yerel)** seç. İstersen **Listele** ile modeli seç, boş bırakırsan yüklü model kullanılır.
5. **Bağlantıyı test et**.

PC'yi yormamak için: işin bitince LM Studio'da modeli *Eject* et ya da sunucuyu durdur. Pati kendi başına hiçbir model açmaz.

Komut satırından da yapılabilir (LM Studio'nun `lms` aracıyla):

```bash
lms get https://huggingface.co/lmstudio-community/Qwen2.5-1.5B-Instruct-GGUF
lms server start
lms load qwen2.5-1.5b-instruct
# işin bitince
lms unload --all
lms server stop
```

### Hangi model? (gerçek testlerden)

Pati, Qwen2.5 1.5B Instruct ile LM Studio üzerinden test edildi (RTX 4070 SUPER):

| | Sonuç |
|---|---|
| Hız | Cevap başına 0,3-0,6 saniye |
| Hareket seçimi | Çalışıyor: sevinince dans ediyor, yorgunken uyuyor (JSON şeması sayesinde) |
| İngilizce | İyi |
| Türkçe | Anlaşılır ama bazen tuhaf cümleler kuruyor |

**Öneri:** Türkçe konuşacaksan **3-4 milyar parametreli** bir model daha doğal konuşur (ör. Qwen2.5 3B Instruct, Gemma 3 4B). 1-1.5B modeller zayıf bilgisayarlar için iyidir.

Pati'nin küçük modeller için önlemleri:
- LM Studio, llama.cpp, Ollama ve OpenAI'da cevap bir **JSON şemasına zorlanır**; böylece model her zaman bir hareket (dans, zıplama, uyku...) seçer. Sunucu desteklemezse şemasız tekrar denenir.
- Emojiler, `<tool_call>` gibi model artıkları ve "Size nasıl yardımcı olabilirim?" gibi asistan kalıbı cümleler temizlenir.
- Model anlamlı bir cümle kuramazsa Pati, modelin seçtiği ruh hâline uyan kendi hazır cümlesini söyler.

## 2. llama.cpp sunucusu (terminalde)

```bash
llama-server -m C:/modeller/qwen2.5-1.5b-instruct-q4_k_m.gguf --port 8080 -c 2048
```

Pati'de **llama.cpp llama-server (yerel)** seç. Adres: `http://localhost:8080/v1`.

KoboldCpp (`http://localhost:5001/v1`), Jan (`http://localhost:1337/v1`) ve Ollama (`http://localhost:11434/v1`) aynı şekilde çalışır. Başka bir sunucu için **Özel OpenAI uyumlu sunucu** seç ve adresi kendin yaz.

## 3. Terminal komutu (arka planda hiçbir şey açık kalmaz)

Pati her mesajda komutu çalıştırır, çıktıyı okur ve süreç kapanır.

```
llama-cli -m C:/modeller/model.gguf -no-cnv --no-display-prompt -n 120 -p "{prompt}"
```

- `{prompt}` yerine sohbet metni konur. Bu yer tutucu şablonda **mutlaka** olmalı.
- Komut kabuk üzerinden değil doğrudan çalıştırılır. Bu yüzden `|`, `>` gibi kabuk özellikleri çalışmaz; prompt'taki özel karakterler de komut enjeksiyonuna yol açmaz.
- Dezavantajı: model her seferinde yeniden yüklenir, cevap birkaç saniye gecikebilir.
- llama.cpp sürümleri arasında bayraklar değişebilir. Komutun terminalde tek başına çalıştığından emin ol.

## 4. Bulut + kendi API anahtarın

| Sağlayıcı | Anahtar nereden alınır |
|---|---|
| OpenAI | platform.openai.com → API keys |
| Anthropic Claude | console.anthropic.com → API Keys |
| Google Gemini | aistudio.google.com → Get API key |
| OpenRouter | openrouter.ai → Keys (tek anahtarla birçok model) |
| Groq | console.groq.com → API Keys |
| DeepSeek | platform.deepseek.com |
| Mistral | console.mistral.ai |

Sağlayıcıyı seç, anahtarı yapıştır, **Listele** ile modeli seç, **Kaydet**.

- Claude için model boş bırakılırsa `claude-opus-5-5` kullanılır.
- Claude'da sohbet kısa olduğu için düşük "effort" ayarı gönderilir.
- Destekleyen Claude modellerinde, bir istek güvenlik nedeniyle reddedilirse Anthropic'in sunucu tarafı yedek modeli (`fallbacks: "default"`) cevabı devralır.

**Anahtar güvenliği**:
- Anahtarlar şifreli dosyada tutulur, log'lara ve hata mesajlarına yazılmaz.
- En güvenli yol ortam değişkenidir. Windows'ta:

  ```powershell
  setx PATI_API_KEY "anahtarın"
  ```

## Sorun giderme

| Mesaj | Çözüm |
|---|---|
| "Modele ulaşılamadı" | Yerel sunucu açık mı? Adres ve port doğru mu? |
| "API anahtarı hatalı ya da eksik" | Anahtarı yeniden yapıştır. Doğru sağlayıcıyı seçtiğinden emin ol. |
| "Model boş cevap verdi" | *Max token* değerini artır (düşünen modeller daha fazla token ister). |
| "Zaman aşımı" | Model bilgisayarın için büyük olabilir; daha küçük bir model dene. |

Bağlantıyı uygulamayı açmadan uçtan uca denemek için (ayarlara kaydedilmez):

```bash
godot --path . -- --ai=lmstudio --ask="Merhaba!|Benim adım Deniz.|Seni seviyorum!"
```

Model kurmadan test etmek için sahte sunucuyu kullanabilirsin:

```bash
python tools/mock_llm_server.py
```

Sonra Pati'de **Özel OpenAI uyumlu sunucu** seç ve adres olarak `http://127.0.0.1:8765/v1` yaz.

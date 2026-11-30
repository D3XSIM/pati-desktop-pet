# Mimari

```
┌──────────────────────────── Godot 4 (GDScript) ────────────────────────────┐
│ main.gd                                                                      │
│  ├ Şeffaf, kenarlıksız, her zaman üstte pencere (görev çubuğu hariç ekran)  │
│  ├ Fare geçirgenliği: yalnızca Pati + balon bölgesi tıklanabilir            │
│  ├ Sağ tık menüsü, tepsi ikonu (StatusIndicator)                            │
│  └ ChatWindow, SettingsWindow (ayrı işletim sistemi pencereleri)            │
│                                                                              │
│ Pet (Node2D) → PetView: SpritePetView (2D piksel art) | VoxelPetView (3D)   │
│  └ PetStateMachine → idle / walk / jump / fall / dragged / sit / sleep / emote│
│                                                                              │
│ Autoload'lar                                                                  │
│  ├ Settings     user://settings.cfg                                          │
│  ├ SaveManager  user://save.json (PetStats + kapanış zamanı)                 │
│  ├ PackLoader   res://packs + user://packs → SpriteFrames ya da voxel model  │
│  └ Brain        sağlayıcı seçimi, HTTP, hafıza (user://memory.json)          │
└───────────────────────────────────────┬──────────────────────────────────────┘
                                        │ yalnızca sohbette / seyrek olaylarda
                                        ▼
       OpenAICompatProvider │ AnthropicProvider │ CommandProvider │ NoneProvider
```

## Önemli kararlar

**Piksel art, kodla çizilmiş.**
- `tools/draw_pixel_pets.py` karakterleri parçalardan (kuyruk, gövde, kalça, patiler, kafa, kulaklar, yüz) çizer.
- Her parça düz renkle boyanır, sağ altına hilal biçiminde gölge alır (ışık sol üstten), kendi konturunu çizer ve arkasındakine gölge düşürür.
- Üç duruş var: oturma, dört ayak üstünde yürüme ve kıvrılıp uyuma.
- Animasyon kareleri aynı çizimin parametreleri değiştirilerek üretilir; sonuç tek bir sprite sayfasıdır.
- `SpritePetView` sayfayı `AnimatedSprite2D` ile oynatır. Tıklama alanı, tüm karelerdeki dolu piksellerin birleşimidir.

**3D voxel (isteğe bağlı paketler), ama hafif.**
- Her karakter, kutulardan (voxel) oluşan parçalardır (gövde, kafa, kulaklar, bacaklar, kuyruk, kanatlar).
- `VoxelMesh` her parçayı tek bir `ArrayMesh`'e çevirir; renkler köşe rengi olarak yazılır, tek malzeme yeter.
- `VoxelPetView` modeli küçük bir `SubViewport`'ta ortografik, izometrik kamerayla çizer ve ekrana bir `Sprite2D` olarak koyar.
- `pixel_size` > 1 ise görüntü daha düşük çözünürlükte çizilip büyütülür: piksel art görünüm.
- Animasyonlar prosedüreldir: her karede parça açıları hesaplanır (`_apply_pose`).
- Görüntü yalnızca saniyede 12 kez (uyurken 6) yeniden çizilir. Hem bilgisayarı yormaz hem de voxel/piksel stiline uygun "kare kare" bir his verir.

**Arka plan uygulaması.**
- Godot'nun "görev çubuğunda gösterme" ayarı yok.
- `Taskbar.hide_window()` Windows'ta pencereye `WS_EX_TOOLWINDOW` stilini ekler; bu iş, açılışta bir kez gizli çalışan küçük bir PowerShell komutuyla yapılır.
- Pencere stili Godot tarafından yenilenirse (ör. "her zaman üstte" değişince) tekrar uygulanır.

**Tek büyük şeffaf pencere.**
- Pencere ekranın kullanılabilir alanını kaplar. Pati'nin koordinatları doğrudan ekran koordinatlarıdır; fizik de basit kalır.
- `DisplayServer.window_set_mouse_passthrough()` her karede Pati'nin dikdörtgenine ayarlanır; değişmediyse tekrar çağrılmaz.
- Windows'ta bu bölge aynı zamanda pencerenin *görünen* kısmıdır. Bu yüzden konuşma balonu da bölgeye eklenir.
- Sürüklerken bölge kaldırılır ki fare hareketleri kaçmasın.

**Basit, elle yazılmış fizik.**
- Yerçekimi, sekme ve kenar çarpışması `Pet.step_physics()` içinde.
- Fizik motoruna ve çarpışma şekillerine gerek yok.

**Durumlar ayrı dosyalarda.**
- Her davranış `scripts/pet/states/` altında küçük bir sınıf.
- Karar mantığı (`PetIdleState.choose_next`) saf bir fonksiyon, bu yüzden test edilebiliyor.

**Yapay zekâ isteğe bağlı ve hafif.**
- `Brain` hiçbir modeli kendisi yüklemez.
- Aynı anda tek istek gönderir.
- Kendiliğinden yorumlar varsayılan olarak kapalıdır ve 15 dakikada en fazla bir kez yapılır.
- Model cevabı `{"reply", "action", "mood"}` JSON'u olarak istenir. `ResponseParser` bozuk JSON'u, `<think>` bloklarını ve kod çitlerini tolere eder.

**Sağlayıcı katmanı.**
- OpenAI uyumlu tek bir sağlayıcı, yerel sunucuların ve çoğu bulut servisinin hepsini kapsar.
- Anthropic'in Messages API'si ayrı bir sağlayıcıdır.
- Yeni bir OpenAI uyumlu servis eklemek için `provider_presets.gd` dosyasına bir satır yeterli.

**Anahtarlar ayrı ve şifreli.**
- `Secrets` anahtarları `ConfigFile.save_encrypted_pass` ile saklar.
- Hata mesajları kullanıcıya gösterilmeden önce `Secrets.redact()` ile maskelenir.

## Performans bütçesi

| Ayar | Değer |
|---|---|
| `application/run/low_processor_mode` | açık |
| `application/run/max_fps` | 30 |
| `physics/common/physics_ticks_per_second` | 30 |
| Uyurken animasyon hızı | %60 |

Ölçülen: boştayken ~%0,1 CPU.

## Testler

- `tests/run_tests.tscn` küçük bir test çalıştırıcısıdır. Ek bağımlılık yok.
- `test_*.gd` dosyalarındaki `test_*` fonksiyonlarını çalıştırır.
- Sahne olarak çalışır, böylece autoload'lar yüklü olur.
- HTTP testleri `tools/mock_llm_server.py` sunucusuna bağlanır; sunucu kapalıysa atlanır.

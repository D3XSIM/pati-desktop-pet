extends Node
## Kullanıcı ayarları (autoload: Settings).
## user://settings.cfg dosyasında ConfigFile olarak saklanır.
## API anahtarları burada DEĞİL, scripts/brain/secrets.gd ile şifreli dosyada tutulur.

signal changed(section: String, key: String)

const PATH := "user://settings.cfg"

const DEFAULTS := {
	"general": {
		"pack": "kuki",
		"language": "auto",      # arayüz dili: "auto" (sistem Türkçeyse Türkçe, değilse İngilizce) | "tr" | "en"
		"scale": 2,              # karakter ekranda kaç kat büyüsün (96 px × ölçek)
		"mode": "mascot",        # "mascot" (köşede durur) | "roam" (dolaşır)
		"corner": "right",       # maskot modunda: "left" | "right"
		"speed": 1.0,
		"pixel_size": 1,         # yalnızca 3D paketler: 1 = temiz voxel, 2-4 = iri piksel
		"outline": false,        # yalnızca 3D paketler: koyu kontur
		"always_on_top": true,
		"autostart": false,
		"sense_screen": true,
		"accessory": "",         # gardırop: takılı aksesuar ("" = yok)
		"seasonal_outfit": true, # kışın kendiliğinden bere
		"snow": "auto",         # kar: "auto" (1 Aralık-15 Ocak) | "on" | "off" (sağ tık → Kar yağsın)
		"new_year_done": 0,      # yılbaşı kutlaması yapılan yıl
		"nye_hint_day": "",      # 31 Aralık haberi verilen yıl
		"daily_summary": true,   # akşam günün özetini söyle
		"summary_time": "21:00",
		"companion": "",
		"city": "",              # hava durumu için şehir (boşsa hafızadaki şehir)
		"check_updates": true,   # günde bir kez yeni sürüm var mı bak
		"last_update_check": "",
		"calendar_notify": true, # takvim etkinliklerinden 10 dakika önce hatırlat         # yanında ikinci bir hayvan (paket kimliği, "" = yok)
		"focus_minutes": 25,     # odak modu (Pomodoro)
		"break_minutes": 5,    # ekranı anla: müzik, okuma, kod, uzaklaşma (yalnızca Windows, yalnızca bellekte)
	},
	"ai": {
		"preset": "none",        # provider_presets.gd içindeki kimlik
		"base_url": "",
		"model": "",
		"command": "",
		"max_tokens": 120,
		"timeout": 30,
		"spontaneous": false,    # olaylara kendiliğinden yorum (varsayılan kapalı = PC yorulmaz)
		"tools": true,           # saat, hatırlatıcı, hesap makinesi, hafızada arama (tool calling)
		"web_search": "wikipedia",   # web_search.gd: wikipedia | brave | searxng | claude | off
		"searxng_url": "",
		"screen_look": true,     # "ekranıma bak" deyince ekran görüntüsünü modele göster (yalnızca istenince)
		"agent": true,           # ajan: program/site/dosya aç, not yaz, klasör düzenle (değiştiren adımlar onay ister)
		"cloud_warning_ok": false,
	},
	"email": {
		"address": "",           # şifre (uygulama şifresi) secrets.cfg içinde şifreli durur
		"imap_host": "",         # boşsa adresin alan adından bulunur (Gmail, Yandex, Yahoo, iCloud)
		"imap_port": 993,
		"smtp_host": "",
		"smtp_port": 465,
		"notify": false,         # yeni e-posta gelince haber ver (10 dakikada bir bakar)
	},
}

var _cfg := ConfigFile.new()


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	_cfg = ConfigFile.new()
	if FileAccess.file_exists(PATH):
		var err := _cfg.load(PATH)
		if err != OK:
			push_warning("Ayarlar okunamadı, varsayılanlar kullanılıyor (%s)" % error_string(err))
			_cfg = ConfigFile.new()


func save_settings() -> void:
	var err := _cfg.save(PATH)
	if err != OK:
		push_warning("Ayarlar kaydedilemedi: %s" % error_string(err))


func get_value(section: String, key: String) -> Variant:
	var fallback: Variant = DEFAULTS.get(section, {}).get(key)
	return _cfg.get_value(section, key, fallback)


func set_value(section: String, key: String, value: Variant, save := true) -> void:
	if get_value(section, key) == value:
		return
	_cfg.set_value(section, key, value)
	if save:
		save_settings()
	changed.emit(section, key)


## Kısayollar
func g(key: String) -> Variant:
	return get_value("general", key)


func ai(key: String) -> Variant:
	return get_value("ai", key)

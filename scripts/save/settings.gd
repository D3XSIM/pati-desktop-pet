extends Node
## Kullanıcı ayarları (autoload: Settings).
## user://settings.cfg dosyasında ConfigFile olarak saklanır.
## API anahtarları burada DEĞİL, scripts/brain/secrets.gd ile şifreli dosyada tutulur.

signal changed(section: String, key: String)

const PATH := "user://settings.cfg"

const DEFAULTS := {
	"general": {
		"pack": "kuki",
		"scale": 2,              # karakter ekranda kaç kat büyüsün (96 px × ölçek)
		"mode": "mascot",        # "mascot" (köşede durur) | "roam" (dolaşır)
		"corner": "right",       # maskot modunda: "left" | "right"
		"speed": 1.0,
		"pixel_size": 1,         # yalnızca 3D paketler: 1 = temiz voxel, 2-4 = iri piksel
		"outline": false,        # yalnızca 3D paketler: koyu kontur
		"always_on_top": true,
		"autostart": false,
	},
	"ai": {
		"preset": "none",        # provider_presets.gd içindeki kimlik
		"base_url": "",
		"model": "",
		"command": "",
		"max_tokens": 120,
		"timeout": 30,
		"spontaneous": false,    # olaylara kendiliğinden yorum (varsayılan kapalı = PC yorulmaz)
		"cloud_warning_ok": false,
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

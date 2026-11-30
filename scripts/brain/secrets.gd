class_name Secrets
extends RefCounted
## API anahtarlarını saklar.
##
## Anahtarlar user://secrets.cfg dosyasında, bu bilgisayara özgü bir parolayla
## ŞİFRELİ tutulur (ConfigFile.save_encrypted_pass). Bu, dosyanın düz metin olarak
## okunmasını engeller ama gerçek bir parola kasası değildir: aynı bilgisayarda
## Pati'yi çalıştırabilen biri anahtarı çözebilir. README'de de böyle yazıyor.
##
## PATI_API_KEY ortam değişkeni tanımlıysa her zaman o kullanılır.
## Anahtar hiçbir zaman log'a, hata mesajına ya da ayar dosyasına yazılmaz.

const PATH := "user://secrets.cfg"
const ENV_VAR := "PATI_API_KEY"


static func _password() -> String:
	var id := OS.get_unique_id()
	if id.is_empty():
		id = "yerel"
	return "pati-anahtar-v1-" + id


static func _load(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(path):
		if cfg.load_encrypted_pass(path, _password()) != OK:
			push_warning("Anahtar dosyası açılamadı (başka bir bilgisayardan mı kopyalandı?). Anahtarı yeniden gir.")
			cfg = ConfigFile.new()
	return cfg


static func get_api_key(preset_id: String, path := PATH) -> String:
	var env := OS.get_environment(ENV_VAR).strip_edges()
	if not env.is_empty():
		return env
	return str(_load(path).get_value("keys", preset_id, ""))


static func set_api_key(preset_id: String, key: String, path := PATH) -> bool:
	var cfg := _load(path)
	key = key.strip_edges()
	if key.is_empty():
		if cfg.has_section_key("keys", preset_id):
			cfg.erase_section_key("keys", preset_id)
	else:
		cfg.set_value("keys", preset_id, key)
	# Hiç anahtar kalmadıysa dosyayı tamamen sil (boş dosyayı şifrelemeye gerek yok;
	# Godot'nun Linux sürümü boş veriyi şifrelerken motor içi hata da basıyor).
	if not cfg.has_section("keys") or cfg.get_section_keys("keys").is_empty():
		if FileAccess.file_exists(path):
			return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
		return true
	return cfg.save_encrypted_pass(path, _password()) == OK


static func has_api_key(preset_id: String, path := PATH) -> bool:
	return not get_api_key(preset_id, path).is_empty()


static func from_env() -> bool:
	return not OS.get_environment(ENV_VAR).strip_edges().is_empty()


## Ekranda gösterilebilir hâli: "••••abcd"
static func mask(key: String) -> String:
	if key.length() <= 8:
		return "••••"
	return "••••" + key.right(4)


## Bir metindeki anahtarı maskeler (hata mesajlarına sızmasın diye).
static func redact(text: String, key: String) -> String:
	if key.length() < 4:
		return text
	return text.replace(key, mask(key))

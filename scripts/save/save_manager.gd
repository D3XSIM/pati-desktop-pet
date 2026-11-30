extends Node
## Evcil hayvanın durumunu kaydeder/yükler (autoload: SaveManager).
## Dosya: user://save.json  →  { "stats": {...}, "saved_at": unix_zamanı }

const PATH := "user://save.json"
const AUTOSAVE_SECONDS := 60.0

var stats := PetStats.new()
var progress := PetProgress.new()
## Uygulama kapalıyken geçen süre (saniye). Açılışta bir kez hesaplanır.
var offline_seconds := 0.0

var _timer := 0.0


func _ready() -> void:
	load_game()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= AUTOSAVE_SECONDS:
		_timer = 0.0
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		save_game()


func load_game() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var text := FileAccess.get_file_as_string(PATH)
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Kayıt dosyası bozuk, yeni başlanıyor.")
		return
	stats = PetStats.from_dict(data.get("stats", {}))
	if typeof(data.get("progress")) == TYPE_DICTIONARY:
		progress = PetProgress.from_dict(data.progress)
	var saved_at := float(data.get("saved_at", 0))
	if saved_at > 0:
		offline_seconds = maxf(0.0, Time.get_unix_time_from_system() - saved_at)
		stats.apply_offline(offline_seconds)


func save_game() -> void:
	var data := {
		"version": 1,
		"stats": stats.to_dict(),
		"progress": progress.to_dict(),
		"saved_at": Time.get_unix_time_from_system(),
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Kayıt yazılamadı: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(data, "\t"))

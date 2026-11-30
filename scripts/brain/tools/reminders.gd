class_name Reminders
extends RefCounted
## Pati'nin hatırlatıcıları. Dosya: user://reminders.json (uygulama kapanınca da kaybolmaz).
## Zamanlar UTC unix saniyesi olarak saklanır; ekranda yerel saat gösterilir.

const PATH := "user://reminders.json"
const MAX_MINUTES := 7 * 24 * 60      # en fazla bir hafta sonrası
const MAX_ITEMS := 20

var items: Array[Dictionary] = []     # [{id: int, due: unix, message: String}]
var path := PATH
var _next_id := 1


func _init(file_path := PATH) -> void:
	path = file_path


static func now() -> int:
	return int(Time.get_unix_time_from_system())


## Yerel saat farkı (saniye).
static func tz_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


## unix zamanını yerel "HH:MM" olarak yazar; bugün değilse başına gün ekler.
static func format_local(t: int, at := -1) -> String:
	var ref := now() if at < 0 else at
	var d := Time.get_datetime_dict_from_unix_time(t + tz_offset())
	var today := Time.get_datetime_dict_from_unix_time(ref + tz_offset())
	var hm := "%02d:%02d" % [d.hour, d.minute]
	if d.day == today.day and d.month == today.month and d.year == today.year:
		return hm
	var tomorrow := Time.get_datetime_dict_from_unix_time(ref + tz_offset() + 86400)
	if d.day == tomorrow.day and d.month == tomorrow.month:
		return Lang.t("yarın %s") % hm
	return "%d %s %s" % [d.day, Lang.t(TimeInfo.MONTHS[int(d.month) - 1]), hm]


## "HH:MM" yerel saatinin bir sonraki gelişini unix zamanı olarak verir (geçersizse -1).
static func next_local_time(hhmm: String, at := -1) -> int:
	var m := RegEx.create_from_string("^\\s*(\\d{1,2})[:.](\\d{2})\\s*$").search(hhmm)
	if m == null:
		return -1
	var h := int(m.get_string(1))
	var mi := int(m.get_string(2))
	if h > 23 or mi > 59:
		return -1
	var ref := now() if at < 0 else at
	var local := Time.get_datetime_dict_from_unix_time(ref + tz_offset())
	var delta := (h * 3600 + mi * 60) - (int(local.hour) * 3600 + int(local.minute) * 60 + int(local.second))
	if delta <= 0:
		delta += 86400
	return ref + delta


## Hatırlatıcı ekler. Başarılıysa {ok, id, due}, değilse {ok: false, error}.
func add(message: String, due: int) -> Dictionary:
	var text := message.strip_edges().left(120)
	if text.is_empty():
		return {"ok": false, "error": Lang.t("Hatırlatma mesajı boş.")}
	var t := now()
	if due <= t:
		return {"ok": false, "error": Lang.t("Hatırlatma zamanı gelecekte olmalı.")}
	if due - t > MAX_MINUTES * 60:
		return {"ok": false, "error": Lang.t("En fazla bir hafta sonrası için hatırlatıcı kurabilirim.")}
	if items.size() >= MAX_ITEMS:
		return {"ok": false, "error": Lang.t("Çok fazla hatırlatıcı var, önce birini iptal et.")}
	var item := {"id": _next_id, "due": due, "message": text}
	_next_id += 1
	items.append(item)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.due) < int(b.due))
	save()
	return {"ok": true, "id": item.id, "due": due}


func cancel(id: int) -> bool:
	for i in items.size():
		if int(items[i].id) == id:
			items.remove_at(i)
			save()
			return true
	return false


## Zamanı gelenleri listeden çıkarıp döndürür.
func pop_due(at := -1) -> Array[Dictionary]:
	var t := now() if at < 0 else at
	var due: Array[Dictionary] = []
	while not items.is_empty() and int(items[0].due) <= t:
		due.append(items.pop_front())
	if not due.is_empty():
		save()
	return due


func load_file() -> void:
	items.clear()
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_ARRAY:
		return
	for it in data:
		if typeof(it) == TYPE_DICTIONARY and it.has("due") and it.has("message"):
			items.append({"id": int(it.get("id", 0)), "due": int(it.due), "message": str(it.message)})
			_next_id = maxi(_next_id, int(it.get("id", 0)) + 1)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.due) < int(b.due))


func save() -> void:
	if items.is_empty() and not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(items))

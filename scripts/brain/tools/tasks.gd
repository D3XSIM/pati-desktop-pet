class_name TaskScheduler
extends RefCounted
## Tekrar eden görevler (rutinler): "her gün 09:00'da e-postalarımı kontrol et",
## "hafta içi 15:00'te su içmeyi hatırlat", "her 2 saatte bir esnememi söyle"...
## Dosya: user://tasks.json (Pati kapansa da kaybolmaz).
##
## Görev:
##   {id, title, action, params, schedule, enabled, last_run, next_run}
##   action:   remind (params.message) | check_email | draft_email (params.to/subject/body/prompt)
##             | ask (params.prompt: yapay zekâya sorulur, cevabı söylenir)
##   schedule: {kind: daily | weekdays | weekly | interval, time: "SS:DD", days: [0..6], every_minutes: n}
##             days: 0 = Pazar ... 6 = Cumartesi (Godot ile aynı)
## Pati kapalıyken kaçırılan bir görev, son 12 saat içindeyse açılışta bir kez çalıştırılır.

const PATH := "user://tasks.json"
const ACTIONS := ["remind", "check_email", "draft_email", "ask", "weather", "calendar"]
const ACTION_NAMES := {"remind": "Hatırlat", "check_email": "E-postaları kontrol et",
	"draft_email": "E-posta taslağı hazırla", "ask": "Yapay zekâya sor", "weather": "Hava durumunu söyle",
	"calendar": "Takvimimi söyle"}
const KINDS := ["daily", "weekdays", "weekly", "interval"]
const KIND_NAMES := {"daily": "Her gün", "weekdays": "Hafta içi her gün", "weekly": "Haftanın seçili günleri",
	"interval": "Belirli aralıklarla"}
const DAY_NAMES := ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
const DAY_SHORT := ["Paz", "Pzt", "Sal", "Çar", "Per", "Cum", "Cmt"]
const CATCH_UP_SECONDS := 12 * 3600
const MAX_TASKS := 40
const MIN_INTERVAL := 5            # dakika

var items: Array[Dictionary] = []
var path := PATH
var _next_id := 1


func _init(file_path := PATH) -> void:
	path = file_path


static func now() -> int:
	return int(Time.get_unix_time_from_system())


# --------------------------------------------------------------- Zamanlama

static func parse_time(hhmm: String) -> Vector2i:
	var m := RegEx.create_from_string("^\\s*(\\d{1,2})(?:[:.](\\d{2}))?\\s*$").search(hhmm)
	if m == null:
		return Vector2i(-1, -1)
	var h := int(m.get_string(1))
	var mi := int(m.get_string(2)) if not m.get_string(2).is_empty() else 0
	if h > 23 or mi > 59:
		return Vector2i(-1, -1)
	return Vector2i(h, mi)


## Görevin "after" anından sonraki ilk çalışma zamanı (unix). Geçersizse -1.
static func next_run_after(schedule: Dictionary, after: int) -> int:
	var kind := str(schedule.get("kind", "daily"))
	if kind == "interval":
		var every := maxi(int(schedule.get("every_minutes", 60)), MIN_INTERVAL)
		return after + every * 60
	var hm := parse_time(str(schedule.get("time", "")))
	if hm.x < 0:
		return -1
	var tz := Reminders.tz_offset()
	var local_after := after + tz
	var day_start := local_after - posmod(local_after, 86400)
	var days: Array = schedule.get("days", [])
	for d in 8:
		var cand := day_start + d * 86400 + hm.x * 3600 + hm.y * 60
		if cand <= local_after:
			continue
		var wd := int(Time.get_datetime_dict_from_unix_time(cand).weekday)
		if kind == "weekdays" and wd in [0, 6]:
			continue
		if kind == "weekly" and not (wd in days or float(wd) in days):
			continue
		return cand - tz
	return -1


## "Her gün 09:00", "Hafta içi 15:30", "Pzt, Çar 10:00", "Her 2 saatte bir"
static func describe_schedule(schedule: Dictionary) -> String:
	var kind := str(schedule.get("kind", "daily"))
	var t := str(schedule.get("time", ""))
	match kind:
		"daily":
			return Lang.t("Her gün %s") % t
		"weekdays":
			return Lang.t("Hafta içi %s") % t
		"weekly":
			var names: Array[String] = []
			var days: Array = schedule.get("days", [])
			for d in 7:
				if d in days or float(d) in days:
					names.append(Lang.t(DAY_SHORT[d]))
			return "%s %s" % [", ".join(names), t]
		"interval":
			var m := int(schedule.get("every_minutes", 60))
			if m % 60 == 0:
				return Lang.t("Her saat başı") if m == 60 else Lang.t("Her %d saatte bir") % (m / 60)
			return Lang.t("Her %d dakikada bir") % m
	return "?"


static func describe(task: Dictionary) -> String:
	var p: Dictionary = task.get("params", {})
	var what := str(task.get("title", ""))
	if what.is_empty():
		match str(task.action):
			"remind":
				what = Lang.t("Hatırlat: %s") % str(p.get("message", ""))
			"check_email":
				what = Lang.t("E-postaları kontrol et")
			"draft_email":
				what = Lang.t("E-posta taslağı: %s") % str(p.get("subject", p.get("to", "")))
			"ask":
				what = Lang.t("Sor: %s") % str(p.get("prompt", ""))
			"weather":
				what = Lang.t("Hava durumu") + (" (%s)" % p.city if not str(p.get("city", "")).is_empty() else "")
			"calendar":
				what = Lang.t("Takvim")
	return "%s — %s" % [describe_schedule(task.get("schedule", {})), what]


# --------------------------------------------------------------- Ekle / sil

## Görev ekler. Dönüş: {ok, task} ya da {ok: false, error}
func add(action: String, params: Dictionary, schedule: Dictionary, title := "", at := -1) -> Dictionary:
	if not action in ACTIONS:
		return {"ok": false, "error": Lang.t("Bilinmeyen görev türü: ") + action}
	if not str(schedule.get("kind", "")) in KINDS:
		return {"ok": false, "error": Lang.t("Tekrar türü anlaşılamadı (her gün, hafta içi, haftalık ya da aralıklı).")}
	if action == "remind" and str(params.get("message", "")).strip_edges().is_empty():
		return {"ok": false, "error": Lang.t("Neyi hatırlatayım?")}
	if action == "ask" and str(params.get("prompt", "")).strip_edges().is_empty():
		return {"ok": false, "error": Lang.t("Yapay zekâya ne sorayım?")}
	if str(schedule.kind) == "weekly" and (schedule.get("days", []) as Array).is_empty():
		return {"ok": false, "error": Lang.t("Haftanın hangi günleri?")}
	if items.size() >= MAX_TASKS:
		return {"ok": false, "error": Lang.t("Çok fazla görev var, önce birini sil.")}
	var t := now() if at < 0 else at
	var next := next_run_after(schedule, t)
	if next < 0:
		return {"ok": false, "error": Lang.t("Saati anlayamadım (ör. 09:00).")}
	var task := {"id": _next_id, "title": title.strip_edges().left(80), "action": action, "params": params,
		"schedule": schedule, "enabled": true, "last_run": 0, "next_run": next}
	_next_id += 1
	items.append(task)
	save()
	return {"ok": true, "task": task}


func update(id: int, changes: Dictionary) -> bool:
	for t in items:
		if int(t.id) == id:
			for k in changes:
				t[k] = changes[k]
			t.next_run = next_run_after(t.schedule, now())
			save()
			return true
	return false


func remove(id: int) -> bool:
	for i in items.size():
		if int(items[i].id) == id:
			items.remove_at(i)
			save()
			return true
	return false


func find(id: int) -> Dictionary:
	for t in items:
		if int(t.id) == id:
			return t
	return {}


## Zamanı gelen görevleri döndürür ve bir sonraki çalışma zamanlarını ayarlar.
## Pati kapalıyken kaçırılanlardan son 12 saattekiler bir kez çalışır, daha eskileri atlanır.
func pop_due(at := -1) -> Array[Dictionary]:
	var t := now() if at < 0 else at
	var due: Array[Dictionary] = []
	var changed := false
	for task in items:
		if not bool(task.get("enabled", true)) or int(task.next_run) <= 0 or int(task.next_run) > t:
			continue
		if t - int(task.next_run) <= CATCH_UP_SECONDS:
			due.append(task)
			task.last_run = t
		task.next_run = next_run_after(task.schedule, t)
		changed = true
	if changed:
		save()
	return due


# --------------------------------------------------------------- Dosya

func load_file() -> void:
	items.clear()
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_ARRAY:
		return
	for it in data:
		if typeof(it) != TYPE_DICTIONARY or not it.has("action") or not it.has("schedule"):
			continue
		var task: Dictionary = it
		task.id = int(task.get("id", 0))
		task.last_run = int(task.get("last_run", 0))
		task.next_run = int(task.get("next_run", 0))
		if task.next_run <= 0:
			task.next_run = next_run_after(task.schedule, now())
		items.append(task)
		_next_id = maxi(_next_id, task.id + 1)


func save() -> void:
	if items.is_empty() and not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(items, "\t"))

class_name DayLog
extends RefCounted
## Günün özeti için gün gün sayaçlar: kaç kez sohbet ettiniz, top oynadınız, kaç odak turu
## bitti, hatırlatıcılar, ve ekranda en çok ne yaptın (müzik, okuma, kod, video).
## Dosya: user://daylog.json (son 14 gün). Yalnızca sayılar tutulur; pencere adı vs. yok.

const PATH := "user://daylog.json"
const KEEP_DAYS := 14
const ACTIVITY_TR := {"music": "müzik dinledin", "reading": "okudun", "coding": "kod yazdın", "video": "video izledin"}  # i18n-skip (İngilizcede ACTIVITY_EN kullanılır)
const ACTIVITY_EN := {"music": "you listened to music for %s", "reading": "you read for %s",
	"coding": "you wrote code for %s", "video": "you watched videos for %s"}

var days := {}      # "2026-11-30" → {counters: {...}, activity: {music: saniye, ...}, summarized: bool}
var path := PATH


func _init(file_path := PATH) -> void:
	path = file_path


static func today() -> String:
	return Time.get_date_string_from_system()


func _day(date: String) -> Dictionary:
	if not days.has(date):
		days[date] = {"counters": {}, "activity": {}, "summarized": false}
		_trim()
	return days[date]


func record(event: String, date := "") -> void:
	var d := _day(date if not date.is_empty() else today())
	d.counters[event] = int(d.counters.get(event, 0)) + 1


func add_activity(kind: String, seconds: float, date := "") -> void:
	if not ACTIVITY_TR.has(kind):
		return
	var d := _day(date if not date.is_empty() else today())
	d.activity[kind] = float(d.activity.get(kind, 0.0)) + seconds


func was_summarized(date := "") -> bool:
	return bool(_day(date if not date.is_empty() else today()).get("summarized", false))


func mark_summarized(date := "") -> void:
	_day(date if not date.is_empty() else today()).summarized = true
	save()


## "2 saat 10 dakika", "40 dakika"
static func duration_text(seconds: float) -> String:
	var m := int(seconds / 60.0)
	if m < 60:
		return Lang.t("%d dakika") % m
	if m % 60 == 0:
		return Lang.t("%d saat") % (m / 60)
	return Lang.t("%d saat %d dakika") % [m / 60, m % 60]


## Modelsiz, kısa Türkçe gün özeti. Hiçbir şey olmadıysa "".
func summary(date := "") -> String:
	var d := _day(date if not date.is_empty() else today())
	var c: Dictionary = d.counters
	var parts: Array[String] = []
	var chats := int(c.get("chat", 0))
	if chats > 0:
		parts.append(Lang.t("%d kez sohbet ettik") % chats)
	var fetches := int(c.get("fetched", 0))
	if fetches > 0:
		parts.append(Lang.t("%d kez top getirdim") % fetches)
	var pets := int(c.get("petted", 0)) + int(c.get("rubbed", 0))
	if pets > 0:
		parts.append(Lang.t("beni %d kez sevdin") % pets)
	var focus := int(c.get("focus_done", 0))
	if focus > 0:
		parts.append(Lang.t("%d odak turu bitirdin") % focus)
	var reminders := int(c.get("reminder", 0)) + int(c.get("task_done", 0))
	if reminders > 0:
		parts.append(Lang.t("%d hatırlatma ve görev yaptım") % reminders)
	var acts: Array = []
	for k: String in d.activity:
		if float(d.activity[k]) >= 300.0:          # 5 dakikadan kısa olanları sayma
			acts.append([k, float(d.activity[k])])
	acts.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var act_text: Array[String] = []
	for a in acts.slice(0, 3):
		if Lang.is_en():
			act_text.append(str(ACTIVITY_EN[a[0]]) % duration_text(a[1]))
		else:
			act_text.append("%s %s" % [duration_text(a[1]), ACTIVITY_TR[a[0]]])
	if parts.is_empty() and act_text.is_empty():
		return ""
	var text := ""
	if not parts.is_empty():
		text = Lang.t("Bugün %s.") % _join(parts)
	if not act_text.is_empty():
		var acts_joined := _join(act_text)
		if text.is_empty():
			text = Lang.t("Bugün %s.") % acts_joined
		else:
			if Lang.is_en():
				acts_joined = acts_joined.left(1).to_upper() + acts_joined.substr(1)
			text += " " + acts_joined + "."
	return text.strip_edges()


static func _join(items: Array[String]) -> String:
	if items.size() <= 1:
		return "".join(items)
	return ", ".join(items.slice(0, items.size() - 1)) + Lang.t(" ve ") + items[items.size() - 1]


func _trim() -> void:
	var keys := days.keys()
	keys.sort()
	while keys.size() > KEEP_DAYS:
		days.erase(keys.pop_front())


func load_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) == TYPE_DICTIONARY:
		days = data


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(days))

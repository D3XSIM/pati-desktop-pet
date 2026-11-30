class_name TaskParser
extends RefCounted
## Türkçe cümleden tekrar eden görev çıkarır (yapay zekâ gerekmez):
##   "her gün 9'da maillerimi kontrol et"          → check_email, her gün 09:00
##   "hafta içi her gün 15:30'da su içmeyi hatırlat" → remind "Su iç", hafta içi 15:30
##   "her pazartesi ve perşembe 10'da Ayşe'ye rapor maili yaz" → draft_email, Pzt+Per 10:00
##   "2 saatte bir gözlerimi dinlendirmemi hatırlat" → remind, her 120 dk
##   "her sabah bana günün sözünü söyle"           → ask, her gün 09:00
## Tekrar sözcüğü yoksa (ör. "10 dakika sonra hatırlat") görev değildir: boş sözlük döner.

const DAY_WORDS := {
	"pazar": 0, "pazartesi": 1, "salı": 2, "sali": 2, "çarşamba": 3, "carsamba": 3, "perşembe": 4,
	"persembe": 4, "cuma": 5, "cumartesi": 6,
}
const PART_OF_DAY := {"sabah": 9, "öğle": 12, "öğlen": 12, "akşam": 19, "gece": 22}
## Godot'nun düzenli ifadelerinde  Türkçe harfleri (ı, ş, ğ...) harf saymıyor; yerine bu kullanılır.
const UB := "(?:(?<![\\p{L}\\p{N}])(?=[\\p{L}\\p{N}])|(?<=[\\p{L}\\p{N}])(?![\\p{L}\\p{N}]))"


static func _re(pattern: String) -> RegEx:
	return RegEx.create_from_string(pattern.replace("\\b", UB))


## Cümle tekrar eden bir görev mi anlatıyor?
static func is_task_request(text: String) -> bool:
	var t := _norm(text)
	return _re(
		"(\\bher\\s+(gün|sabah|akşam|gece|öğle|hafta|saat|pazar|salı|çarşamba|perşembe|cuma|\\d+)|hergün|günlük|hafta\\s*içi|hafta\\s*sonları|iş\\s+günleri|saat\\s+başı|\\d+\\s*(saat|dakika|dk)(te|ta|de|da)\\s+bir|(pazartesi|salı|çarşamba|perşembe|cuma|cumartesi|pazar)ları|\\brutin)"
	).search(t) != null


static func parse(text: String) -> Dictionary:
	if not is_task_request(text):
		return {}
	var t := _norm(text)
	var schedule := _schedule(t)
	if schedule.is_empty():
		return {}
	var action := _action(text)
	var params := {}
	match action:
		"remind":
			params.message = _reminder_text(text)
			if str(params.message).is_empty():
				return {}
		"draft_email":
			var addr := _re("[^@\\s<>,;\"]+@[^@\\s<>,;\"]+\\.[A-Za-z]{2,}").search(text)
			params.to = addr.get_string() if addr else ""
			params.prompt = _strip_schedule(text)
		"ask":
			params.prompt = _strip_schedule(text)
		"weather":
			var m := _re("([A-ZÇĞİÖŞÜ][a-zçğıöşü]{2,})'?(?:da|de|ta|te|nın|nin|un|ün)(?![a-zçğıöşü])").search(text)
			if m and not m.get_string(1) in ["Her", "Hafta", "Bugün", "Yarın"]:
				params.city = m.get_string(1)
	return {"action": action, "params": params, "schedule": schedule}


static func _norm(text: String) -> String:
	return text.replace("I", "ı").replace("İ", "i").to_lower().replace("’", "'")


static func _action(text: String) -> String:
	if PetTools.is_weather_request(text) and not _re("(?i)(hat[ıi]rlat)").search(text):
		return "weather"
	if PetTools.is_calendar_request(text) and not _re("(?i)(hat[ıi]rlat)").search(text):
		return "calendar"
	if PetTools.is_email_request(text):
		if _re(PetTools.EMAIL_SEND_PATTERN).search(text):
			return "draft_email"
		return "check_email"
	if _re("(?i)(hat[ıi]rlat|haber ver|uyar)").search(text):
		return "remind"
	return "ask"


## Zamanlamayı bulur: {kind, time, days, every_minutes} ya da {}.
static func _schedule(t: String) -> Dictionary:
	# Aralık: "her saat", "saat başı", "2 saatte bir", "her 30 dakikada bir"
	var iv := _re("(\\d+)\\s*(saat|dakika|dk)(?:te|ta|de|da)\\s+bir").search(t)
	if iv:
		var n := int(iv.get_string(1))
		return {"kind": "interval", "every_minutes": n * 60 if iv.get_string(2) == "saat" else n}
	if _re("(her\\s+saat(\\s+başı)?|saat\\s+başı|saatte\\s+bir)").search(t):
		return {"kind": "interval", "every_minutes": 60}
	var time := _time(t)
	# Günler
	var days: Array[int] = []
	for word: String in DAY_WORDS:
		if _re("\\b%s(ları|leri|ı|i|ya|ye)?\\b" % word).search(t):
			var d: int = DAY_WORDS[word]
			if not d in days:
				days.append(d)
	if "hafta sonları" in t or "haftasonları" in t:
		days = [6, 0]
	# "pazartesi" "pazar" ile de eşleşir; pazartesi varsa yalnız "pazar"ı ayrıca ara
	if 1 in days and 0 in days and not _re("\\bpazar(ları|ı|a)?\\b").search(t):
		days.erase(0)
	if "hafta içi" in t or "haftaiçi" in t or "iş günleri" in t:
		return {"kind": "weekdays", "time": time}
	if not days.is_empty():
		days.sort()
		return {"kind": "weekly", "time": time, "days": days}
	return {"kind": "daily", "time": time}


## Saat: "9'da", "09:30'da", "saat 15'te", "akşam 7'de" (→ 19:00), "sabah" (→ 09:00). Yoksa 09:00.
static func _time(t: String) -> String:
	var h := -1
	var m := 0
	var hm := _re("\\b(\\d{1,2})[:.](\\d{2})\\b").search(t)
	if hm:
		h = int(hm.get_string(1))
		m = int(hm.get_string(2))
	else:
		var hs := _re("(?:saat\\s+(\\d{1,2})\\b|\\b(\\d{1,2})\\s*'?\\s*(?:da|de|ta|te)\\b)").search(t)
		if hs:
			h = int(hs.get_string(1) if not hs.get_string(1).is_empty() else hs.get_string(2))
	var part := -1
	for word: String in PART_OF_DAY:
		if _re("\\b%s\\b" % word).search(t):
			part = PART_OF_DAY[word]
	if h < 0:
		h = part if part >= 0 else 9
	elif h < 12 and part >= 12 and part != 12:
		h += 12          # "akşam 7" → 19
	elif h < 7 and part < 0 and "öğleden sonra" in t:
		h += 12
	return "%02d:%02d" % [clampi(h, 0, 23), clampi(m, 0, 59)]


## Zamanlama sözcüklerini atar: "her sabah bana günün sözünü söyle" → "bana günün sözünü söyle"
static func _strip_schedule(text: String) -> String:
	var t := " " + text + " "
	var patterns := [
		"(?i)\\bher\\s+(gün|sabah|akşam|gece|öğlen?|hafta|saat\\s+başı|saat)\\b",
		"(?i)\\bhafta\\s*içi( her gün)?\\b", "(?i)\\bhafta\\s*sonları\\b", "(?i)\\biş\\s+günleri\\b",
		"(?i)\\b(her\\s+)?(pazartesi|salı|çarşamba|perşembe|cuma|cumartesi|pazar)(ları|leri)?\\b",
		"(?i)\\b(sabah|akşam|gece|öğlen?|öğleden sonra)\\b",
		"(?i)\\b(saat\\s+)?\\d{1,2}([:.]\\d{2})?\\s*'?\\s*(da|de|ta|te)\\b", "(?i)\\bsaat\\s+\\d{1,2}([:.]\\d{2})?\\b",
		"(?i)\\b\\d+\\s*(saat|dakika|dk)(te|ta|de|da)\\s+bir\\b", "(?i)\\bher\\b", "(?i)\\bve\\b(?=\\s*$)",
		"(?i)\\bgünlük\\b", "(?i)\\b(kuki|nane|pati)\\b",
	]
	for p: String in patterns:
		t = _re(p).sub(t, " ", true)
	t = _re("^[\\s,]+|[\\s,]+$").sub(t, "", true)
	return " ".join(t.split(" ", false))


## Hatırlatılacak şey: "her gün 15'te su içmeyi hatırlat" → "Su iç"
static func _reminder_text(text: String) -> String:
	var s := _strip_schedule(text)
	s = _re("(?i)\\s*(bana\\s+)?(hat[ıi]rlat\\S*|haber ver\\S*|uyar\\S*)\\s*$").sub(s, "", false)
	s = _re("(?i)^bana\\s+").sub(s, "", false).strip_edges()
	if s.length() > 4:
		s = _re("(?i)(mem[ıi]|mam[ıi]|men[ıi]|man[ıi]|mey[ıi]|may[ıi]|y[ıi]|[ıi])$").sub(s, "", false)
	return (s.left(1).to_upper() + s.substr(1)).strip_edges()

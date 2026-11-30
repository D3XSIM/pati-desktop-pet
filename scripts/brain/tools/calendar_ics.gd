class_name CalendarIcs
extends RefCounted
## Takvim okuma: özel iCal (.ics) adresi.
## Google Takvim → Ayarlar → takvimin adı → "iCal biçimindeki gizli adres".
##
## Yalnızca okunur; takvime hiçbir şey yazılmaz. Gizli adres bir paroladır: hata
## mesajlarına ya da günlüklere yazılmaz.
##
## Saatler UTC unix saniyesi olarak tutulur. "…Z" ile biten saatler UTC'dir; TZID'li ve
## bölgesiz (floating) saatler bilgisayarın yerel saati sayılır. Tüm gün etkinlikleri
## yerel gece yarısında başlar, bitiş günü dahil değildir (iCal kuralı).
## Tekrar kuralları: FREQ=DAILY/WEEKLY/MONTHLY/YEARLY, INTERVAL, COUNT, UNTIL, BYDAY
## (haftalıkta gün listesi, aylıkta "2TU" / "-1FR" gibi sıra), EXDATE ve RECURRENCE-ID.

const USER_AGENT := "PatiDesktopPet (open-source desktop pet; Godot)"
const TIMEOUT := 15.0
const DAY := 86400
const MAX_PERIODS := 20000          # bozuk kurallara karşı sınır
const WEEKDAYS := {"SU": 0, "MO": 1, "TU": 2, "WE": 3, "TH": 4, "FR": 5, "SA": 6}
const UTC_ZONES := ["UTC", "ETC/UTC", "GMT", "ETC/GMT", "Z"]


## .ics metnini etkinlik listesine çevirir.
## Her etkinlik: {summary, location, description, uid, status, start, end, all_day,
##                rrule ({freq, interval, count, until, byday} ya da boş), exdates, recurrence_id}
static func parse(ics_text: String) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var ev: Dictionary = {}
	var in_event := false
	var nested := 0          # VEVENT içindeki VALARM gibi alt bileşenler
	for line in _unfold(ics_text):
		var prop := _split_property(line)
		if prop.is_empty():
			continue
		var name: String = prop.name
		var value: String = prop.value
		var params: Dictionary = prop.params
		if name == "BEGIN":
			if in_event:
				nested += 1
			elif value.strip_edges().to_upper() == "VEVENT":
				in_event = true
				nested = 0
				ev = _new_event()
			continue
		if name == "END":
			if in_event and nested > 0:
				nested -= 1
			elif in_event and value.strip_edges().to_upper() == "VEVENT":
				in_event = false
				if _finish_event(ev):
					events.append(ev)
			continue
		if not in_event or nested > 0:
			continue
		match name:
			"SUMMARY":
				ev.summary = _unescape(value).strip_edges()
			"LOCATION":
				ev.location = _unescape(value).strip_edges()
			"DESCRIPTION":
				ev.description = _unescape(value).strip_edges()
			"UID":
				ev.uid = value.strip_edges()
			"STATUS":
				ev.status = value.strip_edges().to_upper()
			"DTSTART":
				var dt := _parse_dt(value, params)
				if dt.ok:
					ev.start = dt.unix
					ev.all_day = dt.all_day
					ev._has_start = true
			"DTEND":
				var dt := _parse_dt(value, params)
				if dt.ok:
					ev.end = dt.unix
					ev._has_end = true
			"DURATION":
				ev._duration = _parse_duration(value)
			"RRULE":
				ev.rrule = _parse_rrule(value)
			"EXDATE":
				for part in value.split(",", false):
					var dt := _parse_dt(part, params)
					if dt.ok:
						(ev.exdates as Array).append(dt.unix)
			"RECURRENCE-ID":
				var dt := _parse_dt(value, params)
				if dt.ok:
					ev.recurrence_id = dt.unix
	return events


## [from, to) aralığına düşen (ya da o aralıkta süren) etkinlik tekrarları, başlangıca göre sıralı.
## Her biri: {summary, location, start, end, all_day}
static func occurrences(events: Array, from: int, to: int) -> Array[Dictionary]:
	# Tekrarlı bir etkinliğin tek bir günü değiştirildiyse (RECURRENCE-ID), aslı o gün gösterilmez.
	var replaced := {}
	for ev in events:
		if int(ev.get("recurrence_id", 0)) != 0 and not str(ev.get("uid", "")).is_empty():
			if not replaced.has(ev.uid):
				replaced[ev.uid] = []
			(replaced[ev.uid] as Array).append(int(ev.recurrence_id))
	var out: Array[Dictionary] = []
	for ev in events:
		if str(ev.get("status", "")) == "CANCELLED":
			continue
		var start := int(ev.get("start", 0))
		var dur := maxi(0, int(ev.get("end", start)) - start)
		var skip: Array = ev.get("exdates", [])
		var is_master: bool = not (ev.get("rrule", {}) as Dictionary).is_empty() and int(ev.get("recurrence_id", 0)) == 0
		var moved: Array = replaced.get(str(ev.get("uid", "")), []) if is_master else []
		for s in _starts(ev, to):
			if s in skip or s in moved:
				continue
			if s + maxi(dur, 1) <= from:
				continue
			out.append({"summary": str(ev.get("summary", "")), "location": str(ev.get("location", "")),
				"start": s, "end": s + dur, "all_day": bool(ev.get("all_day", false))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.start != b.start:
			return a.start < b.start
		return str(a.summary) < str(b.summary))
	return out


## webcal:// adreslerini https:// yapar.
static func normalize_url(url: String) -> String:
	var u := url.strip_edges()
	var low := u.to_lower()
	if low.begins_with("webcals://"):
		return "https://" + u.substr(10)
	if low.begins_with("webcal://"):
		return "https://" + u.substr(9)
	return u


## Takvimi indirir. Dönüş: {ok, events} ya da {ok: false, error}
static func fetch(brain: Node, url: String) -> Dictionary:
	var u := normalize_url(url)
	if u.is_empty():
		return {"ok": false, "error": Lang.t("Takvim adresi girilmemiş.")}
	if not (u.to_lower().begins_with("https://") or u.to_lower().begins_with("http://")):
		return {"ok": false, "error": Lang.t("Takvim adresi https:// ya da webcal:// ile başlamalı.")}
	var headers := PackedStringArray(["Accept: text/calendar, */*", "User-Agent: " + USER_AGENT])
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, u, headers, null, TIMEOUT)
	if not res.ok:
		var code := int(res.get("code", 0))
		if code == 401 or code == 403 or code == 404:
			return {"ok": false, "error": Lang.t("Takvim adresi geçersiz ya da gizli adres değişmiş (HTTP %d).") % code}
		if code != 0:
			return {"ok": false, "error": Lang.t("Takvim indirilemedi (HTTP %d).") % code}
		return {"ok": false, "error": Lang.t("Takvim indirilemedi (%s).") % str(res.get("error", ""))}
	var text := str(res.get("text", ""))
	if not "BEGIN:VCALENDAR" in text.to_upper():
		return {"ok": false, "error": Lang.t("Bu adres bir iCal (.ics) takvimi döndürmedi.")}
	return {"ok": true, "events": parse(text)}


## İndirir ve önümüzdeki günlerin özetini çıkarır (days=2: bugün ve yarın).
## Dönüş: {ok, summary, occurrences} ya da {ok: false, error}
static func get_upcoming(brain: Node, url: String, days := 2, now := -1) -> Dictionary:
	var t := int(Time.get_unix_time_from_system()) if now < 0 else now
	var res := await fetch(brain, url)
	if not res.ok:
		return res
	var occ := occurrences(res.events, t, _local_day_start(t) + maxi(1, days) * DAY)
	return {"ok": true, "summary": describe_upcoming(occ, t), "occurrences": occ}


## "Bugün 14:00 Toplantı (Ofis), yarın 09:30 Diş hekimi."
static func describe_upcoming(occ: Array, now: int, max_items := 5) -> String:
	var items: Array = occ.filter(func(o: Dictionary) -> bool: return int(o.end) > now or int(o.start) >= now)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.start) < int(b.start))
	if items.is_empty():
		return Lang.t("Yaklaşan etkinlik yok.")
	var today := _local_day_index(now)
	var parts: Array[String] = []
	var last_label := ""
	for i in mini(items.size(), max_items):
		var o: Dictionary = items[i]
		var start := int(o.start)
		var title := str(o.get("summary", "")).strip_edges()
		var text := (Lang.t("tüm gün") + " " if bool(o.get("all_day", false)) else _hhmm(start) + " ") + \
			(title if not title.is_empty() else Lang.t("adsız etkinlik"))
		var loc := str(o.get("location", "")).strip_edges()
		if not loc.is_empty():
			text += " (%s)" % loc
		var label := _day_label(_local_day_index(start) - today, start)
		if label != last_label:
			text = label + " " + text
			last_label = label
		parts.append(text)
	var s := ", ".join(parts)
	return s.left(1).to_upper() + s.substr(1) + "."


## Yerel tarih/saati unix zamanına çevirir.
static func local_to_unix(year: int, month: int, day: int, hour := 0, minute := 0, second := 0) -> int:
	return _naive(year, month, day, hour, minute, second) - Reminders.tz_offset()


# ---------------------------------------------------------------- ayrıştırma

static func _new_event() -> Dictionary:
	return {"summary": "", "location": "", "description": "", "uid": "", "status": "",
		"start": 0, "end": 0, "all_day": false, "rrule": {}, "exdates": [], "recurrence_id": 0,
		"_has_start": false, "_has_end": false, "_duration": -1}


static func _finish_event(ev: Dictionary) -> bool:
	var ok: bool = ev._has_start
	if ok and not ev._has_end:
		var dur := int(ev._duration)
		if dur >= 0:
			ev.end = int(ev.start) + dur
		elif ev.all_day:
			ev.end = int(ev.start) + DAY
		else:
			ev.end = ev.start
	ev.erase("_has_start")
	ev.erase("_has_end")
	ev.erase("_duration")
	return ok


## Katlanmış satırları birleştirir (boşluk ya da sekmeyle başlayan satır öncekinin devamıdır).
static func _unfold(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in text.trim_prefix("﻿").replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		if (raw.begins_with(" ") or raw.begins_with("\t")) and not out.is_empty():
			out[out.size() - 1] = out[out.size() - 1] + raw.substr(1)
		elif not raw.strip_edges().is_empty():
			out.append(raw)
	return out


## "DTSTART;TZID=Europe/Istanbul:20261201T140000" → {name, params, value}
static func _split_property(line: String) -> Dictionary:
	var colon := -1
	var quoted := false
	for i in line.length():
		var c := line[i]
		if c == "\"":
			quoted = not quoted
		elif c == ":" and not quoted:
			colon = i
			break
	if colon <= 0:
		return {}
	var head := line.left(colon).split(";")
	var params := {}
	for i in range(1, head.size()):
		var eq := head[i].find("=")
		if eq > 0:
			params[head[i].left(eq).strip_edges().to_upper()] = head[i].substr(eq + 1).trim_prefix("\"").trim_suffix("\"")
	return {"name": head[0].strip_edges().to_upper(), "params": params, "value": line.substr(colon + 1)}


## iCal metin kaçışları: \n \N \, \; \\
static func _unescape(s: String) -> String:
	var out := ""
	var i := 0
	while i < s.length():
		var c := s[i]
		if c == "\\" and i + 1 < s.length():
			var n := s[i + 1]
			out += "\n" if n == "n" or n == "N" else n
			i += 2
		else:
			out += c
			i += 1
	return out


## Tarih/saat değeri → {ok, unix, all_day}
static func _parse_dt(value: String, params: Dictionary) -> Dictionary:
	var m := RegEx.create_from_string("^(\\d{4})(\\d{2})(\\d{2})(?:T(\\d{2})(\\d{2})(\\d{2})?(Z)?)?$").search(value.strip_edges())
	if m == null:
		return {"ok": false}
	var all_day := m.get_string(4).is_empty()
	var unix := _naive(m.get_string(1).to_int(), m.get_string(2).to_int(), m.get_string(3).to_int(),
		m.get_string(4).to_int(), m.get_string(5).to_int(), m.get_string(6).to_int())
	var utc: bool = m.get_string(7) == "Z" or str(params.get("TZID", "")).to_upper() in UTC_ZONES
	if not utc:
		unix -= Reminders.tz_offset()
	return {"ok": true, "unix": unix, "all_day": all_day}


## "PT1H30M", "P1D", "P1W" → saniye (geçersizse -1)
static func _parse_duration(value: String) -> int:
	var m := RegEx.create_from_string("^([+-])?P(?:(\\d+)W)?(?:(\\d+)D)?(?:T(?:(\\d+)H)?(?:(\\d+)M)?(?:(\\d+)S)?)?$").search(value.strip_edges())
	if m == null:
		return -1
	var secs := m.get_string(2).to_int() * 7 * DAY + m.get_string(3).to_int() * DAY \
		+ m.get_string(4).to_int() * 3600 + m.get_string(5).to_int() * 60 + m.get_string(6).to_int()
	return -1 if m.get_string(1) == "-" else secs


static func _parse_rrule(value: String) -> Dictionary:
	var r := {"freq": "", "interval": 1, "count": 0, "until": 0, "byday": []}
	for part in value.strip_edges().split(";", false):
		var eq := part.find("=")
		if eq <= 0:
			continue
		var v := part.substr(eq + 1).strip_edges()
		match part.left(eq).strip_edges().to_upper():
			"FREQ":
				r.freq = v.to_upper()
			"INTERVAL":
				r.interval = maxi(1, v.to_int())
			"COUNT":
				r.count = maxi(0, v.to_int())
			"UNTIL":
				var dt := _parse_dt(v, {})
				if dt.ok:
					r.until = int(dt.unix) + (DAY - 1 if dt.all_day else 0)
			"BYDAY":
				r.byday = Array(v.to_upper().split(",", false))
	if not str(r.freq) in ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"]:
		return {}
	return r


# ---------------------------------------------------------------- tekrarlar

## Etkinliğin `to` öncesindeki tüm başlangıçları (COUNT/UNTIL uygulanmış, EXDATE uygulanmamış).
## Hesap yerel duvar saatinde yapılır ki "her salı 14:00" hep 14:00 kalsın.
static func _starts(ev: Dictionary, to: int) -> Array[int]:
	var start := int(ev.get("start", 0))
	var rule: Dictionary = ev.get("rrule", {})
	var out: Array[int] = []
	if rule.is_empty():
		if start < to:
			out.append(start)
		return out
	var off := Reminders.tz_offset()
	var naive := start + off
	var tod := posmod(naive, DAY)
	var d0 := Time.get_datetime_dict_from_unix_time(naive - tod)
	var interval := int(rule.interval)
	var count := int(rule.count)
	var until := int(rule.until)
	var emitted := 0
	for p in MAX_PERIODS:
		var per := _period(rule, naive - tod, tod, d0, p * interval)
		if int(per.base) - off >= to:
			break
		for c in per.cands:
			if int(c) < naive:
				continue
			var u := int(c) - off
			if (until > 0 and u > until) or u >= to:
				return out
			emitted += 1
			if count > 0 and emitted > count:
				return out
			out.append(u)
	return out


## k'ıncı dönemin (gün/hafta/ay/yıl) yerel aday başlangıçları. {base, cands}
static func _period(rule: Dictionary, day0: int, tod: int, d0: Dictionary, k: int) -> Dictionary:
	var y := int(d0.year)
	var mo := int(d0.month)
	var d := int(d0.day)
	var byday: Array = rule.byday
	var cands: Array[int] = []
	match str(rule.freq):
		"DAILY":
			var base := day0 + k * DAY
			cands.append(base + tod)
			return {"base": base, "cands": cands}
		"WEEKLY":
			var monday := day0 - ((int(d0.weekday) + 6) % 7) * DAY + k * 7 * DAY
			var offs: Array[int] = []
			for code in byday:
				var spec := _byday_spec(str(code))
				if spec.wd >= 0 and not ((int(spec.wd) + 6) % 7) in offs:
					offs.append((int(spec.wd) + 6) % 7)
			if offs.is_empty():
				offs.append((int(d0.weekday) + 6) % 7)
			offs.sort()
			for o in offs:
				cands.append(monday + o * DAY + tod)
			return {"base": monday, "cands": cands}
		"MONTHLY":
			var total := (mo - 1) + k
			var yy := y + floori(total / 12.0)
			var mm := total % 12 + 1
			var dates: Array[int] = []
			if byday.is_empty():
				if d <= _days_in_month(yy, mm):
					dates.append(d)
			else:
				for code in byday:
					var spec := _byday_spec(str(code))
					if spec.wd >= 0:
						for dd in _month_weekdays(yy, mm, int(spec.wd), int(spec.n)):
							if not dd in dates:
								dates.append(dd)
			dates.sort()
			for dd in dates:
				cands.append(_naive(yy, mm, dd) + tod)
			return {"base": _naive(yy, mm, 1), "cands": cands}
		"YEARLY":
			var yy := y + k
			if d <= _days_in_month(yy, mo):
				cands.append(_naive(yy, mo, d) + tod)
			return {"base": _naive(yy, 1, 1), "cands": cands}
	return {"base": day0, "cands": cands}


## "MO" → {n: 0, wd: 1}; "2TU" → {n: 2, wd: 2}; "-1FR" → {n: -1, wd: 5}
static func _byday_spec(code: String) -> Dictionary:
	var m := RegEx.create_from_string("^([+-]?\\d{1,2})?(SU|MO|TU|WE|TH|FR|SA)$").search(code.strip_edges())
	if m == null:
		return {"n": 0, "wd": -1}
	return {"n": m.get_string(1).to_int(), "wd": int(WEEKDAYS[m.get_string(2)])}


## Ayın verilen haftanın günlerine düşen günleri; n ≠ 0 ise yalnızca n'inci (eksi: sondan).
static func _month_weekdays(y: int, m: int, wd: int, n: int) -> Array[int]:
	var days := _days_in_month(y, m)
	var first_wd := int(Time.get_datetime_dict_from_unix_time(_naive(y, m, 1)).weekday)
	var all: Array[int] = []
	var dd := (wd - first_wd + 7) % 7 + 1
	while dd <= days:
		all.append(dd)
		dd += 7
	if n == 0:
		return all
	var out: Array[int] = []
	var idx := n - 1 if n > 0 else all.size() + n
	if idx >= 0 and idx < all.size():
		out.append(all[idx])
	return out


static func _days_in_month(y: int, m: int) -> int:
	if m == 2:
		return 29 if (y % 4 == 0 and y % 100 != 0) or y % 400 == 0 else 28
	return 30 if m in [4, 6, 9, 11] else 31


## Yerel duvar saatinin "UTC sayılmış" unix karşılığı (saat dilimi farkı eklenmeden).
static func _naive(y: int, m: int, d: int, h := 0, mi := 0, s := 0) -> int:
	return Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": h, "minute": mi, "second": s})


# ---------------------------------------------------------------- yazım

static func _local_day_index(unix: int) -> int:
	return floori((unix + Reminders.tz_offset()) / float(DAY))


static func _local_day_start(unix: int) -> int:
	return _local_day_index(unix) * DAY - Reminders.tz_offset()


static func _hhmm(unix: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(unix + Reminders.tz_offset())
	return "%02d:%02d" % [d.hour, d.minute]


static func _day_label(diff: int, unix: int) -> String:
	if diff <= 0:
		return Lang.t("bugün")
	if diff == 1:
		return Lang.t("yarın")
	var d := Time.get_datetime_dict_from_unix_time(unix + Reminders.tz_offset())
	var month := Lang.t(TimeInfo.MONTHS[int(d.month) - 1])
	var day := Lang.t(TimeInfo.DAYS[int(d.weekday)])
	if Lang.is_en():
		return "%s %d %s" % [day, d.day, month]   # "Monday 30 November"
	return "%d %s %s" % [d.day, month, day]

extends TestCase
## iCal (.ics) takvim okuma. Gerçek internete çıkılmaz: indirme testi sahte sunucudan yapılır.

const MOCK_ROOT := "http://127.0.0.1:8765"
const DAY := 86400

## Google Takvim'in "gizli iCal adresi" çıktısına benzer örnek.
const SAMPLE := [
	"BEGIN:VCALENDAR",
	"PRODID:-//Google Inc//Google Calendar 70.9054//EN",
	"VERSION:2.0",
	"CALSCALE:GREGORIAN",
	"METHOD:PUBLISH",
	"X-WR-CALNAME:Pati Test",
	"X-WR-TIMEZONE:Europe/Istanbul",
	"BEGIN:VTIMEZONE",
	"TZID:Europe/Istanbul",
	"BEGIN:STANDARD",
	"TZOFFSETFROM:+0300",
	"TZOFFSETTO:+0300",
	"TZNAME:+03",
	"DTSTART:19700101T000000",
	"END:STANDARD",
	"END:VTIMEZONE",
	# Haftalık, salı ve perşembe; 8 Aralık iptal (EXDATE), 10 Aralık 16:00'ya alınmış (RECURRENCE-ID).
	"BEGIN:VEVENT",
	"DTSTART;TZID=Europe/Istanbul:20261201T140000",
	"DTEND;TZID=Europe/Istanbul:20261201T150000",
	"RRULE:FREQ=WEEKLY;WKST=MO;COUNT=6;BYDAY=TU,TH",
	"EXDATE;TZID=Europe/Istanbul:20261208T140000",
	"DTSTAMP:20261130T090000Z",
	"UID:haftalik-1@google.com",
	"CREATED:20261120T080000Z",
	"DESCRIPTION:Gündem:\\n- Sprint\\n- Demo",
	"LOCATION:Ofis\\, 3. kat",
	"SEQUENCE:0",
	"STATUS:CONFIRMED",
	"SUMMARY:Ekip toplantısı",
	"TRANSP:OPAQUE",
	"BEGIN:VALARM",
	"ACTION:DISPLAY",
	"DESCRIPTION:This is an event reminder",
	"TRIGGER:-P0DT0H10M0S",
	"END:VALARM",
	"END:VEVENT",
	"BEGIN:VEVENT",
	"DTSTART;TZID=Europe/Istanbul:20261210T160000",
	"DTEND;TZID=Europe/Istanbul:20261210T170000",
	"RECURRENCE-ID;TZID=Europe/Istanbul:20261210T140000",
	"UID:haftalik-1@google.com",
	"SUMMARY:Ekip toplantısı",
	"LOCATION:Ofis\\, 3. kat",
	"END:VEVENT",
	# Tüm gün, her yıl.
	"BEGIN:VEVENT",
	"DTSTART;VALUE=DATE:20261203",
	"DTEND;VALUE=DATE:20261204",
	"RRULE:FREQ=YEARLY",
	"UID:dogumgunu@google.com",
	"SUMMARY:Annemin doğum günü",
	"END:VEVENT",
	# UTC saat + katlanmış uzun başlık.
	"BEGIN:VEVENT",
	"DTSTART:20261202T063000Z",
	"DTEND:20261202T071500Z",
	"UID:dis@google.com",
	"SUMMARY:Diş hekimi randevusu ve uzun bir başlık ki satır katlansın diye yaz",
	" ılmış\\; sonu",
	"END:VEVENT",
	# Bölgesiz (floating) saat + DURATION.
	"BEGIN:VEVENT",
	"DTSTART:20261205T100000",
	"DURATION:PT1H30M",
	"UID:kahvalti@google.com",
	"SUMMARY:Kahvaltı",
	"END:VEVENT",
	# İptal edilmiş etkinlik görünmemeli.
	"BEGIN:VEVENT",
	"DTSTART:20261204T120000Z",
	"DTEND:20261204T130000Z",
	"UID:iptal@google.com",
	"STATUS:CANCELLED",
	"SUMMARY:İptal edilen",
	"END:VEVENT",
	"END:VCALENDAR",
]


func _sample() -> String:
	return "\r\n".join(PackedStringArray(SAMPLE)) + "\r\n"


func _L(y: int, m: int, d: int, h := 0, mi := 0) -> int:
	return CalendarIcs.local_to_unix(y, m, d, h, mi)


func _by_uid(events: Array, uid: String, override := false) -> Dictionary:
	for ev in events:
		if ev.uid == uid and (int(ev.recurrence_id) != 0) == override:
			return ev
	return {}


func test_parse_fields() -> void:
	var events := CalendarIcs.parse(_sample())
	assert_eq(events.size(), 6)
	var weekly := _by_uid(events, "haftalik-1@google.com")
	assert_eq(weekly.summary, "Ekip toplantısı")
	assert_eq(weekly.location, "Ofis, 3. kat", "\\, kaçışı çözülmeli")
	assert_eq(weekly.description, "Gündem:\n- Sprint\n- Demo", "VALARM açıklaması etkinliğinkini ezmemeli")
	assert_eq(weekly.start, _L(2026, 12, 1, 14, 0), "TZID yerel saat sayılır")
	assert_eq(weekly.end, _L(2026, 12, 1, 15, 0))
	assert_false(weekly.all_day)
	assert_eq(weekly.rrule.freq, "WEEKLY")
	assert_eq(weekly.rrule.count, 6)
	assert_eq(weekly.rrule.byday, ["TU", "TH"])
	assert_eq(weekly.exdates, [_L(2026, 12, 8, 14, 0)])
	var moved := _by_uid(events, "haftalik-1@google.com", true)
	assert_eq(moved.recurrence_id, _L(2026, 12, 10, 14, 0))

	var bday := _by_uid(events, "dogumgunu@google.com")
	assert_true(bday.all_day)
	assert_eq(bday.start, _L(2026, 12, 3))
	assert_eq(bday.end, _L(2026, 12, 4))

	var dentist := _by_uid(events, "dis@google.com")
	assert_eq(dentist.summary, "Diş hekimi randevusu ve uzun bir başlık ki satır katlansın diye yazılmış; sonu", "katlanmış satır")
	assert_eq(dentist.start, Time.get_unix_time_from_datetime_string("2026-12-02T06:30:00"), "Z ile biten UTC")
	assert_eq(dentist.end - dentist.start, 45 * 60)
	assert_true((dentist.rrule as Dictionary).is_empty())

	var breakfast := _by_uid(events, "kahvalti@google.com")
	assert_eq(breakfast.start, _L(2026, 12, 5, 10, 0), "bölgesiz saat yerel sayılır")
	assert_eq(breakfast.end - breakfast.start, 90 * 60, "DURATION")


func test_occurrences_expand_recurrences() -> void:
	var events := CalendarIcs.parse(_sample())
	var occ := CalendarIcs.occurrences(events, _L(2026, 12, 1), _L(2026, 12, 21))
	var meetings: Array = occ.filter(func(o: Dictionary) -> bool: return o.summary == "Ekip toplantısı").map(
		func(o: Dictionary) -> int: return o.start)
	# COUNT=6: 1, 3, 8 (EXDATE), 10 (16:00'ya alındı), 15, 17 Aralık
	assert_eq(meetings, [_L(2026, 12, 1, 14), _L(2026, 12, 3, 14), _L(2026, 12, 10, 16),
		_L(2026, 12, 15, 14), _L(2026, 12, 17, 14)])
	var titles: Array = occ.map(func(o: Dictionary) -> String: return o.summary)
	assert_false("İptal edilen" in titles, "iptal edilen etkinlik gösterilmez")
	assert_true("Kahvaltı" in titles and "Annemin doğum günü" in titles)
	for i in range(1, occ.size()):
		assert_true(int(occ[i - 1].start) <= int(occ[i].start), "başlangıca göre sıralı")
	assert_eq(occ.size(), 8)

	# Aralık dışı: yalnızca yıllık doğum günü (2027) kalır.
	var next_year := CalendarIcs.occurrences(events, _L(2027, 12, 1), _L(2027, 12, 31))
	assert_eq(next_year.size(), 1)
	assert_eq(next_year[0].start, _L(2027, 12, 3))
	assert_true(next_year[0].all_day)

	# Süren etkinlik: 14:30'da başlayan aralıkta 14:00 toplantısı hâlâ görünür.
	var during := CalendarIcs.occurrences(events, _L(2026, 12, 1, 14, 30), _L(2026, 12, 1, 18))
	assert_eq(during.size(), 1)
	assert_eq(during[0].summary, "Ekip toplantısı")


func _one(rrule: String, dtstart := "DTSTART:20261201T090000", extra := "") -> Array:
	var ics := "BEGIN:VCALENDAR\nBEGIN:VEVENT\n%s\nDURATION:PT1H\nSUMMARY:x\n%s\n%sEND:VEVENT\nEND:VCALENDAR\n" % [
		dtstart, rrule, extra]
	return CalendarIcs.occurrences(CalendarIcs.parse(ics), _L(2026, 1, 1), _L(2028, 1, 1)).map(
		func(o: Dictionary) -> int: return o.start)


func test_rrule_variants() -> void:
	# Gün aşırı, 7 Aralık dahil
	assert_eq(_one("RRULE:FREQ=DAILY;INTERVAL=2;UNTIL=20261207T235959Z"),
		[_L(2026, 12, 1, 9), _L(2026, 12, 3, 9), _L(2026, 12, 5, 9), _L(2026, 12, 7, 9)])
	# Tarih biçiminde UNTIL: o gün dahil
	assert_eq(_one("RRULE:FREQ=DAILY;UNTIL=20261203").size(), 3)
	# BYDAY'siz haftalık: başlangıç günü (salı), iki haftada bir
	assert_eq(_one("RRULE:FREQ=WEEKLY;INTERVAL=2;COUNT=3"),
		[_L(2026, 12, 1, 9), _L(2026, 12, 15, 9), _L(2026, 12, 29, 9)])
	# Aylık, ayın 31'i: 31 çekmeyen aylar atlanır
	assert_eq(_one("RRULE:FREQ=MONTHLY;COUNT=4", "DTSTART:20261231T090000"),
		[_L(2026, 12, 31, 9), _L(2027, 1, 31, 9), _L(2027, 3, 31, 9), _L(2027, 5, 31, 9)])
	# Aylık, ayın son cuması
	assert_eq(_one("RRULE:FREQ=MONTHLY;BYDAY=-1FR;COUNT=3", "DTSTART:20261225T090000"),
		[_L(2026, 12, 25, 9), _L(2027, 1, 29, 9), _L(2027, 2, 26, 9)])
	# Aylık, ayın ikinci salısı
	assert_eq(_one("RRULE:FREQ=MONTHLY;BYDAY=2TU;COUNT=2", "DTSTART:20261208T090000"),
		[_L(2026, 12, 8, 9), _L(2027, 1, 12, 9)])
	# Yıllık + EXDATE (UTC değil, bölgesiz)
	assert_eq(_one("RRULE:FREQ=YEARLY", "DTSTART:20261201T090000", "EXDATE:20271201T090000\n"),
		[_L(2026, 12, 1, 9)])
	# Tanınmayan sıklık: tekrar yok sayılır, tek etkinlik kalır
	assert_eq(_one("RRULE:FREQ=SECONDLY;COUNT=5"), [_L(2026, 12, 1, 9)])


func test_describe_upcoming() -> void:
	var now := _L(2026, 12, 1, 8, 0)     # 1 Aralık 2026 salı, 08:00
	var occ := [
		{"summary": "Diş hekimi", "location": "", "start": _L(2026, 12, 2, 9, 30), "end": _L(2026, 12, 2, 10), "all_day": false},
		{"summary": "Toplantı", "location": "Ofis", "start": _L(2026, 12, 1, 14), "end": _L(2026, 12, 1, 15), "all_day": false},
		{"summary": "Dünkü", "location": "", "start": _L(2026, 11, 30, 14), "end": _L(2026, 11, 30, 15), "all_day": false},
	]
	assert_eq(CalendarIcs.describe_upcoming(occ, now), "Bugün 14:00 Toplantı (Ofis), yarın 09:30 Diş hekimi.")
	occ.append({"summary": "Spor", "location": "", "start": _L(2026, 12, 1, 18), "end": _L(2026, 12, 1, 19), "all_day": false})
	occ.append({"summary": "Annemin doğum günü", "location": "", "start": _L(2026, 12, 4), "end": _L(2026, 12, 5), "all_day": true})
	assert_eq(CalendarIcs.describe_upcoming(occ, now),
		"Bugün 14:00 Toplantı (Ofis), 18:00 Spor, yarın 09:30 Diş hekimi, 4 Aralık Cuma tüm gün Annemin doğum günü.")
	assert_eq(CalendarIcs.describe_upcoming(occ, now, 1), "Bugün 14:00 Toplantı (Ofis).")
	assert_eq(CalendarIcs.describe_upcoming([], now), "Yaklaşan etkinlik yok.")


func test_normalize_url() -> void:
	assert_eq(CalendarIcs.normalize_url(" webcal://calendar.google.com/calendar/ical/x/basic.ics "),
		"https://calendar.google.com/calendar/ical/x/basic.ics")
	assert_eq(CalendarIcs.normalize_url("WEBCALS://ornek.test/a.ics"), "https://ornek.test/a.ics")
	assert_eq(CalendarIcs.normalize_url("https://ornek.test/a.ics"), "https://ornek.test/a.ics")


func _server_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, MOCK_ROOT + "/v1/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		print("    (sahte sunucu kapalı, takvim HTTP testleri atlandı)")
		assert_true(true)
	return res.ok


func test_fetch_against_mock() -> void:
	if not await _server_up():
		return
	var r: Dictionary = await CalendarIcs.fetch(Brain, MOCK_ROOT + "/cal/test.ics")
	assert_true(r.ok, str(r))
	assert_eq((r.events as Array).size(), 2)
	var up: Dictionary = await CalendarIcs.get_upcoming(Brain, MOCK_ROOT + "/cal/test.ics", 2, _L(2026, 12, 1, 8))
	assert_true(up.ok, str(up))
	assert_eq((up.occurrences as Array).size(), 2, "yalnızca bugün ve yarın")
	assert_true(str(up.summary).begins_with("Bugün 14:00 Ekip toplantısı, "), str(up.summary))
	assert_true("Diş hekimi (Kadıköy, İstanbul)." in str(up.summary), str(up.summary))
	var missing: Dictionary = await CalendarIcs.fetch(Brain, MOCK_ROOT + "/cal/yok.ics")
	assert_false(missing.ok)
	assert_true("geçersiz" in str(missing.error), str(missing))
	var not_ics: Dictionary = await CalendarIcs.fetch(Brain, MOCK_ROOT + "/v1/models")
	assert_false(not_ics.ok)
	assert_true("iCal" in str(not_ics.error), str(not_ics))
	var bad: Dictionary = await CalendarIcs.fetch(Brain, "ftp://ornek.test/a.ics")
	assert_false(bad.ok)

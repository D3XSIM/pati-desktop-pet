extends TestCase
## Tekrar eden görevler: zamanlama, Türkçe cümleden görev çıkarma, kaçırılanlar.


## Yerel saatle belirli bir gün/saat (unix). weekday'i bilinen bir gün: 2026-11-30 Pazartesi.
func _local(day_offset: int, hour: int, minute := 0) -> int:
	var monday_local := Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 11, "day": 30, "hour": 0, "minute": 0, "second": 0})
	return int(monday_local) + day_offset * 86400 + hour * 3600 + minute * 60 - Reminders.tz_offset()


func _hm(t: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(t + Reminders.tz_offset())
	return "%s %02d:%02d" % [TaskScheduler.DAY_SHORT[int(d.weekday)], d.hour, d.minute]


func test_next_run_kinds() -> void:
	var mon8 := _local(0, 8)
	assert_eq(_hm(TaskScheduler.next_run_after({"kind": "daily", "time": "09:00"}, mon8)), "Pzt 09:00")
	assert_eq(_hm(TaskScheduler.next_run_after({"kind": "daily", "time": "07:30"}, mon8)), "Sal 07:30", "geçtiyse ertesi gün")
	var sat10 := _local(5, 10)
	assert_eq(_hm(TaskScheduler.next_run_after({"kind": "weekdays", "time": "09:00"}, sat10)), "Pzt 09:00", "hafta sonu atlanır")
	assert_eq(_hm(TaskScheduler.next_run_after({"kind": "weekly", "time": "10:00", "days": [3.0]}, mon8)), "Çar 10:00", "JSON'dan float gün")
	assert_eq(TaskScheduler.next_run_after({"kind": "interval", "every_minutes": 120}, mon8) - mon8, 7200)
	assert_eq(TaskScheduler.next_run_after({"kind": "interval", "every_minutes": 1}, mon8) - mon8, 300, "en az 5 dakika")
	assert_eq(TaskScheduler.next_run_after({"kind": "daily", "time": "25:00"}, mon8), -1)


func test_describe() -> void:
	assert_eq(TaskScheduler.describe_schedule({"kind": "weekly", "time": "10:00", "days": [1, 4]}), "Pzt, Per 10:00")
	assert_eq(TaskScheduler.describe_schedule({"kind": "interval", "every_minutes": 120}), "Her 2 saatte bir")
	assert_eq(TaskScheduler.describe_schedule({"kind": "interval", "every_minutes": 60}), "Her saat başı")
	assert_eq(TaskScheduler.describe({"action": "remind", "params": {"message": "Su iç"}, "schedule": {"kind": "daily", "time": "15:00"}}),
		"Her gün 15:00 — Hatırlat: Su iç")


func test_add_due_catch_up_and_persist() -> void:
	var path := temp_path("tasks.json")
	var s := TaskScheduler.new(path)
	var mon8 := _local(0, 8)
	assert_false(s.add("remind", {"message": ""}, {"kind": "daily", "time": "09:00"}, "", mon8).ok, "boş hatırlatma")
	assert_false(s.add("uç", {}, {"kind": "daily", "time": "09:00"}, "", mon8).ok, "bilinmeyen tür")
	var a := s.add("check_email", {}, {"kind": "daily", "time": "09:00"}, "", mon8)
	assert_true(a.ok)
	assert_eq(s.pop_due(_local(0, 8, 59)).size(), 0, "zamanı gelmedi")
	var due := s.pop_due(_local(0, 9, 1))
	assert_eq(due.size(), 1)
	assert_eq(_hm(int(s.items[0].next_run)), "Sal 09:00", "bir sonraki gün")
	# Pati 2 gün kapalı kaldı: 12 saatten eski kaçırılan çalışmaz, yalnızca ileri alınır
	assert_eq(s.pop_due(_local(3, 8)).size(), 0)
	assert_eq(_hm(int(s.items[0].next_run)), "Per 09:00")
	# 3 saat önce kaçırılan bir kez çalışır
	assert_eq(s.pop_due(_local(3, 12)).size(), 1)
	var n := TaskScheduler.new(path)
	n.load_file()
	assert_eq(n.items.size(), 1)
	assert_true(n.remove(int(n.items[0].id)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_parser_examples() -> void:
	var p := TaskParser.parse("Her gün 9'da maillerimi kontrol et")
	assert_eq(p.action, "check_email")
	assert_eq(p.schedule, {"kind": "daily", "time": "09:00"})

	p = TaskParser.parse("Hafta içi her gün 15:30'da su içmeyi hatırlat")
	assert_eq(p.action, "remind")
	assert_eq(p.params.message, "Su iç")
	assert_eq(p.schedule.kind, "weekdays")
	assert_eq(p.schedule.time, "15:30")

	p = TaskParser.parse("Her pazartesi ve perşembe 10'da ayse@ornek.com adresine haftalık rapor maili yaz")
	assert_eq(p.action, "draft_email")
	assert_eq(p.params.to, "ayse@ornek.com")
	assert_eq(p.schedule.kind, "weekly")
	assert_eq(p.schedule.days, [1, 4] as Array[int])

	p = TaskParser.parse("2 saatte bir gözlerimi dinlendirmemi hatırlat")
	assert_eq(p.schedule, {"kind": "interval", "every_minutes": 120})
	assert_eq(p.params.message, "Gözlerimi dinlendir")

	p = TaskParser.parse("Her akşam 7'de bana bir fıkra anlat")
	assert_eq(p.action, "ask")
	assert_eq(p.schedule.time, "19:00", "akşam 7 = 19:00")
	assert_eq(p.params.prompt, "bana bir fıkra anlat")

	p = TaskParser.parse("Her sabah bana günün sözünü söyle")
	assert_eq(p.schedule.time, "09:00")

	p = TaskParser.parse("Salı ve cumaları saat 18'de spora gitmemi hatırlat")
	assert_eq(p.schedule.days, [2, 5] as Array[int])
	assert_eq(p.schedule.time, "18:00")


func test_parser_ignores_one_off_and_chat() -> void:
	assert_true(TaskParser.parse("10 dakika sonra su içmeyi hatırlat").is_empty(), "tek seferlik hatırlatıcı görev değil")
	assert_true(TaskParser.parse("Merhaba Kuki").is_empty())
	assert_true(TaskParser.parse("Bugün parka gittim").is_empty())


func test_relevant_tool_groups() -> void:
	var names := func(text: String) -> Array: return PetTools.definitions(false, text).map(func(d: Dictionary) -> String: return d.name)
	var t: Array = names.call("Her gün 9'da maillerimi kontrol et")
	assert_true("create_task" in t)
	assert_false("check_email" in t, "görev isteğinde e-postayı hemen kontrol etme aracı sunulmaz")
	assert_false("set_reminder" in t)
	var r: Array = names.call("10 dakika sonra su içmeyi hatırlat")
	assert_true("set_reminder" in r)
	assert_false("create_task" in r)
	assert_true(names.call("12*7 kaç eder?").has("calculate"))
	var agent_count := AgentTools.DEFINITIONS.size() if AgentTools.enabled() else 0
	assert_eq(PetTools.definitions(false, "").size(), PetTools.DEFINITIONS.size() + 5 + agent_count,
		"bulutta hepsi (taslak, hava, 3 görev aracı, ajan araçları; takvim bağlı değil)")


func test_model_creates_task_through_brain() -> void:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, "http://127.0.0.1:8765/v1/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		assert_true(true)
		return
	var old := {"preset": Settings.ai("preset"), "base_url": Settings.ai("base_url"), "tools": Settings.ai("tools")}
	Settings.set_value("ai", "preset", "custom", false)
	Settings.set_value("ai", "base_url", "http://127.0.0.1:8765/v1", false)
	Settings.set_value("ai", "tools", true, false)
	var old_mem: PetMemory = Brain.memory
	var old_tasks: TaskScheduler = Brain.tasks
	Brain.memory = PetMemory.new(temp_path("task_memory.json"))
	Brain.tasks = TaskScheduler.new(temp_path("task_tasks.json"))
	var used: Array[String] = []
	var on_tool := func(name: String, _s: String) -> void: used.append(name)
	Brain.tool_used.connect(on_tool)
	await Brain.ask("Her sabah maillerimi kontrol et")
	Brain.tool_used.disconnect(on_tool)
	assert_eq(used, ["create_task"] as Array[String])
	assert_eq(Brain.tasks.items.size(), 1)
	assert_eq(Brain.tasks.items[0].action, "check_email")
	assert_eq(Brain.tasks.items[0].schedule.time, "09:30")
	# Yapay zekâ kapalıyken de cümleden kurulur
	Settings.set_value("ai", "preset", "none", false)
	await Brain.ask("Hafta içi 17:00'de spora gitmemi hatırlat")
	assert_eq(Brain.tasks.items.size(), 2)
	assert_eq(Brain.tasks.items[1].params.message, "Spora git")
	Brain.memory = old_mem
	Brain.tasks = old_tasks
	for f in ["task_memory.json", "task_tasks.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path(f)))
	for k in old:
		Settings.set_value("ai", k, old[k], false)

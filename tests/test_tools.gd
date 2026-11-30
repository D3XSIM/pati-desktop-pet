extends TestCase
## Yapay zekânın çağırdığı araçlar ve araç çağırma döngüsü.

const MOCK := "http://127.0.0.1:8765/v1"


func test_calculator() -> void:
	assert_eq(PetTools.calculate("12*7").sonuc, "84")
	assert_eq(PetTools.calculate("7/2").sonuc, "3,5", "tam sayı bölmesi olmamalı")
	assert_eq(PetTools.calculate("2^10").sonuc, "1024")
	assert_eq(PetTools.calculate("(3+4) x 2").sonuc, "14")
	assert_eq(PetTools.calculate("2,5*2").sonuc, "5")
	assert_true(PetTools.calculate("1/0").has("error"), "sıfıra bölme")
	assert_true(PetTools.calculate("OS.execute('calc')").has("error"), "kod çalıştırılamaz")
	assert_true(PetTools.calculate("").has("error"))


func test_needs_tools_router() -> void:
	for t in ["Saat kaç?", "10 dakika sonra su içmeyi hatırlat", "12 * 7 kaç eder", "Bugün günlerden ne?",
			"Kedimi hatırlıyor musun?", "What time is it?"]:
		assert_true(PetTools.needs_tools(t), "araç gerekmeli: " + t)
	for t in ["Merhaba Kuki", "Nasılsın?", "Seni seviyorum", "Bugün parka gittim"]:
		assert_false(PetTools.needs_tools(t), "araç gerekmemeli: " + t)


func test_reminders_add_due_cancel_and_persist() -> void:
	var path := temp_path("reminders.json")
	var r := Reminders.new(path)
	var now := Reminders.now()
	assert_false(r.add("", now + 60).ok, "boş mesaj")
	assert_false(r.add("geçmiş", now - 5).ok, "geçmiş zaman")
	assert_false(r.add("çok uzak", now + 8 * 86400).ok, "bir haftadan uzun")
	var a := r.add("Su iç", now + 600)
	var b := r.add("Ödev", now + 60)
	assert_true(a.ok and b.ok)
	assert_eq(r.items[0].message, "Ödev", "zamana göre sıralı")
	var n := Reminders.new(path)
	n.load_file()
	assert_eq(n.items.size(), 2, "dosyadan geri yüklenmeli")
	assert_eq(r.pop_due(now + 120).size(), 1, "yalnızca zamanı gelen")
	assert_true(r.cancel(int(a.id)))
	assert_eq(r.items.size(), 0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_next_local_time() -> void:
	var now := Reminders.now()
	var t := Reminders.next_local_time("23:59")
	assert_true(t > now and t - now <= 86400)
	assert_eq(Reminders.next_local_time("25:00"), -1)
	assert_eq(Reminders.next_local_time("saat beş"), -1)


func _with_temp_brain_state(fn: Callable) -> void:
	var old_mem: PetMemory = Brain.memory
	var old_rem: Reminders = Brain.reminders
	Brain.memory = PetMemory.new(temp_path("tools_memory.json"))
	Brain.reminders = Reminders.new(temp_path("tools_reminders.json"))
	await fn.call()
	Brain.memory = old_mem
	Brain.reminders = old_rem
	for f in ["tools_memory.json", "tools_reminders.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path(f)))


func test_execute_tools() -> void:
	await _with_temp_brain_state(func() -> void:
		var t := PetTools.execute(Brain, "get_time", {})
		assert_true("saat" in JSON.parse_string(t.content))
		var s := PetTools.execute(Brain, "set_reminder", {"message": "Su iç", "minutes": 10})
		assert_true(bool(JSON.parse_string(s.content).ok), s.content)
		assert_true("Su iç" in s.summary, s.summary)
		assert_eq(Brain.reminders.items.size(), 1)
		var bad := PetTools.execute(Brain, "set_reminder", {"message": "x"})
		assert_false(bool(JSON.parse_string(bad.content).ok), "zamansız hatırlatıcı olmaz")
		var l := PetTools.execute(Brain, "list_reminders", {})
		assert_eq((JSON.parse_string(l.content).hatirlaticilar as Array).size(), 1)
		assert_true("error" in JSON.parse_string(PetTools.execute(Brain, "rm_rf", {}).content), "bilinmeyen araç"))


func test_quick_answer_without_model() -> void:
	await _with_temp_brain_state(func() -> void:
		assert_true(PetTools.quick_answer(Brain, "Saat kaç?").begins_with("Saat "))
		var r := PetTools.quick_answer(Brain, "10 dakika sonra bana su içmeyi hatırlat")
		assert_true("Su iç" in r, r)
		assert_eq(Brain.reminders.items.size(), 1)
		assert_eq(PetTools.quick_answer(Brain, "12*7 kaç eder?"), "Hesapladım: 12*7 = 84")
		assert_eq(PetTools.quick_answer(Brain, "Merhaba"), ""))


func _server_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, MOCK + "/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		print("    (sahte LLM sunucusu kapalı, araç HTTP testleri atlandı)")
		assert_true(true)
	return res.ok


func test_openai_tool_round_trip() -> void:
	if not await _server_up():
		return
	var p := OpenAICompatProvider.new()
	var msgs: Array = [{"role": "user", "content": "Saat kaç?"}]
	var opts := {"base_url": MOCK, "tools": PetTools.DEFINITIONS}
	var res: Dictionary = await p.chat(Brain, "s", msgs, opts)
	assert_true(res.ok, str(res.get("error")))
	assert_eq((res.tool_calls as Array).size(), 1)
	assert_eq(res.tool_calls[0].name, "get_time")
	msgs.append(res.assistant_message)
	msgs.append_array(p.tool_result_messages(res.tool_calls, ['{"saat": "15:45"}']))
	var final: Dictionary = await p.chat(Brain, "s", msgs, opts)
	assert_true(final.ok and "15:45" in ResponseParser.parse(final.text).reply, str(final))


func test_anthropic_tool_round_trip_keeps_blocks() -> void:
	if not await _server_up():
		return
	var p := AnthropicProvider.new()
	var msgs: Array = [{"role": "user", "content": "Saat kaç?"}]
	var opts := {"base_url": MOCK, "api_key": "test-key", "tools": PetTools.DEFINITIONS}
	var body := p.build_body("s", msgs, opts)
	assert_eq(body.tools[0].name, "get_time")
	assert_true(body.tools[0].has("input_schema"))
	var res: Dictionary = await p.chat(Brain, "s", msgs, opts)
	assert_true(res.ok, str(res.get("error")))
	assert_eq(res.tool_calls[0].name, "get_time")
	assert_eq((res.assistant_message.content as Array).size(), 2, "düşünme bloğu korunmalı")
	msgs.append(res.assistant_message)
	msgs.append_array(p.tool_result_messages(res.tool_calls, ['{"saat": "09:30"}']))
	var normalized := AnthropicProvider.normalize_messages(msgs)
	assert_eq(normalized.size(), 3)
	assert_eq(normalized[2].content[0].type, "tool_result")
	var final: Dictionary = await p.chat(Brain, "s", msgs, opts)
	assert_true(final.ok and "09:30" in ResponseParser.parse(final.text).reply, str(final))


func test_brain_runs_tool_loop() -> void:
	if not await _server_up():
		return
	var old := {"preset": Settings.ai("preset"), "base_url": Settings.ai("base_url"), "tools": Settings.ai("tools")}
	Settings.set_value("ai", "preset", "custom", false)
	Settings.set_value("ai", "base_url", MOCK, false)
	Settings.set_value("ai", "tools", true, false)
	await _with_temp_brain_state(func() -> void:
		var got := {}
		var used: Array[String] = []
		var on_reply := func(reply: String, _a: String, _m: int) -> void: got["reply"] = reply
		var on_tool := func(name: String, _s: String) -> void: used.append(name)
		Brain.reply_ready.connect(on_reply)
		Brain.tool_used.connect(on_tool)
		await Brain.ask("10 dakika sonra su içmeyi hatırlat")
		Brain.reply_ready.disconnect(on_reply)
		Brain.tool_used.disconnect(on_tool)
		assert_eq(used, ["set_reminder"] as Array[String])
		assert_eq(Brain.reminders.items.size(), 1, "hatırlatıcı kurulmalı")
		assert_true("Araç dedi ki" in str(got.get("reply", "")), str(got)))
	for k in old:
		Settings.set_value("ai", k, old[k], false)


func test_quick_fallback_values() -> void:
	await _with_temp_brain_state(func() -> void:
		var q := PetTools.quick(Brain, "1234 çarpı 56 kaç eder?")
		assert_eq(q.key, "69104")
		assert_false(PetTools.reply_has("Sonuç 70,048", q.key), "yanlış cevap yakalanmalı")
		assert_true(PetTools.reply_has("Sonuç 69.104!", q.key))
		assert_true(PetTools.reply_has("69104", q.key))
		var t := PetTools.quick(Brain, "Saat kaç?")
		assert_true(PetTools.reply_has("Şu an saat %s." % t.key, t.key))
		assert_eq(PetTools.quick(Brain, "Hatırlatıcılarımı göster").text, "Kurulu hatırlatıcın yok."))

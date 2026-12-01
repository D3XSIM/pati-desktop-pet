extends TestCase
## İnternette arama aracı. Gerçek internete çıkılmaz: SearXNG sahte sunucudan taklit edilir.

const MOCK_ROOT := "http://127.0.0.1:8765"


func test_explicit_and_hint_detection() -> void:
	for t in ["İnternette kara delik nedir ara", "Bunu bir araştır", "Mars'ın uydularını google'da ara",
			"search for black holes"]:
		assert_true(WebSearch.is_explicit(t), "açık arama isteği: " + t)
	for t in ["Ara sıra parka giderim", "Arabamı yıkadım", "Merhaba", "Bu arada nasılsın?"]:
		assert_false(WebSearch.is_explicit(t), "arama isteği değil: " + t)
	assert_true(WebSearch.is_hint("Kara delik nedir?"))
	assert_true(WebSearch.is_hint("Atatürk kimdir?"))
	assert_false(WebSearch.is_hint("Bugün parka gittim"))


func test_clean_query() -> void:
	assert_eq(WebSearch.clean_query("Kuki internette kara delik nedir ara"), "kara delik")
	assert_eq(WebSearch.clean_query("Bana Mars hakkında bilgi araştır lütfen!"), "Mars")
	assert_eq(WebSearch.clean_query("search for black holes please"), "black holes")
	assert_eq(WebSearch.clean_query("İnternette fotosentez nedir ara"), "fotosentez")
	assert_eq(WebSearch.clean_query("Mars'ın kaç uydusu var, internette araştır"), "Mars uydusu")
	assert_eq(WebSearch.clean_query("Mustafa Kemal Atatürk kimdir?"), "Mustafa Kemal Atatürk")


func test_context_and_summary_text() -> void:
	var r := {"ok": true, "kaynak": "Wikipedia (tr)", "sonuclar": [
		{"baslik": "Kara delik", "ozet": "Kara delik, ışığın bile kaçamadığı bir bölgedir.", "adres": "x"}]}
	var ctx := WebSearch.as_context(r)
	assert_true("Kara delik" in ctx and "ışığın" in ctx, ctx)
	assert_eq(WebSearch.summary(r), "Wikipedia (tr): Kara delik")
	assert_true("yapılamadı" in WebSearch.as_context({"ok": false, "error": "x"}))
	assert_eq(Brain._search_reply(r), "Buldum! Kara delik: Kara delik, ışığın bile kaçamadığı bir bölgedir.")


func _with_backend(backend: String, fn: Callable) -> void:
	var old_b: Variant = Settings.ai("web_search")
	var old_u: Variant = Settings.ai("searxng_url")
	Settings.set_value("ai", "web_search", backend, false)
	Settings.set_value("ai", "searxng_url", MOCK_ROOT, false)
	await fn.call()
	Settings.set_value("ai", "web_search", old_b, false)
	Settings.set_value("ai", "searxng_url", old_u, false)


func test_definitions_follow_setting() -> void:
	await _with_backend("wikipedia", func() -> void:
		var names: Array = PetTools.definitions().map(func(d: Dictionary) -> String: return d.name)
		assert_true("web_search" in names)
		assert_false("web_search" in PetTools.definitions(false).map(func(d: Dictionary) -> String: return d.name))
		assert_true(PetTools.needs_tools("Kara delik nedir?")))
	await _with_backend("off", func() -> void:
		var names: Array = PetTools.definitions().map(func(d: Dictionary) -> String: return d.name)
		assert_false("web_search" in names, "kapalıyken sunulmamalı")
		assert_false(PetTools.needs_tools("Kara delik nedir?")))
	await _with_backend("claude", func() -> void:
		assert_false(WebSearch.local_enabled(), "Claude'un araması bizim aracımız değil"))


func test_anthropic_native_search_tool() -> void:
	var p := AnthropicProvider.new()
	var body := p.build_body("s", [{"role": "user", "content": "x"}], {"web_search_native": true, "model": "claude-opus-5-5"})
	assert_eq(body.tools.size(), 1)
	assert_eq(body.tools[0].type, "web_search_20260209")
	assert_eq(body.tools[0].name, "web_search")
	assert_eq(AnthropicProvider.native_search_type("claude-haiku-4-5"), "web_search_20250305")
	assert_false(p.build_body("s", [{"role": "user", "content": "x"}], {}).has("tools"), "istenmezse araç yok")
	# Sunucu aracı blokları metne karışmamalı
	var parsed := AnthropicProvider.parse_response({"stop_reason": "end_turn", "content": [
		{"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search", "input": {"query": "q"}},
		{"type": "web_search_tool_result", "tool_use_id": "srvtoolu_1", "content": []},
		{"type": "text", "text": "{\"reply\": \"Buldum!\", \"action\": \"happy\", \"mood\": 1}"}]})
	assert_true(parsed.ok and not parsed.has("tool_calls"))
	assert_eq(ResponseParser.parse(parsed.text).reply, "Buldum!")


func _server_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, MOCK_ROOT + "/v1/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		print("    (sahte sunucu kapalı, arama HTTP testleri atlandı)")
		assert_true(true)
	return res.ok


func test_searxng_search_against_mock() -> void:
	if not await _server_up():
		return
	await _with_backend("searxng", func() -> void:
		var r: Dictionary = await WebSearch.search(Brain, "kara delik")
		assert_true(r.ok, str(r))
		assert_eq((r.sonuclar as Array).size(), 2)
		assert_eq(r.sonuclar[0].baslik, "kara delik - Sahte Ansiklopedi")
		var out: Dictionary = await PetTools.execute_async(Brain, "web_search", {"query": "kara delik"})
		assert_true("sahte bir özet" in out.content, out.content))


func test_model_calls_web_search_through_brain() -> void:
	if not await _server_up():
		return
	var old := {"preset": Settings.ai("preset"), "base_url": Settings.ai("base_url"), "tools": Settings.ai("tools")}
	Settings.set_value("ai", "preset", "custom", false)
	Settings.set_value("ai", "base_url", MOCK_ROOT + "/v1", false)
	Settings.set_value("ai", "tools", true, false)
	var old_mem: PetMemory = Brain.memory
	Brain.memory = PetMemory.new(temp_path("web_memory.json"))
	await _with_backend("searxng", func() -> void:
		var used: Array[String] = []
		var got := {}
		var on_tool := func(name: String, _s: String) -> void: used.append(name)
		var on_reply := func(reply: String, _a: String, _m: int) -> void: got["reply"] = reply
		Brain.tool_used.connect(on_tool)
		Brain.reply_ready.connect(on_reply)
		await Brain.ask("Kara delik nedir?")
		Brain.tool_used.disconnect(on_tool)
		Brain.reply_ready.disconnect(on_reply)
		assert_eq(used, ["web_search"] as Array[String])
		assert_true("Sahte Ansiklopedi" in str(got.get("reply", "")), str(got)))
	Brain.memory = old_mem
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path("web_memory.json")))
	for k in old:
		Settings.set_value("ai", k, old[k], false)


func test_reply_uses_search_result() -> void:
	var r := {"ok": true, "sonuclar": [{"baslik": "Fotosentez", "ozet": "Fotosentez, bitkilerin güneş ışığını kullanarak karbondioksit ve sudan besin üretmesidir."}]}
	assert_true(WebSearch.reply_uses(r, "Bitkiler güneş ışığıyla besin üretiyor, buna fotosentez denir.", "fotosentez"))
	assert_false(WebSearch.reply_uses(r, "Fotosentez hakkında bir şey bilmiyorum.", "fotosentez"), "yalnızca sorguyu tekrar etmek yetmez")


func test_query_cleaning_and_variants() -> void:
	assert_eq(WebSearch.clean_query("oscar odul toreni nerede olacak 2029 da"), "oscar odul toreni 2029")
	assert_eq(WebSearch.clean_query("Einstein ne zaman doğdu acaba?"), "Einstein doğdu")
	assert_eq(WebSearch.query_variants("oscar odul toreni 2029"),
		["oscar odul toreni 2029", "oscar odul toreni", "oscar"] as Array[String])
	assert_eq(WebSearch.query_variants("fotosentez"), ["fotosentez"] as Array[String])
	assert_eq(WebSearch.fold("Ödül TÖRENİ şık"), "odul toreni sik")


func test_relevance_and_hedging() -> void:
	var items := [
		{"baslik": "La Liga yabancı futbolcuları listesi", "ozet": "İspanya liginde oynayan futbolcular."},
		{"baslik": "Akademi Ödülleri", "ozet": "Oscar Ödülleri her yıl düzenlenen bir ödül törenidir."},
	]
	var keep := WebSearch.relevant(items, "oscar odul toreni")
	assert_eq(keep.size(), 1, "alakasız sonuç elenir")
	assert_eq(keep[0].baslik, "Akademi Ödülleri")
	assert_eq(WebSearch.relevant(items, "2029").size(), 2, "yalnızca sayı varsa eleme yapılmaz")
	assert_true(WebSearch.is_hedged("İnternette yokmuş, ama sanırım Hollywood'da."))
	assert_true(WebSearch.is_hedged("Tahminim Los Angeles."))
	assert_false(WebSearch.is_hedged("Oscarlar kesinlikle Hollywood'da olacak!"))
	assert_false(WebSearch.has_results({"ok": true, "sonuclar": []}))
	assert_true(WebSearch.has_results({"ok": true, "sonuclar": [{"baslik": "x"}]}))


func test_wikipedia_retries_against_mock() -> void:
	var up: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, "http://127.0.0.1:8765/v1/models", PackedStringArray(), null, 3.0)
	if not up.ok:
		print("    (sahte sunucu kapalı, Wikipedia yeniden deneme testi atlandı)")
		assert_true(true)
		return
	var old := WebSearch.WIKI_URL
	WebSearch.WIKI_URL = "http://127.0.0.1:8765/wiki/%s/w/api.php"
	var r: Dictionary = await WebSearch.wikipedia_smart(Brain, "oscar odul toreni 2029")
	assert_true(r.ok, str(r))
	assert_eq((r.sonuclar as Array).size(), 1, str(r))
	assert_eq(r.sonuclar[0].baslik, "Akademi Ödülleri", "alakasız 2020'ler elenip kısa sorguyla doğru sayfa bulunur")
	var none: Dictionary = await WebSearch.wikipedia_smart(Brain, "olmayan bir şey 2031")
	assert_true(none.ok and (none.sonuclar as Array).is_empty())
	WebSearch.WIKI_URL = old

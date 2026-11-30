extends TestCase
## Hafıza, anahtar saklama, sağlayıcı listesi ve sağlayıcı yardımcıları.


func test_memory_remembers_name() -> void:
	var m := PetMemory.new(temp_path("memory.json"))
	m.remember_facts("Merhaba, benim adım ada!")
	assert_eq(m.facts.get("user_name"), "Ada")
	m.remember_facts("my name is Deniz")
	assert_eq(m.facts.get("user_name"), "Deniz")


func test_memory_history_is_trimmed_and_starts_with_user() -> void:
	var m := PetMemory.new(temp_path("memory.json"))
	for i in PetMemory.MAX_HISTORY + 20:
		m.add("user" if i % 2 == 0 else "assistant", "mesaj %d" % i)
	assert_eq(m.history.size(), PetMemory.MAX_HISTORY)
	var h := m.history_for_prompt()
	assert_true(h.size() <= PetMemory.PROMPT_HISTORY)
	assert_eq(h[0].role, "user")


func test_memory_save_and_load() -> void:
	var path := temp_path("memory.json")
	var m := PetMemory.new(path)
	m.add("user", "selam")
	m.facts["user_name"] = "Ece"
	m.save()
	var n := PetMemory.new(path)
	n.load_memory()
	assert_eq(n.history.size(), 1)
	assert_eq(n.facts.get("user_name"), "Ece")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_secret_roundtrip_is_encrypted() -> void:
	if Secrets.from_env():
		assert_true(true, "PATI_API_KEY tanımlı, atlandı")
		return
	var path := temp_path("secrets.cfg")
	var key := "sk-test-1234567890abcdef"
	assert_true(Secrets.set_api_key("openai", key, path))
	assert_eq(Secrets.get_api_key("openai", path), key)
	var raw := FileAccess.get_file_as_bytes(path).get_string_from_ascii()
	assert_false(key in raw, "anahtar dosyada düz metin olmamalı")
	assert_true(Secrets.set_api_key("openai", "", path))
	assert_eq(Secrets.get_api_key("openai", path), "")
	assert_false(FileAccess.file_exists(path), "son anahtar silinince dosya da silinmeli")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_mask_and_redact() -> void:
	var key := "sk-ant-abcdefgh12345678"
	assert_eq(Secrets.mask(key), "••••5678")
	assert_eq(Secrets.mask("kisa"), "••••")
	assert_false(key in Secrets.redact("Hatalı anahtar: " + key, key))


func test_presets_are_valid() -> void:
	var ids := {}
	for p in ProviderPresets.LIST:
		assert_false(ids.has(p.id), "kimlik tekrar etmemeli: " + p.id)
		ids[p.id] = true
		assert_true(p.kind in ["none", "openai", "anthropic", "command"], p.id)
		if p.get("cloud", false):
			assert_true(str(p.url).begins_with("https://"), "bulut adresi https olmalı: " + p.id)
			assert_true(p.get("needs_key", false), "bulut anahtar ister: " + p.id)
	assert_eq(ProviderPresets.get_preset("yok-boyle-bir-sey").id, "none")


func test_command_split_args() -> void:
	var args := CommandProvider.split_args('llama-cli -m "C:/Model Klasörü/m.gguf" -p "{prompt}"  -n 80')
	assert_eq(args.size(), 7)
	assert_eq(args[2], "C:/Model Klasörü/m.gguf")
	assert_eq(args[4], "{prompt}")
	assert_eq(CommandProvider.strip_echo("PROMPT cevap", "PROMPT"), "cevap")


func test_anthropic_messages_alternate() -> void:
	var out := AnthropicProvider.normalize_messages([
		{"role": "assistant", "content": "x"},
		{"role": "user", "content": "a"},
		{"role": "user", "content": "b"},
		{"role": "assistant", "content": "c"},
	])
	assert_eq(out.size(), 2)
	assert_eq(out[0].role, "user")
	assert_eq(out[0].content, "a\nb")


func test_anthropic_body() -> void:
	var p := AnthropicProvider.new()
	var body := p.build_body("sistem", [{"role": "user", "content": "selam"}], {"model": "", "max_tokens": 100})
	assert_eq(body.model, "claude-opus-5-5")
	assert_true(int(body.max_tokens) >= AnthropicProvider.MIN_MAX_TOKENS)
	assert_eq(body.output_config.effort, "low")
	assert_eq(body.fallbacks, "default")
	assert_false(body.has("temperature"))
	var old := p.build_body("s", [{"role": "user", "content": "x"}], {"model": "claude-haiku-4-5"})
	assert_false(old.has("output_config"), "eski modele effort gönderilmemeli")
	assert_false(old.has("fallbacks"))


func test_anthropic_response_parsing() -> void:
	var ok := AnthropicProvider.parse_response({"stop_reason": "end_turn", "content": [
		{"type": "thinking", "thinking": ""}, {"type": "text", "text": "Mi"}, {"type": "text", "text": "yav"}]})
	assert_true(ok.ok)
	assert_eq(ok.text, "Miyav")
	var refused := AnthropicProvider.parse_response({"stop_reason": "refusal", "content": []})
	assert_false(refused.ok)
	var cut := AnthropicProvider.parse_response({"stop_reason": "max_tokens", "content": [{"type": "thinking"}]})
	assert_false(cut.ok)


func test_personality_prompt_mentions_name_and_json() -> void:
	var s := PetStats.new()
	var prompt := Personality.build_system_prompt({"name": "Pati", "personality": "Kedisin."}, s, {"user_name": "Ada"})
	assert_true("Pati" in prompt)
	assert_true("Ada" in prompt)
	assert_true("\"reply\"" in prompt)

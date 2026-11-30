extends TestCase


func test_valid_json() -> void:
	var r := ResponseParser.parse('{"reply": "Miyav!", "action": "dance", "mood": 1}')
	assert_eq(r.reply, "Miyav!")
	assert_eq(r.action, "dance")
	assert_eq(r.mood, 1)
	assert_true(r.json)


func test_json_inside_code_fence_and_text() -> void:
	var r := ResponseParser.parse("Tabii!\n```json\n{\"reply\": \"Selam\", \"action\": \"happy\", \"mood\": 0}\n```")
	assert_eq(r.reply, "Selam")
	assert_eq(r.action, "happy")


func test_think_block_is_removed() -> void:
	var r := ResponseParser.parse("<think>Kullanıcı selam verdi, ben de...</think>{\"reply\": \"Merhaba\", \"action\": \"idle\", \"mood\": 0}")
	assert_eq(r.reply, "Merhaba")


func test_unclosed_think_means_no_reply() -> void:
	var r := ResponseParser.parse("<think>uzun uzun düşünüyorum ama token bitti")
	assert_eq(r.reply, "")


func test_unknown_action_becomes_idle() -> void:
	var r := ResponseParser.parse('{"reply": "Hı?", "action": "fly_to_moon"}')
	assert_eq(r.action, "idle")


func test_mood_is_clamped_and_parsed() -> void:
	assert_eq(ResponseParser.parse('{"reply": "a", "mood": 99}').mood, 2)
	assert_eq(ResponseParser.parse('{"reply": "a", "mood": "-1"}').mood, -1)
	assert_eq(ResponseParser.parse('{"reply": "a", "mood": "çok"}').mood, 0)


func test_broken_json_uses_regex() -> void:
	var r := ResponseParser.parse('{"reply": "Bozuk ama okunur", "action": "sad", "mood": ')
	assert_eq(r.reply, "Bozuk ama okunur")
	assert_eq(r.action, "sad")


func test_plain_text_is_reply() -> void:
	var r := ResponseParser.parse("  \"Sadece düz metin.\"  ")
	assert_eq(r.reply, "Sadece düz metin.")
	assert_eq(r.action, "idle")
	assert_false(r.json)


func test_long_reply_is_cut() -> void:
	var r := ResponseParser.parse("a".repeat(1000))
	assert_eq(r.reply.length(), ResponseParser.MAX_REPLY_LENGTH)


func test_empty() -> void:
	assert_eq(ResponseParser.parse("   ").reply, "")


func test_emoji_is_removed() -> void:
	var text := "Merhaba! " + String.chr(0x1F60A) + String.chr(0x2728) + " Hav " + String.chr(0x1F436) + "!"
	var r := ResponseParser.parse(JSON.stringify({"reply": text, "action": "happy", "mood": 1}))
	assert_eq(r.reply, "Merhaba! Hav !")
	assert_eq(ResponseParser.strip_emoji("Çok güzel → evet"), "Çok güzel → evet", "Türkçe harfler ve ok kalmalı")


func test_structured_body() -> void:
	var with := OpenAICompatProvider.build_body("s", [{"role": "user", "content": "x"}], {"model": "m"}, true)
	assert_eq(with.response_format.type, "json_schema")
	var schema: Dictionary = with.response_format.json_schema.schema
	assert_eq(schema.required, ["reply", "action", "mood"])
	var without := OpenAICompatProvider.build_body("s", [], {}, false)
	assert_false(without.has("response_format"))
	assert_false(without.has("model"), "model boşsa gönderilmemeli")


func test_assistant_phrases_are_removed() -> void:
	assert_eq(ResponseParser.strip_assistant_phrases("Hav! Seni gördüm. Size nasıl yardımcı olabilirim?"), "Hav! Seni gördüm.")
	assert_eq(ResponseParser.strip_assistant_phrases("Yay! How can I help you today?"), "Yay!")
	assert_eq(ResponseParser.strip_assistant_phrases("Size nasıl yardımcı olabilirim?"), "",
		"tamamen asistan kalıbıysa boş dönmeli (Pati hazır cümle söyler)")
	assert_eq(ResponseParser.strip_assistant_phrases("Bugün parkta koştum!"), "Bugün parkta koştum!")


func test_model_junk_is_cleaned() -> void:
	assert_eq(ResponseParser.parse("`}<tool_call>Merhaba! `'}`'").reply, "Merhaba!")
	assert_eq(ResponseParser.parse("`").reply, "", "yalnızca artık varsa boş")
	assert_eq(ResponseParser.parse("'Biraz! Ateşi püskürelim. '").reply, "Biraz! Ateşi püskürelim.")
	var cut := ResponseParser.parse('{"action": "idle", "mood": 0, "reply":"Evet, uçabiliyorum ve')
	assert_eq(cut.reply, "Evet, uçabiliyorum ve")


func test_filter_keeps_text_untouched_when_nothing_removed() -> void:
	var t := "Miyav! 'Merhaba Nane!' dedin."
	assert_eq(ResponseParser.strip_assistant_phrases(t), t)

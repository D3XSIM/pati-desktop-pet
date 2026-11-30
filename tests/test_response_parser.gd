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

extends TestCase
## İngilizce arayüz (Lang + EnStrings). Her test dili sonunda Türkçeye geri döndürür.

const PLACEHOLDER := "%(?:[-+ 0#]*\\d*(?:\\.\\d+)?[sdfxXc%])|\\{b\\}"


func _placeholders(text: String) -> Array[String]:
	var out: Array[String] = []
	for m in RegEx.create_from_string(PLACEHOLDER).search_all(text):
		out.append(m.get_string())
	return out


func test_t_in_both_languages() -> void:
	var before := Lang.current()
	Lang.set_language("tr")
	assert_eq(Lang.current(), "tr")
	assert_false(Lang.is_en())
	assert_eq(Lang.t("Kaydet"), "Kaydet", "Türkçede metin aynen kalır")
	Lang.set_language("en")
	assert_true(Lang.is_en())
	assert_eq(Lang.t("Kaydet"), "Save")
	assert_eq(Lang.t("Seviye %d oldum!") % 3, "I reached level 3!")
	assert_eq(Lang.t("model cevabı: sözlükte yok"), "model cevabı: sözlükte yok", "çevirisi olmayan metin aynen kalır")
	assert_eq(str(TranslationServer.translate("Gönder")), "Send", "Godot'nun kendiliğinden çevirisi de çalışır")
	assert_eq(TaskScheduler.describe_schedule({"kind": "daily", "time": "09:00"}), "Every day 09:00")
	assert_eq(PetMemory.relative_time(1000, 1000 + 3 * 86400), "3 days ago")
	Lang.set_language("tr")
	assert_eq(str(TranslationServer.translate("Gönder")), "Gönder", "Türkçeye dönünce çeviri kaldırılır")
	assert_eq(TaskScheduler.describe_schedule({"kind": "daily", "time": "09:00"}), "Her gün 09:00")
	Lang.set_language(before)


func test_resolve() -> void:
	assert_eq(Lang.resolve("tr"), "tr")
	assert_eq(Lang.resolve("en"), "en")
	assert_eq(Lang.resolve("auto"), "tr" if OS.get_locale_language() == "tr" else "en")
	assert_true("language" in Settings.DEFAULTS.general, "ayar varsayılanı")
	assert_eq(str(Settings.DEFAULTS.general.language), "auto")


func test_translations_keep_placeholders() -> void:
	var bad: Array[String] = []
	for key: String in EnStrings.EN:
		var value := str(EnStrings.EN[key])
		if value.is_empty() or _placeholders(key) != _placeholders(value):
			bad.append(key)
	assert_eq(bad, [] as Array[String], "her çeviri anahtarındaki %s/%d/%%/{b} yer tutucularını aynı sırayla taşımalı")
	assert_true(EnStrings.EN.size() > 400, "sözlük dolu")


func test_speech_bubble_shows_english() -> void:
	var b := SpeechBubble.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(b)
	Lang.set_language("en")
	b.show_text("Odak modu kapandı.", 3.0)
	assert_eq(b.get_text(), "Focus mode is off.")
	var w_en := b.get_bubble_rect().size.x
	b.show_text("Bu metin sözlükte yok, olduğu gibi kalır.", 3.0)
	assert_eq(b.get_text(), "Bu metin sözlükte yok, olduğu gibi kalır.", "model cevapları çevrilmez")
	Lang.set_language("tr")
	b.show_text("Odak modu kapandı.", 3.0)
	assert_eq(b.get_text(), "Odak modu kapandı.")
	assert_true(w_en > 0.0 and b.get_bubble_rect().size.x > 0.0, "balon ölçüldü")
	b.queue_free()


func test_pet_phrases_follow_language() -> void:
	var pack := PackLoader.load_pack("kuki")
	var pet := Pet.new()
	pet.pack = pack
	Lang.set_language("en")
	var en_greets: Array = pack.phrases_en.greet
	assert_true(pet.random_phrase("greet") in en_greets, "İngilizcede phrases_en")
	var prompt := Personality.build_system_prompt(pack, PetStats.new(), {})
	assert_true("ALWAYS reply in English" in prompt, "İngilizcede model İngilizce cevaba yönlendirilir")
	assert_true(str(pack.personality_en) in prompt)
	Lang.set_language("tr")
	assert_true(pet.random_phrase("greet") in (pack.phrases.greet as Array), "Türkçede phrases")
	assert_false("ALWAYS reply in English" in Personality.build_system_prompt(pack, PetStats.new(), {}))
	# İngilizcesi olmayan paket Türkçeye düşer
	Lang.set_language("en")
	var tr_only := {"phrases": {"greet": ["Selam!"]}}
	pet.pack = tr_only
	assert_eq(pet.random_phrase("greet"), "Selam!")
	Lang.set_language("tr")
	pet.free()


func test_packs_have_english() -> void:
	for id in ["kuki", "nane"]:
		var pack := PackLoader.load_pack(id)
		assert_eq(str(pack.get("id", "")), id)
		assert_false(str(pack.get("personality_en", "")).is_empty(), "%s: personality_en" % id)
		assert_false(str(pack.get("species_en", "")).is_empty(), "%s: species_en" % id)
		var tr_phrases: Dictionary = pack.get("phrases", {})
		var en: Dictionary = pack.get("phrases_en", {})
		for cat: String in tr_phrases:
			assert_false((en.get(cat, []) as Array).is_empty(), "%s: phrases_en.%s" % [id, cat])

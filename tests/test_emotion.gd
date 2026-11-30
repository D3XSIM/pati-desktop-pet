extends TestCase
## Mesajdaki duyguyu algılama ve Pati'nin tepkisini seçme.


func _emo(text: String) -> String:
	return str(Emotion.detect(text).emotion)


func test_sad_messages() -> void:
	assert_eq(_emo("Bugün köpeğim öldü, çok üzgünüm"), "sad")
	assert_eq(_emo("Sınavdan kaldım, ağlıyorum"), "sad")
	assert_eq(_emo("Kendimi çok yalnız hissediyorum"), "sad")
	assert_eq(_emo("Canım sıkılıyor"), "sad", "canım sıkılıyor sevgi değil")
	assert_eq(_emo("I feel so sad and lonely"), "sad")


func test_happy_love_and_others() -> void:
	assert_eq(_emo("Sınavı geçtim, çok mutluyum!"), "happy")
	assert_eq(_emo("Seni çok seviyorum Kuki"), "love")
	assert_eq(_emo("Hadi dans edelim, müziği aç"), "party")
	assert_eq(_emo("Çok yorgunum, uykum geldi"), "tired")
	assert_eq(_emo("Vay, buna inanamıyorum"), "surprised")
	assert_eq(_emo("Karanlıktan korkuyorum"), "scared")
	assert_eq(_emo("Sen çok aptalsın"), "hurt")


func test_neutral_and_false_friends() -> void:
	assert_eq(_emo("Bugün hava nasıl?"), Emotion.NEUTRAL)
	assert_eq(_emo("Sadece merak ettim"), Emotion.NEUTRAL, "sadece ≠ sad")
	assert_eq(_emo("Susadım, su içeceğim"), Emotion.NEUTRAL, "susadım ≠ sus")
	assert_eq(_emo(""), Emotion.NEUTRAL)


func test_negation_and_priority() -> void:
	assert_eq(_emo("Hiç mutlu değilim"), "sad")
	assert_eq(_emo("Üzgün değilim"), Emotion.NEUTRAL)
	assert_eq(_emo("I am not happy"), "sad")
	assert_eq(_emo("Doğum günümde herkes beni unuttu, yalnızdım"), "sad", "üzücü olan baskın")
	assert_eq(_emo("Seni sevmiyorum"), "hurt")


func test_turkish_capital_i() -> void:
	assert_eq(Emotion.normalize("İYİ GECELER, ÇOK YORGUNUM!"), "iyi geceler çok yorgunum")
	assert_eq(_emo("İYİ GECELER"), "tired")


func test_blend_fixes_small_model_actions() -> void:
	var sad := Emotion.detect("Annem hastalandı, çok üzgünüm")
	var r := Emotion.blend({"reply": "x", "action": "idle", "mood": 0}, sad)
	assert_eq(r.action, "sad", "model kararsızsa duygu kullanılır")
	r = Emotion.blend({"reply": "x", "action": "dance", "mood": 1}, sad)
	assert_eq(r.action, "sad", "üzücü habere dans edilmez")
	assert_true(int(r.mood) <= 0)
	var happy := Emotion.detect("Yaşasın, işe kabul edildim!")
	r = Emotion.blend({"reply": "x", "action": "dance", "mood": 1}, happy)
	assert_eq(r.action, "dance", "uygun hareket korunur")
	r = Emotion.blend({"reply": "x", "action": "happy", "mood": 1}, Emotion.detect("selam"))
	assert_eq(r.action, "happy", "nötr mesajda modele dokunulmaz")


func test_hint_and_lines() -> void:
	assert_true("üzül" in Emotion.prompt_hint(Emotion.detect("çok üzgünüm")))
	assert_eq(Emotion.prompt_hint(Emotion.detect("selam")), "")
	for e: String in Emotion.REACTIONS:
		assert_false(Emotion.line(e).is_empty(), "her duygu için cümle olmalı: " + e)
		assert_true(e in Emotion.PRIORITY, "öncelik listesinde olmalı: " + e)
		assert_true(str(Emotion.REACTIONS[e][0]) in ResponseParser.ALLOWED_ACTIONS, "hareket geçerli olmalı: " + e)


func test_builtin_packs_have_emotion_animations() -> void:
	for id: String in ["kuki", "nane"]:
		var pack := PackLoader.load_pack(id)
		for anim: String in ["sad", "love", "surprised"]:
			assert_true((pack.animations as Dictionary).has(anim), "%s paketinde %s olmalı" % [id, anim])

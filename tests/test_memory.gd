extends TestCase
## Uzun süreli hafıza: bilgiler, notlar, eski konuşmalarda arama.

const DAY := 86400
const NOW := 1_790_000_000      # sabit bir "şimdi" (testler tarihten bağımsız olsun)


func _mem() -> PetMemory:
	return PetMemory.new(temp_path("memory_test.json"))


func test_facts_age_and_city() -> void:
	var m := _mem()
	m.remember_facts("12 yaşındayım ve İzmir'de yaşıyorum")
	assert_eq(int(m.facts.get("age", 0)), 12)
	assert_eq(m.facts.get("city"), "İzmir")
	m.remember_facts("Burada yaşıyorum")
	assert_eq(m.facts.get("city"), "İzmir", "'Burada' şehir değil")


func test_memorable_sentences() -> void:
	assert_eq(PetMemory.memorable_part("Köpeğim hastalandı, çok üzgünüm", "sad"), "Köpeğim hastalandı, çok üzgünüm")
	assert_eq(PetMemory.memorable_part("En sevdiğim renk mavi.", "neutral"), "En sevdiğim renk mavi.")
	assert_eq(PetMemory.memorable_part("Bir kedim var, adı Pamuk.", "neutral"), "Bir kedim var, adı Pamuk.")
	assert_eq(PetMemory.memorable_part("Bugün hava nasıl?", "neutral"), "", "soru not olmaz")
	assert_eq(PetMemory.memorable_part("Selam Kuki", "neutral"), "", "selam not olmaz")
	assert_eq(PetMemory.memorable_part("Seni çok seviyorum", "love"), "", "Pati'ye sevgi sözü not olmaz")
	assert_eq(PetMemory.memorable_part("Merhaba. Pizzayı çok seviyorum!", "neutral"), "Pizzayı çok seviyorum!",
		"yalnızca bilgi taşıyan cümle saklanır")


func test_notes_dedupe_and_limit() -> void:
	var m := _mem()
	assert_true(m.remember_note("En sevdiğim renk mavi", {}, NOW - DAY))
	assert_false(m.remember_note("En sevdiğim renk mavi!", {}, NOW), "aynısı tekrar eklenmez")
	assert_eq(m.notes.size(), 1)
	assert_eq(int(m.notes[0].t), NOW, "tarihi yenilenir")
	for i in PetMemory.MAX_NOTES + 5:
		m.remember_note("Benim %d numaralı defterim var" % i, {}, NOW)
	assert_eq(m.notes.size(), PetMemory.MAX_NOTES)


func test_context_mentions_past_events_with_time() -> void:
	var m := _mem()
	m.remember_facts("13 yaşındayım")
	m.remember_note("Köpeğim Max hastalandı, çok üzgünüm", Emotion.detect("köpeğim hastalandı çok üzgünüm"), NOW - DAY)
	m.add("user", "Köpeğim Max hastalandı, çok üzgünüm", NOW - DAY)
	m.add("assistant", "Çok üzüldüm, umarım iyileşir.", NOW - DAY)
	var ctx := m.build_context("Selam Kuki!", NOW)
	assert_true("13 yaşında" in ctx, ctx)
	assert_true("dün" in ctx and "Max hastalandı" in ctx and "üzgündü" in ctx, ctx)
	assert_true("En son dün konuştunuz" in ctx, ctx)


func test_relevant_notes_are_picked() -> void:
	var m := _mem()
	m.remember_note("Pizzayı çok seviyorum", {}, NOW - 10 * DAY)
	for i in 8:
		m.remember_note("Benim %d. kalemim var" % i, {}, NOW - DAY)
	var picked := m.pick_notes("Bugün akşam pizza yedim", 3)
	var texts: Array = picked.map(func(n: Dictionary) -> String: return n.text)
	assert_true("Pizzayı çok seviyorum" in texts, "eski ama ilgili not seçilmeli: %s" % [texts])


func test_search_old_history() -> void:
	var m := _mem()
	m.add("user", "Yarın matematik sınavım var", NOW - 5 * DAY)
	m.add("assistant", "Başarılar, sen yaparsın!", NOW - 5 * DAY)
	for i in PetMemory.PROMPT_HISTORY:
		m.add("user" if i % 2 == 0 else "assistant", "sohbet %d" % i, NOW)
	var found := m.search_history("Matematik sınavından 90 aldım!", 2)
	assert_eq(found.size(), 1)
	assert_eq(found[0].user, "Yarın matematik sınavım var")
	assert_eq(found[0].reply, "Başarılar, sen yaparsın!")
	assert_true("5 gün önce" in m.build_context("Matematik sınavından 90 aldım!", NOW))


func test_recall_question_uses_more_notes() -> void:
	var m := _mem()
	for i in 10:
		m.remember_note("Benim %d. oyuncağım var" % i, {}, NOW - DAY)
	var normal := m.build_context("selam", NOW).count("oyuncağım")
	var recall := m.build_context("Benim hakkımda neleri hatırlıyorsun?", NOW).count("oyuncağım")
	assert_eq(normal, PetMemory.PROMPT_NOTES)
	assert_eq(recall, PetMemory.RECALL_NOTES)


func test_empty_memory_adds_nothing() -> void:
	assert_eq(_mem().build_context("selam", NOW), "")


func test_relative_time() -> void:
	assert_eq(PetMemory.relative_time(NOW - 60, NOW), "az önce")
	assert_eq(PetMemory.relative_time(NOW - DAY, NOW), "dün")
	assert_eq(PetMemory.relative_time(NOW - 3 * DAY, NOW), "3 gün önce")
	assert_eq(PetMemory.relative_time(NOW - 15 * DAY, NOW), "2 hafta önce")
	assert_eq(PetMemory.relative_time(0, NOW), "", "eski dosyalarda zaman yok")


func test_save_load_keeps_notes_and_old_files_work() -> void:
	var path := temp_path("memory_v2.json")
	var m := PetMemory.new(path)
	m.add("user", "selam", NOW)
	m.remember_note("En sevdiğim renk mavi", {}, NOW)
	m.facts["age"] = 12
	m.save()
	var n := PetMemory.new(path)
	n.load_memory()
	assert_eq(n.notes.size(), 1)
	assert_eq(int(n.history[0].t), NOW)
	assert_eq(int(n.facts.age), 12)
	# Eski (v1) dosya: zaman damgası ve not yok
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string('{"history": [{"role": "user", "content": "eski"}], "facts": {"user_name": "Ada"}}')
	f.close()
	var o := PetMemory.new(path)
	o.load_memory()
	assert_eq(o.history.size(), 1)
	assert_eq(int(o.history[0].t), 0)
	assert_eq(o.notes.size(), 0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_ordinal_numbers_do_not_split_sentences() -> void:
	assert_eq(PetMemory.memorable_part("5. sınıfa gidiyorum ve okulum çok güzel", "neutral"),
		"5. sınıfa gidiyorum ve okulum çok güzel")


func test_recall_answer_quotes_matching_note() -> void:
	var m := _mem()
	m.remember_note("Bir kedim var, adı Pamuk.", {}, NOW - 3 * DAY)
	m.remember_note("En sevdiğim renk mavi", {}, NOW - DAY)
	assert_eq(m.recall_answer("Kedimin adı neydi, hatırlıyor musun?", NOW),
		"Hatırlıyorum! 3 gün önce \"Bir kedim var, adı Pamuk\" demiştin.")
	var general := m.recall_answer("Benim hakkımda neleri hatırlıyorsun?", NOW)
	assert_true("Pamuk" in general and "mavi" in general, general)
	assert_eq(m.recall_answer("Bugün hava nasıl?", NOW), "", "hatırlama sorusu değil")
	assert_true(m.mentions_memory("Pamuk çok tatlı bir kedi!", "Kedimi hatırlıyor musun?"))
	assert_false(m.mentions_memory("Hiçbir şey hatırlamıyorum.", "Kedimi hatırlıyor musun?"))


func test_follow_up_asks_once_after_a_break() -> void:
	var m := _mem()
	m.add("user", "Yarın sınavım var, korkuyorum", NOW - DAY)
	m.remember_note("Yarın sınavım var, korkuyorum", Emotion.detect("Yarın sınavım var, korkuyorum"), NOW - DAY)
	assert_eq(m.follow_up(NOW - DAY + 60), "", "ara vermeden sormaz")
	var q := m.follow_up(NOW)
	assert_true(q.begins_with("Dün bana") and "korkuyorum" in q and "nasılsın" in q, q)
	assert_eq(m.follow_up(NOW), "", "aynı şeyi bir kez sorar")


func test_sessions_split_and_link() -> void:
	var m := _mem()
	var d1 := NOW - 3 * DAY
	m.add("user", "Kedim Pamuk bugün hastalandı", d1)
	m.add("assistant", "Geçmiş olsun!", d1 + 30)
	m.add("user", "Matematik ödevim çok zor", NOW - 2 * DAY)
	m.add("assistant", "Birlikte çözeriz!", NOW - 2 * DAY + 30)
	m.add("user", "Pamuk iyileşti, kedim artık oynuyor", NOW - 600)
	m.add("assistant", "Yaşasın!", NOW - 590)
	var all := m.sessions()
	assert_eq(all.size(), 3, "farklı günler ayrı sohbet")
	assert_eq(all[0].title, "Kedim Pamuk bugün hastalandı")
	assert_eq(int(all[2].count), 2)
	var rel := m.related_sessions(all, 2)
	assert_eq(rel.size(), 1, "yalnızca kedi sohbeti ilgili")
	assert_eq(int(rel[0].index), 0)
	assert_eq(m.search_sessions(all, "ödev"), [1] as Array[int])
	assert_eq(m.search_sessions(all, "pamuk").size(), 2)
	assert_true(PetMemory.session_label(NOW - 600, NOW).begins_with("Bugün"))
	assert_true(PetMemory.session_label(NOW - DAY, NOW).begins_with("Dün"))


func test_remind_is_not_recall() -> void:
	assert_true(PetMemory.is_recall("Sana ne anlatmıştım, hatırlıyor musun?"))
	assert_true(PetMemory.is_recall("Adımı hatırla"))
	assert_false(PetMemory.is_recall("10 dakika sonra su içmeyi hatırlat"), "hatırlat = hatırlatıcı, hafıza sorusu değil")
	assert_false(PetMemory.is_recall("Her gün 9'da ilacımı hatırlatır mısın"))
	assert_false(PetMemory.is_recall("Hatırlatıcılarımı listele"))

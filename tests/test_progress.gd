extends TestCase
## Seviye, XP, başarımlar ve gardırop.


func test_levels() -> void:
	assert_eq(PetProgress.level_for(0), 1)
	assert_eq(PetProgress.level_for(49), 1)
	assert_eq(PetProgress.level_for(50), 2)
	assert_eq(PetProgress.level_for(3000), 10)
	assert_eq(PetProgress.level_for(3800), 11, "10'dan sonra her seviye 800 XP")
	assert_eq(PetProgress.xp_for(11), 3800)


func test_record_levels_up_and_unlocks() -> void:
	var p := PetProgress.new()
	var ups: Array = []
	var ach: Array[String] = []
	p.leveled_up.connect(func(l: int, items: Array) -> void: ups.append([l, items]))
	p.achievement_unlocked.connect(func(id: String, _t: String) -> void: ach.append(id))
	assert_true(p.is_unlocked("fiyonk"), "fiyonk baştan açık")
	assert_false(p.is_unlocked("cicek"))
	p.record("chat")
	assert_true("ilk_sohbet" in ach)
	for i in 12:
		p.record("chat")          # 13 × 4 = 52 XP → seviye 2
	assert_eq(p.level(), 2)
	assert_eq(ups.size(), 1)
	assert_eq(ups[0], [2, ["cicek"]])
	assert_true(p.is_unlocked("cicek"))
	assert_eq(p.count("chats"), 13)


func test_daily_visit_and_save() -> void:
	var p := PetProgress.new()
	p.visit("2026-11-30")
	p.visit("2026-11-30")
	p.visit("2026-12-01")
	assert_eq(p.count("days"), 2, "aynı gün iki kez sayılmaz")
	var q := PetProgress.from_dict(p.to_dict())
	assert_eq(q.xp, p.xp)
	assert_eq(q.count("days"), 2)
	assert_eq(q.last_day, "2026-12-01")


func test_head_detection_and_accessory() -> void:
	var pack := PackLoader.load_pack("kuki")
	var frames: SpriteFrames = pack.frames
	var h := SpritePetView.head_of(frames.get_frame_texture("idle", 0))
	assert_true(h.z > 30.0, "baş genişliği bulunmalı: %s" % h)
	assert_true(h.y > 5.0 and h.y < 40.0, "baş üstte olmalı: %s" % h)
	assert_true(h.x > 30.0 and h.x < 66.0, "baş ortada olmalı: %s" % h)
	var v := SpritePetView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.setup(pack, 3)
	v.set_accessory("tac")
	assert_true(v._acc != null and v._acc.visible)
	# Koşma kareleri beresiz; her karenin baş noktası paketten gelir ve aksesuar koşarken de takılı kalır
	assert_eq(int(pack.animations.walk.frames), 8, "8 karelik koşma")
	var heads: Array = pack.animations.walk.heads
	assert_eq(heads.size(), 8, "her karenin baş noktası var")
	var points := SpritePetView.head_points(pack)
	assert_eq(points["walk:0"], Vector3(float(heads[0][0]), float(heads[0][1]), 1.0))
	assert_false(points.has("idle:0"), "baş noktası olmayan animasyonda baş pozdan bulunur")
	v.play(&"walk")
	assert_true(v._acc.visible, "koşarken aksesuar görünmeli")
	var y_walk := v._acc.position.y
	v.play(&"idle")
	assert_true(v._acc.visible, "durunca da aksesuar görünmeli")
	assert_true(absf(v._acc.position.y - y_walk) > 0.0, "koşarken aksesuar koşu karesindeki başa göre yerleşir")
	v.set_accessory("")
	assert_true(v._acc == null, "çıkarılınca silinmeli")
	v.set_accessory("olmayan")
	assert_true(v._acc == null)
	v.queue_free()


func test_noel_outfit() -> void:
	var pack := PackLoader.load_pack("kuki")
	var frames: SpriteFrames = pack.frames
	for a in ["idle", "walk", "wave", "sleep", "sad", "think", "crouch", "talk", "look", "sit", "blink", "love"]:
		assert_true(frames.has_animation("noel_" + a), "noel_" + a)
	assert_eq(frames.get_frame_count("noel_walk"), 8)
	assert_true(SaveManager.progress.is_unlocked("noel") or SaveManager.progress.level() < 1, "Noel kıyafeti 1. seviyede açık")
	var v := SpritePetView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.setup(pack, 2)
	v.set_accessory("noel")
	assert_eq(v.outfit, "noel")
	assert_eq(String(v._sprite.animation), "noel_idle", "giyince hemen kıyafetli poz")
	assert_eq(v.anim, &"idle", "mantıksal animasyon adı değişmez")
	assert_false(v._acc.visible, "kıyafetli çizimde şapka üstten takılmaz")
	v.play(&"walk")
	assert_eq(String(v._sprite.animation), "noel_walk")
	v.play(&"happy")
	assert_eq(String(v._sprite.animation), "happy", "çizimi olmayan hareket normal oynar")
	assert_true(v._acc.visible, "o zaman Noel şapkası üstten takılır")
	v.set_accessory("tac")
	assert_eq(v.outfit, "", "başka aksesuar takınca kıyafet çıkar")
	v.play(&"idle")
	assert_eq(String(v._sprite.animation), "idle")
	v.set_accessory("noel")
	v.set_accessory("")
	assert_eq(v.outfit, "")
	assert_eq(String(v._sprite.animation), "idle", "çıkarınca normal poza döner")
	v.queue_free()


func test_noel_outfit_nane() -> void:
	var pack := PackLoader.load_pack("nane")
	var frames: SpriteFrames = pack.frames
	for a in ["idle", "walk", "wave", "sleep", "sad", "think", "crouch", "talk", "look", "sit", "blink", "love"]:
		assert_true(frames.has_animation("noel_" + a), "nane noel_" + a)
	assert_eq(frames.get_frame_count("noel_walk"), 8)
	var v := SpritePetView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.setup(pack, 2)
	v.set_accessory("noel")
	v.play(&"walk")
	assert_eq(String(v._sprite.animation), "noel_walk", "Nane de Noel kıyafetiyle koşar")
	v.play(&"surprised")
	assert_eq(String(v._sprite.animation), "surprised")
	assert_true(v._acc.visible, "çizimi olmayan harekette şapka üstten")
	v.queue_free()

extends TestCase
## Görsellerden paket üretimi (PackBuilder) ve Karakter Oluşturucu penceresi.

const ORANGE := Color8(240, 150, 70)
const DARK := Color8(60, 30, 40)
const BLUSH := Color8(255, 140, 160)


## 200x240, beyaz arka plan üzerinde konturlu turuncu bir yumurta (yumuşak kenarsız).
func _painted_blob() -> Image:
	var img := Image.create_empty(200, 240, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	var c := Vector2(100, 130)
	for y in 240:
		for x in 200:
			var d := pow((x - c.x) / 60.0, 2) + pow((y - c.y) / 85.0, 2)
			if d <= 1.0:
				img.set_pixel(x, y, DARK if d > 0.85 else ORANGE)
	for y in range(100, 112):
		for x in range(120, 130):
			img.set_pixel(x, y, DARK)   # göz
	return img


## 20x24 gerçek boyutlu piksel art: beyaz arka plan, konturlu gövde, göz ve allık.
func _small_art() -> Image:
	var img := Image.create_empty(20, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for y in range(3, 22):
		for x in range(3, 17):
			var edge := y == 3 or y == 21 or x == 3 or x == 16
			img.set_pixel(x, y, DARK if edge else ORANGE)
	img.set_pixel(11, 8, DARK)
	img.set_pixel(12, 8, DARK)
	img.set_pixel(13, 11, BLUSH)
	return img


func _upscaled_art() -> Image:
	var img := _small_art()
	img.resize(200, 240, Image.INTERPOLATE_NEAREST)
	return img


func _colors(img: Image) -> Dictionary:
	var seen := {}
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				seen[c.to_html()] = true
	return seen


func _hard_alpha(img: Image) -> bool:
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x, y).a
			if a != 0.0 and a != 1.0:
				return false
	return true


func _remove_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_remove_dir(dir.path_join(d))
	DirAccess.remove_absolute(dir)


func test_slug() -> void:
	assert_eq(PackBuilder.slug("Pamuk Şeker"), "pamuk-seker")
	assert_eq(PackBuilder.slug("Kuki 2"), "kuki-2")
	assert_eq(PackBuilder.slug("  Çılgın   İğne Göz! "), "cilgin-igne-goz")
	assert_eq(PackBuilder.slug("???"), "karakter", "boş kalırsa varsayılan ad")


func test_painted_image_to_pixel_art() -> void:
	var out := PackBuilder.to_pixel_art(_painted_blob())
	assert_true(out != null, "karakter bulunmalı")
	if out == null:
		return
	assert_eq(out.get_height(), 80, "hedef boy")
	assert_true(out.get_width() >= 50 and out.get_width() <= 64, "en-boy oranı korunmalı (%d)" % out.get_width())
	assert_eq(out.get_pixel(0, 0).a, 0.0, "köşe saydam (arka plan silindi)")
	assert_eq(out.get_pixel(out.get_width() - 1, out.get_height() - 1).a, 0.0)
	assert_eq(out.get_pixel(int(out.get_width() / 2.0), int(out.get_height() / 2.0)).a, 1.0, "orta dolu")
	assert_true(_hard_alpha(out), "yarı saydam piksel olmamalı")
	var colors := _colors(out)
	assert_true(colors.size() >= 2 and colors.size() <= 4, "az renk (%d)" % colors.size())
	assert_false(colors.has(Color.WHITE.to_html()), "beyaz arka plan kalmamalı")

	# Aynı çerçevede yarı boyda çizilmiş bir poz, oturuyor ölçeğiyle çevrilince de yarı boyda kalır.
	var half := _painted_blob()
	half.resize(100, 120, Image.INTERPOLATE_NEAREST)
	var canvas := Image.create_empty(200, 240, false, Image.FORMAT_RGB8)
	canvas.fill(Color.WHITE)
	canvas.blit_rect(half, Rect2i(0, 0, 100, 120), Vector2i(50, 110))
	var scale := PackBuilder.relative_scale(out, canvas)
	assert_almost(scale, 171.0 / 80.0, 0.1, "oturuyor ölçeği")
	var small := PackBuilder.to_pixel_art(canvas, 80, scale)
	assert_true(small != null and absi(small.get_height() - 40) <= 2, "aynı ölçek (%s)" % [small.get_size() if small else null])
	assert_eq(PackBuilder.to_pixel_art(canvas).get_height(), 80, "ölçek verilmezse kendi boyuna göre")


func test_upscaled_pixel_art_is_restored() -> void:
	var big := _upscaled_art()
	assert_almost(PackBuilder.detect_period(big), 10.0, 0.3, "ızgara adımı")
	assert_eq(PackBuilder.detect_period(_painted_blob()), 0.0, "düz çizim piksel art sayılmamalı")
	var out := PackBuilder.to_pixel_art(big)
	assert_true(out != null)
	if out == null:
		return
	assert_eq(out.get_size(), Vector2i(14, 19), "gerçek boyut (kırpılmış)")
	if out.get_size() != Vector2i(14, 19):
		return
	var small := _small_art()
	var same := true
	for y in out.get_height():
		for x in out.get_width():
			var a := out.get_pixel(x, y)
			var b := small.get_pixel(x + 3, y + 3)
			if a.a < 1.0 or absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.05:
				same = false
	assert_true(same, "renkler aynen korunmalı")
	assert_eq(_colors(out).size(), 3)
	# Zaten küçük ve saydam bir poz olduğu gibi kalır.
	var again := PackBuilder.prepare_poses({"oturuyor": out})
	assert_eq((again.oturuyor as Image).get_size(), out.get_size())


func test_build_pack() -> void:
	var sit := PackBuilder.to_pixel_art(_upscaled_art())
	var happy := PackBuilder.to_pixel_art(_painted_blob())
	var info := {"name": "Deneme Kuki", "species": "yumurta", "personality": "", "author": "test"}
	var result := PackBuilder.build(info, {"oturuyor": sit, "seviniyor": happy, "bilinmeyen": sit})
	assert_true(bool(result.ok), str(result.get("error", "")))
	if not result.ok:
		return
	var pet: Dictionary = result.pet_json
	assert_eq(pet.id, "deneme-kuki")
	assert_eq(PackLoader.validate(pet), [] as Array[String], "pet.json geçerli olmalı")
	var anims: Dictionary = pet.animations
	for a in ["idle", "blink", "look", "walk", "crouch", "jump", "fall", "dragged", "sit", "sleep", "happy",
			"talk", "dance", "think", "wave", "sad", "love", "surprised", "read", "listen"]:
		assert_true(anims.has(a), a + " animasyonu")
	assert_eq(anims.size(), 20)
	assert_eq(pet.frame_size, [96, 96])
	assert_eq(pet.anchor, [48, 91])
	assert_true("Deneme Kuki" in str(pet.phrases.greet), "selamda ad geçmeli")
	for cat in ["greet", "hungry", "fed", "petted", "play", "sleepy", "wake", "happy", "sad", "bored", "poke", "thrown", "no_brain"]:
		assert_false((pet.phrases.get(cat, []) as Array).is_empty(), cat)
	assert_true("Deneme Kuki" in str(pet.personality), "boş kişilik için varsayılan tanım")

	var sheet: Image = result.sheet
	assert_eq(sheet.get_size(), Vector2i(6 * 96, 20 * 96))
	# idle: ayaklar çapada, gölge yarı saydam, poz ortalı.
	var idle_row := int(anims.idle.row)
	var foot := sheet.get_pixel(48, idle_row * 96 + 91)
	assert_eq(foot.a, 1.0, "poz çapaya basmalı")
	var shadow := sheet.get_pixel(48 + 3, idle_row * 96 + 93)
	assert_true(shadow.a > 0.1 and shadow.a < 0.5, "yumuşak gölge (%s)" % shadow)
	# sleep: zzz efekti çizilmiş olmalı (uyuyor pozu yok → oturuyor kullanılır).
	assert_true(_row_has_color(sheet, int(anims.sleep.row), 1, Color.html("a9b8ff")), "zzz efekti")
	assert_true(_row_has_color(sheet, int(anims.happy.row), 0, Color.html("ff5a7a")), "kalp efekti")
	assert_true(_row_has_color(sheet, int(anims.dance.row), 0, Color8(95, 211, 198)), "kulaklık")
	# walk: yürüyor pozu yok → oturuyor pozu zıplar (2. kare 2 piksel yukarıda).
	var walk_row := int(anims.walk.row)
	assert_eq(sheet.get_region(Rect2i(0, walk_row * 96, 96, 96)).get_used_rect().position.y - 2,
		sheet.get_region(Rect2i(96, walk_row * 96, 96, 96)).get_used_rect().position.y, "yürürken zıplar")

	var missing := PackBuilder.build(info, {"seviniyor": happy})
	assert_false(bool(missing.ok), "oturuyor pozu zorunlu")
	assert_false(bool(PackBuilder.build({"name": ""}, {"oturuyor": sit}).ok), "ad zorunlu")


func _row_has_color(sheet: Image, row: int, frame: int, color: Color) -> bool:
	for y in 96:
		for x in 96:
			if sheet.get_pixel(frame * 96 + x, row * 96 + y).is_equal_approx(color):
				return true
	return false


func test_save_pack_loads() -> void:
	var result := PackBuilder.build({"name": "Deneme Kaydet"}, {"oturuyor": _upscaled_art()})
	assert_true(bool(result.ok), "büyük görsel build içinde de çevrilmeli")
	var dir := temp_path("packs/deneme-kaydet")
	assert_eq(PackBuilder.save_pack(result, dir), "")
	assert_true(FileAccess.file_exists(dir.path_join("pet.json")))
	assert_true(FileAccess.file_exists(dir.path_join("sprites.png")))
	var pack := PackLoader.load_pack_from_dir(dir)
	assert_false(pack.is_empty(), "kaydedilen paket yüklenmeli")
	if not pack.is_empty():
		var frames: SpriteFrames = pack.frames
		for anim in ["idle", "walk", "sleep", "wave", "dragged", "fall", "crouch", "jump"]:
			assert_true(frames.has_animation(anim), anim)
		assert_eq(frames.get_frame_count("read"), 6)
		var used: Rect2 = pack.used_rect
		assert_true(used.size.x > 10 and used.size.x <= 96, "dolu alan (%s)" % used)
	assert_true(PackBuilder.save_pack({"ok": false, "error": "x"}, dir) == "x", "hatalı sonuç kaydedilmez")
	_remove_dir(temp_path("packs"))


func test_character_creator() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var c := CharacterCreator.new()
	tree.root.add_child(c)
	c.packs_dir = temp_path("creator_packs")
	c.open()
	assert_true(c.visible)
	var created: Array[String] = []
	c.pack_created.connect(func(id: String) -> void: created.append(id))

	c._name.text = "Deneme Pamuk"
	assert_false(bool(c.create_pack().ok), "poz yokken oluşturulmaz")
	assert_eq(c.set_pose_image("oturuyor", _painted_blob()), "")
	assert_eq(c.set_pose_image("yuruyor", _upscaled_art()), "")
	assert_eq(c.get_pose("yuruyor").get_size(), Vector2i(14, 19))
	assert_true(c._preview.texture != null, "önizleme çizilmeli")
	var blank := Image.create_empty(50, 50, false, Image.FORMAT_RGB8)
	blank.fill(Color.WHITE)
	assert_false(c.set_pose_image("uyuyor", blank).is_empty(), "boş görsel reddedilir")

	var r := c.create_pack()
	assert_true(bool(r.ok), str(r.get("error", "")))
	assert_eq(str(r.get("id")), "deneme-pamuk")
	assert_eq(created, ["deneme-pamuk"] as Array[String])
	assert_true("hazır" in c._status.text)
	assert_false(PackLoader.load_pack_from_dir(c.packs_dir.path_join("deneme-pamuk")).is_empty())

	var again := c.create_pack()
	assert_false(bool(again.ok), "var olan klasörün üzerine sormadan yazılmaz")
	assert_true(bool(again.get("exists", false)))
	assert_true(bool(c.create_pack(true).ok), "onaylanınca üzerine yazılır")

	c._name.text = "Kuki"
	assert_false(bool(c.create_pack(true).ok), "yerleşik karakterin kimliği kullanılamaz")

	c.hide()
	c.queue_free()
	_remove_dir(temp_path("creator_packs"))

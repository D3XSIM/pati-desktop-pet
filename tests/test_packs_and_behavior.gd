extends TestCase
## Paketler (2D sprite ve 3D voxel), görüntüleyiciler ve davranış seçimi.

const BUILTIN := ["kuki", "nane"]
const PIXEL_EXAMPLES := ["kedi", "tilki", "penguen", "kurbaga", "uzayli"]
const VOXEL_EXAMPLES := ["kedi-3d", "tilki-3d", "penguen-3d", "kurbaga-3d", "uzayli-3d"]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func test_builtin_packs_are_listed() -> void:
	var ids := PackLoader.list_packs().map(func(p: Dictionary) -> String: return p.id)
	for id in BUILTIN:
		assert_true(id in ids, id + " paketi bulunmalı")


func test_builtin_sprite_packs_load() -> void:
	for id in BUILTIN:
		var pack := PackLoader.load_pack(id)
		assert_eq(str(pack.get("id")), id, id + " yüklenmeli")
		if pack.is_empty():
			continue
		assert_eq(pack.type, "sprite")
		var frames: SpriteFrames = pack.frames
		for anim in pack.animations:
			assert_eq(frames.get_frame_count(anim), int(pack.animations[anim].frames), "%s/%s kare sayısı" % [id, anim])
		for anim in ["idle", "walk", "sleep", "wave", "dragged", "fall", "crouch", "jump"]:
			assert_true(frames.has_animation(anim), "%s: %s animasyonu" % [id, anim])
		var used: Rect2 = pack.used_rect
		assert_true(used.size.x > 30 and used.size.x <= 96, "%s: dolu alan makul (%s)" % [id, used])
		for cat in ["greet", "fed", "no_brain"]:
			assert_false(pack.phrases.get(cat, []).is_empty(), "%s: '%s' cümleleri" % [id, cat])


func test_pixel_examples_load() -> void:
	for id in PIXEL_EXAMPLES:
		var pack := PackLoader.load_pack_from_dir("res://examples/pixel/" + id)
		assert_false(pack.is_empty(), id + " örneği yüklenmeli")
		if not pack.is_empty():
			assert_eq(pack.type, "sprite")
			assert_true((pack.frames as SpriteFrames).has_animation("idle"), id)


func test_only_mascots_are_builtin() -> void:
	var ids := PackLoader.list_packs().map(func(p: Dictionary) -> String: return p.id)
	for id in PIXEL_EXAMPLES:
		assert_false(id in ids, id + " varsayılan olarak yüklenmemeli")


func test_voxel_examples_load() -> void:
	for id in VOXEL_EXAMPLES:
		var pack := PackLoader.load_pack_from_dir("res://examples/voxel/" + id)
		assert_false(pack.is_empty(), id + " yüklenmeli")
		if not pack.is_empty():
			assert_eq(pack.type, "voxel")
			assert_true(pack.palette_colors.get("f") is Color)


func test_validate_sprite() -> void:
	var good := {"type": "sprite", "frame_size": [96, 96], "animations": {"idle": {"row": 0, "frames": 2}}}
	assert_eq(PackLoader.validate(good).size(), 0)
	assert_true(PackLoader.validate({"type": "sprite", "animations": {"walk": {"row": 0, "frames": 1}}}).size() > 0, "idle eksik")
	assert_true(PackLoader.validate({"type": "sprite", "animations": {"idle": {"row": 0, "frames": 0}}}).size() > 0, "0 kare")
	assert_true(PackLoader.validate({"type": "baska"}).size() > 0, "bilinmeyen tür")


func test_validate_voxel() -> void:
	var good := {
		"type": "voxel", "palette": {"f": "#ff0000"},
		"parts": {"body": {"boxes": [[0, 0, 0, 1, 1, 1, "f"]]}, "head": {"parent": "body", "boxes": []}},
	}
	assert_eq(PackLoader.validate(good).size(), 0, "geçerli paket")
	var no_head := good.duplicate(true)
	no_head.parts.erase("head")
	assert_true(PackLoader.validate(no_head).size() > 0, "kafa eksik")
	var bad_color := good.duplicate(true)
	bad_color.parts.body.boxes = [[0, 0, 0, 1, 1, 1, "x"]]
	assert_true(PackLoader.validate(bad_color).size() > 0, "palette olmayan renk")
	var cycle := good.duplicate(true)
	cycle.parts.body["parent"] = "head"
	assert_true(PackLoader.validate(cycle).size() > 0, "döngü")


func test_voxel_box_winding() -> void:
	var mesh := VoxelMesh.build([[0, 0, 0, 2, 3, 4, "f"]], {"f": Color.RED})
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	assert_eq(verts.size(), 36)
	var wrong := 0
	for i in range(0, verts.size(), 3):
		if (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i]).dot(normals[i]) >= 0.0:
			wrong += 1
	assert_eq(wrong, 0, "tüm üçgenler dışa bakmalı")


func test_sprite_view() -> void:
	var view := SpritePetView.new()
	_tree().root.add_child(view)
	view.setup(PackLoader.load_pack("kuki"), 2)
	var r := view.content_rect
	assert_true(r.size.x > 60 and r.size.y > 60, "görünür alan (%s)" % r)
	assert_true(r.position.y < 0.0 and r.end.y >= 0.0, "ayak noktası alanın altında")
	view.play(&"wave")
	assert_eq(view.anim, &"wave")
	view.play(&"yok_boyle")
	assert_eq(view.anim, &"idle")
	view.set_pixel_scale(4)
	assert_almost(view.content_rect.size.x / r.size.x, 2.0, 0.01)
	view.queue_free()


func test_voxel_view_plays_every_animation() -> void:
	for id in ["kedi-3d", "penguen-3d"]:
		var view := VoxelPetView.new()
		_tree().root.add_child(view)
		view.setup(PackLoader.load_pack_from_dir("res://examples/voxel/" + id), 2)
		assert_true(view.content_rect.size.x > 20, id)
		for anim in VoxelPetView.ANIMATIONS:
			view.play(anim)
			view._process(0.2)
		view.queue_free()


func test_idle_choice() -> void:
	assert_eq(PetIdleState.choose_next(true, "sleepy", 0.9, true), "sleep")
	assert_eq(PetIdleState.choose_next(true, "content", 0.9, false), "walk")
	assert_eq(PetIdleState.choose_next(true, "content", 0.9, true), "idle")
	assert_eq(PetIdleState.choose_next(true, "content", 0.1, true), "sit")
	assert_eq(PetIdleState.choose_next(false, "content", 0.1, false), "walk")
	assert_eq(PetIdleState.choose_next(false, "content", 0.75, false), "jump")
	assert_eq(PetIdleState.choose_next(false, "sad", 0.75, false), "idle", "üzgünken zıplamaz")

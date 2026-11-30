class_name VoxelPetView
extends PetView
## Voxel (küp küp) 3D karakteri izometrik açıdan bir SubViewport'ta çizer.
## pixel_size = 1 → temiz, keskin voxel görünümü; 2-4 → daha iri pikselli "piksel art" görünüm.
## Kontur (outline) isteğe bağlıdır.
##
## - Parçalar (gövde, kafa, kulaklar, bacaklar, kuyruk) paketteki kutu listelerinden üretilir.
## - Animasyonlar prosedüreldir (kodla): her karede parçaların açıları hesaplanır.
## - Görüntü saniyede `fps` kez güncellenir. Bu hem piksel art'a özgü "kare kare"
##   hissi verir hem de bilgisayarı yormaz (uyurken daha da yavaşlar).
## - Konumun (0, 0) noktası karakterin ayaklarıdır.

const ANIMATIONS: Array[StringName] = [
	&"idle", &"blink", &"look", &"walk", &"crouch", &"jump", &"fall", &"dragged",
	&"sit", &"sleep", &"happy", &"sad", &"talk", &"dance", &"think",
]
const ONE_SHOT := {&"blink": 0.2}
const SIDE_ANIMS: Array[StringName] = [&"walk", &"crouch", &"jump", &"fall"]
const OUTLINE_SHADER := preload("res://scripts/pet/voxel/outline.gdshader")
const GLYPHS := {
	"heart": [".h.h.", "hhhhh", ".hhh.", "..h.."],
	"zed": ["zzzz", "..z.", ".z..", "zzzz"],
	"note": ["..nn", "..n.", "..n.", "nnn.", "nnn."],
	"dot": ["gg", "gg"],
	"tear": ["q", "q"],
}
const FX_COLORS := {
	"h": Color("ff4d6d"), "z": Color("9fb4ff"), "n": Color("7bd3ff"), "g": Color("c8c8d8"), "q": Color("6ec6ff"),
}
const ANIM_FX := {&"sleep": "zed", &"happy": "heart", &"dance": "note", &"think": "dot", &"sad": "tear"}
const FX_LIFETIME := 1.4

## 1 = tam çözünürlük, 2+ = görüntü bu kadar küçük çizilip büyütülür (iri pikseller).
var pixel_size := 1
var outline := false

var _viewport: SubViewport
var _display: Sprite2D
var _camera: Camera3D
var _world: Node3D
var _model: Node3D
var _fx_root: Node3D
var _parts := {}
var _rest := {}
var _eyes: Array[Dictionary] = []
var _mouth := {}
var _blush: Array[MeshInstance3D] = []
var _face := {}
var _cam_cfg := {}
var _anchor := Vector2.ZERO
var _content_px := Rect2()
var _render_size := Vector2i(48, 48)   # karakterin ölçek 1'deki ekran boyutu
var _t := 0.0
var _anim_t := 0.0
var _accum := 0.0
var _yaw := 0.0
var _look_now := Vector2.ZERO
var _fx_timer := 0.0
var _fx_live: Array[Dictionary] = []
var _glyph_meshes := {}
var _box_mesh := BoxMesh.new()
var _voxel_mat: StandardMaterial3D
var _palette := {}


func setup(pack: Dictionary, scale: int, pixel := 1, with_outline := false) -> void:
	_clear()
	pixel_scale = maxi(1, scale)
	pixel_size = clampi(pixel, 1, 8)
	outline = with_outline
	var rs: Array = pack.get("render_size", [48, 48])
	_render_size = Vector2i(int(rs[0]), int(rs[1]))
	_cam_cfg = pack.get("camera", {})
	_face = pack.get("face", {})
	_palette = pack.get("palette_colors", {})
	_box_mesh.size = Vector3.ONE

	_viewport = SubViewport.new()
	_viewport.size = _viewport_size()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)

	_world = Node3D.new()
	_viewport.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.98, 1.0)
	env.ambient_light_energy = float(_cam_cfg.get("ambient", 0.62))
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 28, 0)    # üstten ve soldan: üst yüz açık, sağ yan koyu
	sun.light_energy = float(_cam_cfg.get("sun", 0.55))
	_world.add_child(sun)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = float(_cam_cfg.get("size", 24))
	_camera.near = 1.0
	_camera.far = 200.0
	_world.add_child(_camera)
	var target := Vector3(0, float(_cam_cfg.get("target_y", 9)), 0)
	var pitch := deg_to_rad(float(_cam_cfg.get("pitch", -30)))
	_camera.position = target + Vector3(0, -sin(pitch), cos(pitch)) * 60.0
	_camera.look_at(target, Vector3.UP)
	_camera.current = true

	_voxel_mat = StandardMaterial3D.new()
	_voxel_mat.vertex_color_use_as_albedo = true
	_voxel_mat.vertex_color_is_srgb = true
	_voxel_mat.roughness = 1.0
	_voxel_mat.metallic_specular = 0.0

	_model = Node3D.new()
	_world.add_child(_model)
	_build_parts(pack.get("parts", {}))
	_build_face()
	_fx_root = Node3D.new()
	_world.add_child(_fx_root)

	_display = Sprite2D.new()
	_display.centered = false
	_display.texture = _viewport.get_texture()
	_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if outline:
		var sm := ShaderMaterial.new()
		sm.shader = OUTLINE_SHADER
		sm.set_shader_parameter("outline_color", _palette.get("o", Color("2b1d2e")))
		_display.material = sm
	add_child(_display)

	_yaw = float(_cam_cfg.get("yaw_idle", 35)) * facing
	_apply_pose()
	_remeasure()
	_render_now()


## Ekrandaki boyutu değiştirir (ölçek: karakterin 1x boyutunun katı).
func set_pixel_scale(scale: int) -> void:
	pixel_scale = maxi(1, scale)
	if _viewport == null:
		return
	_viewport.size = _viewport_size()
	_remeasure()
	_render_now()


func _viewport_size() -> Vector2i:
	return Vector2i((Vector2(_render_size) * pixel_scale / float(pixel_size)).ceil())


## Ayak noktasını ve görünür alanı yeniden hesaplar.
func _remeasure() -> void:
	_anchor = _camera.unproject_position(Vector3.ZERO).round()
	_content_px = _measure_content()
	_display.scale = Vector2.ONE * pixel_size
	_display.position = -_anchor * pixel_size
	content_rect = Rect2((_content_px.position - _anchor) * pixel_size, _content_px.size * pixel_size)


func play(name: StringName) -> void:
	if not has_anim(name):
		name = &"idle"
	if name == anim and not ONE_SHOT.has(name):
		return
	anim = name
	_anim_t = 0.0
	_fx_timer = 0.0
	_accum = 1.0   # bir sonraki karede hemen çiz


func has_anim(name: StringName) -> bool:
	return name in ANIMATIONS


func set_facing(f: int) -> void:
	facing = 1 if f >= 0 else -1


func get_texture_image() -> Image:
	return _viewport.get_texture().get_image() if _viewport else null


func _process(delta: float) -> void:
	if _viewport == null:
		return
	_t += delta * speed_scale
	_anim_t += delta * speed_scale
	_accum += delta
	if ONE_SHOT.has(anim) and _anim_t >= float(ONE_SHOT[anim]):
		var finished := anim
		anim = &"idle"
		anim_finished.emit(finished)
	if _accum < 1.0 / fps:
		return
	var step := minf(_accum, 0.5)
	_accum = 0.0
	_update_fx(step)
	_apply_pose()
	_render_now()


func _render_now() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_display.queue_redraw()


# ----------------------------------------------------------------- Kurulum

func _clear() -> void:
	for n in [_viewport, _display]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_viewport = null
	_display = null
	_parts.clear()
	_rest.clear()
	_eyes.clear()
	_mouth.clear()
	_blush.clear()
	_fx_live.clear()
	_glyph_meshes.clear()


func _build_parts(parts: Dictionary) -> void:
	_parts["root"] = _model
	var pending: Array = parts.keys()
	var guard := 0
	while not pending.is_empty() and guard < 64:
		guard += 1
		for name in pending.duplicate():
			var p: Dictionary = parts[name]
			var parent_name := str(p.get("parent", "root"))
			if not _parts.has(parent_name):
				continue
			var node := Node3D.new()
			node.name = str(name)
			node.position = _vec3(p.get("pivot", [0, 0, 0]))
			(_parts[parent_name] as Node3D).add_child(node)
			var mi := MeshInstance3D.new()
			mi.mesh = VoxelMesh.build(p.get("boxes", []), _palette)
			mi.material_override = _voxel_mat
			node.add_child(mi)
			_parts[name] = node
			_rest[name] = node.transform
			pending.erase(name)


func _build_face() -> void:
	var head: Node3D = _parts.get(str(_face.get("part", "head")))
	if head == null:
		return
	var dark: Color = _palette.get("k", Color("1a1220"))
	var white: Color = _palette.get("w", Color.WHITE)
	var pink: Color = _palette.get("p", Color("f28ba8"))
	for key in ["eye_l", "eye_r"]:
		if _face.has(key):
			_eyes.append({
				"a": _face_box(head, dark), "b": _face_box(head, dark), "hl": _face_box(head, white),
				"center": _vec3(_face[key]),
			})
	if _face.has("mouth"):
		_mouth = {
			"m1": _face_box(head, dark), "m2": _face_box(head, dark), "m3": _face_box(head, pink),
			"center": _vec3(_face.mouth),
		}
	for key in ["blush_l", "blush_r"]:
		if _face.has(key):
			var b := _face_box(head, _palette.get("c", Color("ff9eb0")))
			_set_box(b, _vec3(_face[key]), Vector3(1.3, 0.5, 0.2))
			_blush.append(b)


func _face_box(parent: Node3D, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _box_mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	m.metallic_specular = 0.0
	mi.material_override = m
	mi.visible = false
	parent.add_child(mi)
	return mi


## Dinlenme pozundaki karakterin viewport'ta kapladığı piksel alanı (zıplama ve kontur payıyla).
func _measure_content() -> Rect2:
	# Karakter sağa/sola dönüp yan yürüyebildiği için tüm açılardaki alanın birleşimi alınır.
	var saved_yaw := _model.rotation_degrees.y
	var r := Rect2()
	var first := true
	for yaw in [-75.0, -35.0, 0.0, 35.0, 75.0]:
		_model.rotation_degrees.y = yaw
		var one := _measure_at_current_pose()
		r = one if first else r.merge(one)
		first = false
	_model.rotation_degrees.y = saved_yaw
	var m := maxf(2.0, 3.0 * pixel_scale / float(pixel_size))
	r = r.grow_individual(m, m * 1.8, m, m * 0.6)
	return r.intersection(Rect2(Vector2.ZERO, Vector2(_viewport.size)))


func _measure_at_current_pose() -> Rect2:
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for name in _parts:
		if name == "root":
			continue
		for child in (_parts[name] as Node3D).get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh is ArrayMesh:
				var mi := child as MeshInstance3D
				var aabb := mi.get_aabb()
				for i in 8:
					var p := _camera.unproject_position(mi.global_transform * aabb.get_endpoint(i))
					min_p = min_p.min(p)
					max_p = max_p.max(p)
	if min_p.x == INF:
		return Rect2(Vector2.ZERO, Vector2(_viewport.size))
	return Rect2(min_p, max_p - min_p)


# ------------------------------------------------------------------ Pozlar

func _apply_pose() -> void:
	for name in _rest:
		(_parts[name] as Node3D).transform = _rest[name]
	_model.position = Vector3.ZERO
	_model.rotation = Vector3.ZERO
	_model.scale = Vector3.ONE

	var t := _t
	var yaw_target := float(_cam_cfg.get("yaw_idle", 35)) * facing
	if anim in SIDE_ANIMS:
		yaw_target = 75.0 * facing
	_look_now = _look_now.lerp(look if anim in [&"idle", &"look", &"sit"] else Vector2.ZERO, 0.45)
	var eyes := "open"
	var mouth := "smile"
	var blush := false
	var tail_wag := sin(t * 4.0) * 25.0

	match anim:
		&"idle", &"look":
			_off("body", Vector3(0, -0.25 * (0.5 + 0.5 * sin(t * 2.2)), 0))
			_rot("head", Vector3(_look_now.y * 18.0, _look_now.x * 38.0, sin(t * 1.3) * 3.0))
			yaw_target += _look_now.x * 12.0
		&"blink":
			eyes = "closed"
		&"walk":
			var ph := t * 11.0
			_legs(sin(ph) * 35.0, -sin(ph) * 35.0)
			_model.position.y = absf(sin(ph)) * 0.45
			_rot("head", Vector3(sin(ph * 2.0) * 3.0, 0, 0))
		&"crouch":
			_model.scale = Vector3(1.12, 0.8, 1.12)
			eyes = "closed"
		&"jump":
			_model.scale = Vector3(0.93, 1.08, 0.93)
			_rot("leg_fl", Vector3(-45, 0, 0))
			_rot("leg_fr", Vector3(-45, 0, 0))
			_rot("leg_bl", Vector3(45, 0, 0))
			_rot("leg_br", Vector3(45, 0, 0))
			_rot("ear_l", Vector3(-25, 0, 0))
			_rot("ear_r", Vector3(-25, 0, 0))
			eyes = "wide"
			mouth = "o"
			tail_wag = sin(t * 9.0) * 35.0
		&"fall":
			_rot("leg_fl", Vector3(0, 0, -55))
			_rot("leg_bl", Vector3(0, 0, -55))
			_rot("leg_fr", Vector3(0, 0, 55))
			_rot("leg_br", Vector3(0, 0, 55))
			eyes = "wide"
			mouth = "o"
			tail_wag = sin(t * 12.0) * 40.0
		&"dragged":
			_model.rotation_degrees.z = sin(t * 3.0) * 12.0
			_legs(sin(t * 5.0) * 15.0, sin(t * 5.0 + 1.5) * 15.0)
			_rot("tail", Vector3(60, 0, 0))
			eyes = "x"
			mouth = "flat"
			tail_wag = 0.0
		&"sit":
			_rot("body", Vector3(-18, 0, 0))
			_rot("leg_bl", Vector3(-80, 0, 0))
			_rot("leg_br", Vector3(-80, 0, 0))
			_rot("leg_fl", Vector3(18, 0, 0))
			_rot("leg_fr", Vector3(18, 0, 0))
			_rot("head", Vector3(14.0 + _look_now.y * 12.0, _look_now.x * 30.0, 0))
			_model.position.y = -0.9
			eyes = "happy" if fmod(t, 4.0) > 2.8 else "open"
		&"sleep":
			_model.position.y = -1.7
			_model.scale = Vector3(1.06, 0.92 + sin(t * 1.6) * 0.03, 1.06)
			_rot("leg_fl", Vector3(-88, 0, 0))
			_rot("leg_fr", Vector3(-88, 0, 0))
			_rot("leg_bl", Vector3(88, 0, 0))
			_rot("leg_br", Vector3(88, 0, 0))
			_rot("head", Vector3(20, 0, 0))
			_rot("ear_l", Vector3(0, 0, 15))
			_rot("ear_r", Vector3(0, 0, -15))
			yaw_target = 10.0 * facing
			eyes = "closed"
			mouth = "flat"
			tail_wag = sin(t * 0.8) * 8.0
		&"happy":
			_model.position.y = absf(sin(t * 8.0)) * 1.3
			_rot("ear_l", Vector3(0, 0, sin(t * 8.0) * 10.0))
			_rot("ear_r", Vector3(0, 0, -sin(t * 8.0) * 10.0))
			eyes = "happy"
			mouth = "open"
			blush = true
			tail_wag = sin(t * 12.0) * 40.0
		&"sad":
			_rot("head", Vector3(22, 0, 0))
			_rot("ear_l", Vector3(0, 0, 35))
			_rot("ear_r", Vector3(0, 0, -35))
			_rot("tail", Vector3(50, 0, 0))
			eyes = "sad"
			mouth = "frown"
			tail_wag = 0.0
		&"talk":
			mouth = "open" if fmod(t * 6.0, 2.0) < 1.0 else "smile"
			_rot("head", Vector3(sin(t * 6.0) * 4.0, 0, 0))
		&"dance":
			_model.rotation_degrees.z = sin(t * 6.0) * 14.0
			_model.position.y = absf(sin(t * 6.0)) * 0.9
			_legs(sin(t * 12.0) * 30.0, -sin(t * 12.0) * 30.0)
			yaw_target += sin(t * 3.0) * 35.0
			eyes = "happy"
			mouth = "open"
			blush = true
			tail_wag = sin(t * 10.0) * 40.0
		&"think":
			_rot("head", Vector3(-10, 10, 12))
			eyes = "look_up"
			mouth = "flat"

	var flap := 0.0
	if anim in [&"happy", &"dance", &"jump", &"fall"]:
		flap = absf(sin(t * 14.0)) * 55.0
	elif anim == &"walk":
		flap = absf(sin(t * 11.0)) * 12.0
	elif anim == &"dragged":
		flap = 70.0 + sin(t * 9.0) * 15.0
	_rot("wing_l", Vector3(0, 0, -flap))
	_rot("wing_r", Vector3(0, 0, flap))
	_rot("tail", Vector3(0, tail_wag, 0))
	_yaw = lerpf(_yaw, yaw_target, 0.45)
	_model.rotation_degrees.y = _yaw
	_set_eyes(eyes)
	_set_mouth(mouth)
	for b in _blush:
		b.visible = blush


func _rot(part: String, deg: Vector3) -> void:
	if _parts.has(part):
		(_parts[part] as Node3D).rotation_degrees += deg


func _off(part: String, offset: Vector3) -> void:
	if _parts.has(part):
		(_parts[part] as Node3D).position += offset


## Çapraz bacak çiftleri: (ön sol + arka sağ) ve (ön sağ + arka sol).
func _legs(a: float, b: float) -> void:
	_rot("leg_fl", Vector3(a, 0, 0))
	_rot("leg_br", Vector3(a, 0, 0))
	_rot("leg_fr", Vector3(b, 0, 0))
	_rot("leg_bl", Vector3(b, 0, 0))


func _set_eyes(kind: String) -> void:
	var es := _vec2(_face.get("eye_size", [1.2, 2.0]))
	var w := es.x
	var h := es.y
	var d := 0.3
	var lo := Vector3(_look_now.x * 0.5, -_look_now.y * 0.4, 0)
	for i in _eyes.size():
		var e := _eyes[i]
		var side := -1.0 if i == 0 else 1.0
		var c: Vector3 = e.center + lo
		var a: MeshInstance3D = e.a
		var b: MeshInstance3D = e.b
		var hl: MeshInstance3D = e.hl
		a.visible = false
		b.visible = false
		hl.visible = false
		match kind:
			"closed":
				_set_box(a, c + Vector3(0, -h * 0.3, 0), Vector3(w * 1.3, 0.4, d))
			"happy":
				_set_box(a, c + Vector3(-w * 0.32, 0, 0), Vector3(w * 0.9, 0.4, d), 40.0)
				_set_box(b, c + Vector3(w * 0.32, 0, 0), Vector3(w * 0.9, 0.4, d), -40.0)
			"wide":
				_set_box(a, c, Vector3(w * 1.35, h * 1.15, d))
				_set_box(hl, c + Vector3(-w * 0.3, h * 0.3, 0.08), Vector3(w * 0.55, w * 0.55, d))
			"x":
				_set_box(a, c, Vector3(w * 1.4, 0.4, d), 45.0)
				_set_box(b, c, Vector3(w * 1.4, 0.4, d), -45.0)
			"sad":
				_set_box(a, c + Vector3(0, -h * 0.15, 0), Vector3(w, h * 0.7, d))
				_set_box(b, c + Vector3(0, h * 0.62, 0), Vector3(w * 1.3, 0.35, d), -25.0 * side)
			_:  # open, look_up
				if kind == "look_up":
					c += Vector3(0.3, 0.35, 0)
				_set_box(a, c, Vector3(w, h, d))
				_set_box(hl, c + Vector3(-w * 0.22, h * 0.25, 0.08), Vector3(w * 0.45, w * 0.45, d))


func _set_mouth(kind: String) -> void:
	if _mouth.is_empty():
		return
	var c: Vector3 = _mouth.center
	var m1: MeshInstance3D = _mouth.m1
	var m2: MeshInstance3D = _mouth.m2
	var m3: MeshInstance3D = _mouth.m3
	m1.visible = false
	m2.visible = false
	m3.visible = false
	match kind:
		"smile":
			_set_box(m1, c + Vector3(-0.42, 0, 0), Vector3(0.75, 0.28, 0.2), -35.0)
			_set_box(m2, c + Vector3(0.42, 0, 0), Vector3(0.75, 0.28, 0.2), 35.0)
		"open":
			_set_box(m1, c + Vector3(0, -0.15, 0), Vector3(1.3, 1.0, 0.2))
			_set_box(m3, c + Vector3(0, -0.35, 0.06), Vector3(0.8, 0.45, 0.2))
		"o":
			_set_box(m1, c + Vector3(0, -0.1, 0), Vector3(0.85, 0.85, 0.2))
			_set_box(m3, c + Vector3(0, -0.1, 0.06), Vector3(0.45, 0.45, 0.2))
		"frown":
			_set_box(m1, c + Vector3(-0.42, -0.2, 0), Vector3(0.75, 0.28, 0.2), 35.0)
			_set_box(m2, c + Vector3(0.42, -0.2, 0), Vector3(0.75, 0.28, 0.2), -35.0)
		"flat":
			_set_box(m1, c + Vector3(0, -0.1, 0), Vector3(1.0, 0.25, 0.2))


func _set_box(mi: MeshInstance3D, pos: Vector3, size: Vector3, rot_z_deg := 0.0) -> void:
	mi.position = pos
	mi.rotation = Vector3(0, 0, deg_to_rad(rot_z_deg))
	mi.scale = size
	mi.visible = true


# ---------------------------------------------------------------- Efektler

func _update_fx(step: float) -> void:
	var kind: String = ANIM_FX.get(anim, "")
	if kind != "":
		_fx_timer -= step
		if _fx_timer <= 0.0:
			_fx_timer = 1.4 if kind == "tear" else 0.8
			_spawn_glyph(kind)
	for item in _fx_live.duplicate():
		item.age += step
		var k: float = item.age / FX_LIFETIME
		var n: Node3D = item.node
		if k >= 1.0 or not ANIM_FX.has(anim):
			n.queue_free()
			_fx_live.erase(item)
			continue
		n.position = item.start + item.vel * item.age
		var fade := 1.0 - maxf(0.0, k - 0.7) / 0.3
		(n.get_child(0) as Node3D).scale = Vector3.ONE * float(item.size) * fade


func _spawn_glyph(kind: String) -> void:
	if not _glyph_meshes.has(kind):
		_glyph_meshes[kind] = VoxelMesh.from_pattern(GLYPHS[kind], FX_COLORS)
	var head: Node3D = _parts.get("head", _model)
	var top := head.global_position + Vector3(0, 7.0, 0)
	var start := top + Vector3(3.0, -1.0, 2)
	var vel := Vector3(0.4, 2.4, 0)
	var size := 0.65
	match kind:
		"zed":
			vel = Vector3(1.0, 2.0, 0)
		"note":
			start = top + Vector3(3.5 if randf() < 0.5 else -4.5, -1, 2)
			vel = Vector3(0.6 * signf(start.x), 2.2, 0)
		"dot":
			var count := _fx_live.size()
			start = top + Vector3(2.5 + count * 1.2, 0.5, 2)
			vel = Vector3(0, 0.3, 0)
			size = 0.7
		"tear":
			if _eyes.is_empty():
				return
			var eye: MeshInstance3D = _eyes[0].a
			start = eye.global_position + Vector3(0, -1.0, 0.6)
			vel = Vector3(0, -2.0, 0)
			size = 0.55
	var pivot := Node3D.new()
	pivot.basis = _camera.global_transform.basis
	var mi := MeshInstance3D.new()
	mi.mesh = _glyph_meshes[kind]
	mi.material_override = _voxel_mat
	mi.scale = Vector3.ONE * size
	pivot.add_child(mi)
	_fx_root.add_child(pivot)
	pivot.position = start
	_fx_live.append({"node": pivot, "start": start, "vel": vel, "age": 0.0, "size": size})


static func _vec3(a: Variant) -> Vector3:
	if typeof(a) == TYPE_ARRAY and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func _vec2(a: Variant) -> Vector2:
	if typeof(a) == TYPE_ARRAY and a.size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.ONE

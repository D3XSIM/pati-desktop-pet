class_name SpritePetView
extends PetView
## 2D piksel art karakter: paketteki sprite sayfasının karelerini oynatır.
## Karakterler sağa bakacak şekilde çizilir; sola dönünce yatay çevrilir.

var _sprite: AnimatedSprite2D
var _anchor := Vector2(48, 91)
var _used := Rect2(0, 0, 96, 96)

## Aksesuar (şapka, taç...): her karede başın tepesine yerleştirilir.
## Baş konumu karenin pikselinden bulunur ve önbelleğe alınır (ilk gösterimde bir kez).
## Aksesuarın başa göre yeri (dx: yatay kayma, sink: ne kadar aşağı oturduğu) proje sahibinin
## çiziminden ölçülür: assets/accessories/meta.json (tools/extract_accessories.py).
static var _meta := {}
var _acc: Sprite2D
var _acc_sink := 2
var _acc_dx := 0.0
var _heads := {}
## Giyilen kıyafet (ör. "noel"): paketinde "noel_idle", "noel_walk" gibi çizimleri olan aksesuar.
## O hareketlerde kıyafetli çizim oynar ve aksesuar üstten takılmaz; çizimi olmayan hareketlerde
## normal poz oynar, aksesuarın kendisi (ör. Noel şapkası) üstten takılır.
var outfit := ""
## Paketin verdiği baş noktaları (pet.json: animasyonda "heads": [[x, y] ya da null, ...]).
## Baş pozun ortasında olmayan karelerde (koşu gibi) aksesuar bu noktaya takılır.
var _head_points := {}


func setup(pack: Dictionary, scale: int, _pixel := 1, _outline := false) -> void:
	if _sprite != null:
		_sprite.queue_free()
	_sprite = AnimatedSprite2D.new()
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.sprite_frames = pack.frames
	_sprite.animation_finished.connect(_on_finished)
	_sprite.frame_changed.connect(_update_accessory)
	_sprite.animation_changed.connect(_update_accessory)
	add_child(_sprite)
	_heads.clear()
	_head_points = head_points(pack)
	if _acc:
		move_child(_acc, -1)
	var fs: Array = pack.get("frame_size", [96, 96])
	var an: Array = pack.get("anchor", [int(fs[0]) / 2, int(fs[1])])
	_anchor = Vector2(float(an[0]), float(an[1]))
	_used = pack.get("used_rect", Rect2(Vector2.ZERO, Vector2(fs[0], fs[1])))
	set_pixel_scale(scale)
	anim = &""
	play(&"idle")


func set_pixel_scale(scale: int) -> void:
	pixel_scale = maxi(1, scale)
	if _sprite == null:
		return
	_sprite.scale = Vector2.ONE * pixel_scale
	_sprite.position = -_anchor * pixel_scale
	content_rect = Rect2((_used.position - _anchor) * pixel_scale, _used.size * pixel_scale)
	_update_accessory()


func play(name: StringName) -> void:
	if _sprite == null:
		return
	if not has_anim(name):
		name = &"idle"
	var real := _real_anim(name)
	if name == anim and _sprite.is_playing() and _sprite.animation == real:
		return
	anim = name
	_sprite.play(real)
	_update_flip()


## Kıyafet giyiliyse ve paketinde o hareketin kıyafetli çizimi varsa onun adı.
func _real_anim(name: StringName) -> StringName:
	if not outfit.is_empty():
		var dressed := StringName("%s_%s" % [outfit, name])
		if _sprite.sprite_frames.has_animation(dressed):
			return dressed
	return name


func _replay() -> void:
	if _sprite == null or anim == &"":
		return
	var current := anim
	anim = &""
	play(current)


func has_anim(name: StringName) -> bool:
	return _sprite != null and _sprite.sprite_frames.has_animation(name)


func set_facing(f: int) -> void:
	super.set_facing(f)
	_update_flip()


func _process(_delta: float) -> void:
	if _sprite == null:
		return
	_sprite.speed_scale = speed_scale
	if anim == &"look":
		_update_flip()


func _update_flip() -> void:
	if anim == &"look" and absf(look.x) > 0.05:
		_sprite.flip_h = look.x < 0.0
	else:
		_sprite.flip_h = facing < 0
	_update_accessory()


func set_accessory(id: String) -> void:
	var dressed := not id.is_empty() and _sprite != null and _sprite.sprite_frames.has_animation(id + "_idle")
	if (dressed and id != outfit) or (not dressed and not outfit.is_empty()):
		outfit = id if dressed else ""
		_replay()
	if id.is_empty() or not ResourceLoader.exists("res://assets/accessories/%s.png" % id):
		if _acc:
			_acc.queue_free()
			_acc = null
		return
	if _acc == null:
		_acc = Sprite2D.new()
		_acc.centered = false
		_acc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_acc)
	_acc.texture = load("res://assets/accessories/%s.png" % id)
	var m: Dictionary = accessory_meta().get(id, {})
	_acc_sink = int(m.get("sink", 2))
	_acc_dx = float(m.get("dx", 0.0))
	_update_accessory()


func _update_accessory() -> void:
	if _acc == null or _sprite == null or _sprite.sprite_frames == null:
		return
	if not outfit.is_empty() and str(_sprite.animation).begins_with(outfit + "_"):
		_acc.visible = false   # kıyafetli çizimde şapka zaten var
		return
	var key := "%s:%d" % [_sprite.animation, _sprite.frame]
	if not _heads.has(key):
		if _head_points.has(key):
			_heads[key] = _head_points[key]
		else:
			_heads[key] = head_of(_sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame))
	var h: Vector3 = _heads[key]
	_acc.visible = h.z > 0.0
	if not _acc.visible:
		return
	var tex := _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	var fw := float(tex.get_width())
	var cx := h.x + _acc_dx          # aksesuarın ortası (karakter sağa bakarken)
	var x := fw - cx if _sprite.flip_h else cx
	var ts := _acc.texture.get_size()
	_acc.flip_h = _sprite.flip_h
	_acc.scale = Vector2.ONE * pixel_scale
	_acc.position = (Vector2(roundf(x - ts.x / 2.0), h.y - ts.y + _acc_sink) - _anchor) * pixel_scale


## pet.json'daki "heads" listelerini "animasyon:kare" -> Vector3(x, y, 1) sözlüğüne çevirir.
static func head_points(pack: Dictionary) -> Dictionary:
	var out := {}
	var anims: Variant = pack.get("animations", {})
	if typeof(anims) != TYPE_DICTIONARY:
		return out
	for anim_name: String in anims:
		var spec: Variant = anims[anim_name]
		if typeof(spec) != TYPE_DICTIONARY or typeof(spec.get("heads")) != TYPE_ARRAY:
			continue
		var list: Array = spec.heads
		for i in list.size():
			var p: Variant = list[i]
			if typeof(p) == TYPE_ARRAY and (p as Array).size() >= 2:
				out["%s:%d" % [anim_name, i]] = Vector3(float(p[0]), float(p[1]), 1.0)
	return out


static func accessory_meta() -> Dictionary:
	if _meta.is_empty() and FileAccess.file_exists("res://assets/accessories/meta.json"):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/accessories/meta.json"))
		if typeof(data) == TYPE_DICTIONARY:
			_meta = data
	return _meta


## Karedeki başın tepesi: (orta x, tepe y, baş genişliği). Bulunamazsa genişlik 0.
## Baş, pozun üst yarısında en geniş satırdır; tepe, o genişliğin ortasındaki ilk dolu piksel.
static func head_of(tex: Texture2D) -> Vector3:
	if tex == null:
		return Vector3.ZERO
	var img := tex.get_image()
	if img == null or img.is_empty():
		return Vector3.ZERO
	if img.is_compressed():
		img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	var top := -1
	var bottom := -1
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bottom = y
				break
	if top < 0:
		return Vector3.ZERO
	var pose_h := bottom - top + 1
	var best_l := -1
	var best_r := -1
	for y in range(top + int(pose_h * 0.22), top + int(pose_h * 0.5) + 1):
		var l := -1
		var r := -1
		for x in w:
			if img.get_pixel(x, y).a > 0.5:
				if l < 0:
					l = x
				r = x
		if l >= 0 and r - l > best_r - best_l:
			best_l = l
			best_r = r
	if best_l < 0:
		return Vector3.ZERO
	var cx := (best_l + best_r) / 2
	var head_top := top
	for y in range(top, bottom + 1):
		if img.get_pixel(cx, y).a > 0.5:
			head_top = y
			break
	return Vector3(cx, head_top, best_r - best_l)


func _on_finished() -> void:
	var finished := anim
	if not _sprite.sprite_frames.get_animation_loop(finished):
		anim = &""
	anim_finished.emit(finished)

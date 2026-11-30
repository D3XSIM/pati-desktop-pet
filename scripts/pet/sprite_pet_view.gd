class_name SpritePetView
extends PetView
## 2D piksel art karakter: paketteki sprite sayfasının karelerini oynatır.
## Karakterler sağa bakacak şekilde çizilir; sola dönünce yatay çevrilir.

var _sprite: AnimatedSprite2D
var _anchor := Vector2(48, 91)
var _used := Rect2(0, 0, 96, 96)


func setup(pack: Dictionary, scale: int, _pixel := 1, _outline := false) -> void:
	if _sprite != null:
		_sprite.queue_free()
	_sprite = AnimatedSprite2D.new()
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.sprite_frames = pack.frames
	_sprite.animation_finished.connect(_on_finished)
	add_child(_sprite)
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


func play(name: StringName) -> void:
	if _sprite == null:
		return
	if not has_anim(name):
		name = &"idle"
	if name == anim and _sprite.is_playing():
		return
	anim = name
	_sprite.play(name)
	_update_flip()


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


func _on_finished() -> void:
	var finished := anim
	if not _sprite.sprite_frames.get_animation_loop(finished):
		anim = &""
	anim_finished.emit(finished)

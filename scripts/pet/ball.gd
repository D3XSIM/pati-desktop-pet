class_name PetBall
extends Node2D
## Top oyunu için top: fareyle tutup fırlatılır, yerçekimiyle düşer, seker, yuvarlanır.
## Karakter (PetFetchState) koşup yakalar, ağzında getirip bırakır.

signal thrown
signal picked_up

const GRAVITY := 1800.0
const BOUNCE := 0.62
const MAX_THROW := 2600.0
const TEXTURE := preload("res://assets/ui/ball.png")

var velocity := Vector2.ZERO
var bounds := Rect2(0, 0, 800, 600)
var radius := 15.0
var held := false             # fareyle tutuluyor
var carried := false          # karakterin ağzında
var idle_time := 0.0          # yerde hareketsiz kaldığı süre

var _sprite: Sprite2D
var _trail: Array = []        # fırlatma hızı için son fare konumları [[zaman, konum]]


func setup(pixel_scale: int, area: Rect2) -> void:
	bounds = area
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.texture = TEXTURE
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_sprite)
	_sprite.scale = Vector2.ONE * pixel_scale
	radius = TEXTURE.get_width() * pixel_scale / 2.0


func get_rect() -> Rect2:
	return Rect2(position - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))


func floor_y() -> float:
	return bounds.end.y - radius


func is_resting() -> bool:
	return not held and not carried and position.y >= floor_y() - 1.0 and velocity.length() < 40.0


## Yere yakın ve yavaşsa karakter ağzıyla alabilir.
func can_be_picked() -> bool:
	return not held and not carried and position.y >= floor_y() - radius * 3.0 and velocity.length() < 500.0


## Topu belirli bir hızla atar (menüden "Oyna" ya da karakter bırakınca).
func toss(v: Vector2) -> void:
	velocity = v
	carried = false
	held = false
	idle_time = 0.0
	thrown.emit()


func _physics_process(delta: float) -> void:
	if held or carried:
		idle_time = 0.0
		return
	velocity.y += GRAVITY * delta
	position += velocity * delta
	if position.x < bounds.position.x + radius:
		position.x = bounds.position.x + radius
		velocity.x = absf(velocity.x) * BOUNCE
	elif position.x > bounds.end.x - radius:
		position.x = bounds.end.x - radius
		velocity.x = -absf(velocity.x) * BOUNCE
	if position.y < bounds.position.y + radius:
		position.y = bounds.position.y + radius
		velocity.y = absf(velocity.y) * BOUNCE
	if position.y >= floor_y():
		position.y = floor_y()
		velocity.y = -velocity.y * BOUNCE if velocity.y > 160.0 else 0.0
		velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)   # yerde yuvarlanırken yavaşlar
	if _sprite:
		_sprite.rotation += velocity.x * delta / maxf(radius, 1.0)
	idle_time = idle_time + delta if is_resting() else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed and get_rect().grow(8.0).has_point(mb.position):
			if carried:
				picked_up.emit()      # karakterin ağzından aldı
			held = true
			carried = false
			velocity = Vector2.ZERO
			_trail = [[Time.get_ticks_msec(), mb.position]]
			get_viewport().set_input_as_handled()
		elif not mb.pressed and held:
			held = false
			toss(_throw_velocity())
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and held:
		var mm := event as InputEventMouseMotion
		position = mm.position
		_trail.append([Time.get_ticks_msec(), mm.position])
		while _trail.size() > 2 and Time.get_ticks_msec() - int(_trail[0][0]) > 120:
			_trail.pop_front()
		get_viewport().set_input_as_handled()


## Son ~0,1 saniyedeki fare hareketinden fırlatma hızı.
func _throw_velocity() -> Vector2:
	if _trail.size() < 2:
		return Vector2.ZERO
	var first: Array = _trail[0]
	var last: Array = _trail[_trail.size() - 1]
	var dt := maxf((int(last[0]) - int(first[0])) / 1000.0, 0.016)
	var v: Vector2 = (last[1] - first[1]) / dt
	return v.limit_length(MAX_THROW)

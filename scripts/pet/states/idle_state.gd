class_name PetIdleState
extends PetState
## Boşta: göz kırpar, maskot modunda imlece bakar, süre dolunca ne yapacağına karar verir.

const LOOK_DISTANCE := 420.0

var _time_left := 0.0
var _blink_in := 0.0
var _blinking := false


func enter(_data: Dictionary) -> void:
	pet.velocity = Vector2.ZERO
	_time_left = pet.rng.randf_range(5.0, 12.0) if pet.is_mascot_mode() else pet.rng.randf_range(2.0, 6.0)
	_blink_in = pet.rng.randf_range(1.5, 4.0)
	_blinking = false
	pet.play(&"idle")


func update(delta: float) -> void:
	if not pet.is_on_floor():
		machine.change("fall")
		return
	_time_left -= delta
	_blink_in -= delta
	if not _blinking:
		if _blink_in <= 0.0 and pet.has_anim(&"blink"):
			_blinking = true
			pet.play(&"blink")
		else:
			_update_look()
	if _time_left <= 0.0:
		_decide()


func on_animation_finished(anim: StringName) -> void:
	if anim == &"blink":
		_blinking = false
		_blink_in = pet.rng.randf_range(2.0, 5.0)
		pet.play(&"idle")


## Maskot modunda imleç yakındaysa kafasını (3D olarak) imlece çevirir.
func _update_look() -> void:
	if not pet.is_mascot_mode():
		pet.view.look = Vector2.ZERO
		pet.play(&"idle")
		return
	var m := pet.mouse_local()
	var head := pet.get_rect().get_center() - Vector2(0, pet.size().y * 0.15)
	var to_mouse := m - head
	if to_mouse.length() < LOOK_DISTANCE:
		pet.view.look = Vector2(clampf(to_mouse.x / 220.0, -1.0, 1.0), clampf(to_mouse.y / 220.0, -1.0, 1.0))
		pet.play(&"look")
	else:
		pet.view.look = Vector2.ZERO
		pet.play(&"idle")


func _decide() -> void:
	var at_home := absf(pet.position.x - pet.home_position().x) < 4.0
	var next := choose_next(pet.is_mascot_mode(), pet_mood(), pet.rng.randf(), at_home)
	match next:
		"walk":
			var target: float
			if pet.is_mascot_mode():
				target = pet.home_position().x
			else:
				target = pet.rng.randf_range(pet.min_x(), pet.max_x())
			machine.change("walk", {"target_x": target})
		"idle":
			enter({})
		_:
			machine.change(next)


func pet_mood() -> String:
	return SaveManager.stats.mood()


## Sıradaki hareketi seçer. Saf fonksiyon: testlerde doğrudan denenir.
## roll: 0..1 arası rastgele sayı.
static func choose_next(mascot: bool, mood: String, roll: float, at_home: bool) -> String:
	if mood == "sleepy":
		return "sleep"
	if mascot:
		if not at_home:
			return "walk"
		if roll < 0.25:
			return "sit"
		return "idle"
	if roll < 0.5:
		return "walk"
	if roll < 0.7:
		return "sit"
	if roll < 0.8 and mood != "sad":
		return "jump"
	return "idle"

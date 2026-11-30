class_name PetDraggedState
extends PetState
## Fareyle taşınıyor. Bırakılınca son hızıyla fırlatılır.

var _grab_offset := Vector2.ZERO
var _samples: Array[Vector2] = []


func enter(data: Dictionary) -> void:
	_grab_offset = data.get("grab_offset", Vector2(0, pet.size().y * 0.4))
	_samples.clear()
	pet.velocity = Vector2.ZERO
	pet.play(&"dragged")


func update(delta: float) -> void:
	var m := pet.mouse_local()
	var released := not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	# Fare pencerenin dışına çıktıysa (ör. görev çubuğu) bırakılmış say.
	var win_rect := Rect2(Vector2.ZERO, Vector2(pet.get_window().size))
	if not win_rect.grow(-2).has_point(m):
		released = true
	var target := m + _grab_offset
	target.x = clampf(target.x, pet.min_x(), pet.max_x())
	target.y = clampf(target.y, pet.bounds.position.y - pet.view.content_rect.position.y, pet.floor_y())
	if delta > 0.0:
		_samples.append((target - pet.position) / delta)
		if _samples.size() > 4:
			_samples.pop_front()
	pet.position = target
	if absf(_samples.back().x if not _samples.is_empty() else 0.0) > 30.0:
		pet.face(_samples.back().x)
	if released:
		var v := Vector2.ZERO
		for s in _samples:
			v += s
		if not _samples.is_empty():
			v /= _samples.size()
		pet.velocity = v.limit_length(2200.0)
		var thrown := pet.velocity.length() > 900.0
		if thrown:
			pet.interacted.emit("thrown")
		machine.change("fall", {"thrown": thrown})

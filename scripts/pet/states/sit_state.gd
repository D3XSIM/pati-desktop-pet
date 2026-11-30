class_name PetSitState
extends PetState
## Bir süre oturur.

var _time_left := 0.0


func enter(_data: Dictionary) -> void:
	_time_left = pet.rng.randf_range(4.0, 10.0)
	pet.play(&"sit")


func update(delta: float) -> void:
	if not pet.is_on_floor():
		machine.change("fall")
		return
	_time_left -= delta
	if _time_left <= 0.0:
		machine.change("idle")

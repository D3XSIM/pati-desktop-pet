class_name PetWalkState
extends PetState
## Hedef x konumuna yürür.

var _target_x := 0.0


func enter(data: Dictionary) -> void:
	_target_x = clampf(float(data.get("target_x", pet.position.x)), pet.min_x(), pet.max_x())
	pet.face(_target_x - pet.position.x)
	pet.play(&"walk")


func update(delta: float) -> void:
	if not pet.is_on_floor():
		machine.change("fall")
		return
	var dx := _target_x - pet.position.x
	var step := pet.walk_speed() * delta
	if absf(dx) <= step:
		pet.position.x = _target_x
		machine.change("idle")
		return
	pet.face(dx)
	pet.position.x += signf(dx) * step

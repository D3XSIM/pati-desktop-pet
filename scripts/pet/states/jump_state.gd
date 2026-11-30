class_name PetJumpState
extends PetState
## Zıplama: önce çömelir, sonra havalanır, düşmeye geçer.

var _crouch := 0.0


func enter(_data: Dictionary) -> void:
	_crouch = 0.12
	pet.velocity = Vector2.ZERO
	pet.play(&"crouch")


func update(delta: float) -> void:
	if _crouch > 0.0:
		_crouch -= delta
		if _crouch <= 0.0:
			var power := sqrt(float(pet.scale_factor) / 4.0)
			pet.velocity = Vector2(pet.facing * pet.rng.randf_range(40, 140) * power, -620.0 * power)
			pet.play(&"jump")
		return
	pet.step_physics(delta)
	if pet.velocity.y > 0.0:
		machine.change("fall", {"quiet": true})

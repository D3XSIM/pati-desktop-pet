class_name PetFallState
extends PetState
## Yerçekimiyle düşer, seker, yere oturunca boşta durumuna döner.

var _thrown := false


func enter(data: Dictionary) -> void:
	_thrown = bool(data.get("thrown", false))
	if not bool(data.get("quiet", false)):
		pet.play(&"fall")


func update(delta: float) -> void:
	if pet.velocity.y > 0 and pet.view.anim == &"jump":
		pet.play(&"fall")
	if pet.step_physics(delta):
		if _thrown:
			pet.emote("sad" if SaveManager.stats.happiness < 40 else "happy", 1.5)
		else:
			machine.change("idle")

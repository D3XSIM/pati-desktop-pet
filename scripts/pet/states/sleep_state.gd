class_name PetSleepState
extends PetState
## Uyur. Enerji dolunca (ya da tıklanınca) uyanır.
## Uyurken görüntü saniyede 6 kez güncellenir: bilgisayar daha da az yorulur.

const WAKE_ENERGY := 95.0
const MIN_SLEEP_SECONDS := 20.0

var _slept := 0.0


func enter(_data: Dictionary) -> void:
	_slept = 0.0
	pet.sleeping = true
	pet.velocity = Vector2.ZERO
	pet.play(&"sleep")
	pet.view.speed_scale = 0.6
	pet.view.fps = 6.0


func exit() -> void:
	pet.sleeping = false
	pet.view.speed_scale = 1.0
	pet.view.fps = 12.0


func update(delta: float) -> void:
	if not pet.is_on_floor():
		machine.change("fall")
		return
	_slept += delta
	if _slept >= MIN_SLEEP_SECONDS and SaveManager.stats.energy >= WAKE_ENERGY:
		pet.interacted.emit("woke")
		machine.change("idle")

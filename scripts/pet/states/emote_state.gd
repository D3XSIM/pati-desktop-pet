class_name PetEmoteState
extends PetState
## Bir duygu animasyonunu belirli süre oynatır: happy, sad, dance, talk, think...
## duration < 0 ise dışarıdan değiştirilene kadar sürer (ör. "think" AI cevabını beklerken).

var _time_left := 0.0
var anim := &"idle"


func enter(data: Dictionary) -> void:
	anim = StringName(data.get("anim", "happy"))
	_time_left = float(data.get("duration", 2.5))
	pet.velocity = Vector2.ZERO
	pet.play(anim)


func update(delta: float) -> void:
	if not pet.is_on_floor():
		machine.change("fall")
		return
	if _time_left < 0.0:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		machine.change("idle")

class_name PetFetchState
extends PetState
## Top oyunu: topa koşar, ağzına alır, sana (imlecin olduğu yere) getirip bırakır.

const RUN := 1.9            # yürüme hızının katı
const REACH := 0.35         # karakter genişliğinin bu kadarı kadar yakınsa yakalar

var _phase := "chase"
var _target_x := 0.0
var _timeout := 0.0


func enter(_data: Dictionary) -> void:
	_phase = "chase"
	_timeout = 20.0
	pet.play(&"walk")


func exit() -> void:
	var ball: PetBall = pet.ball
	if ball and is_instance_valid(ball) and ball.carried:
		ball.toss(Vector2(pet.facing * 80.0, -120.0))    # yarıda kaldıysa topu bırak


func update(delta: float) -> void:
	var ball: PetBall = pet.ball
	if ball == null or not is_instance_valid(ball) or ball.held:
		machine.change("idle")
		return
	if not pet.is_on_floor():
		machine.change("fall")
		return
	_timeout -= delta
	if _timeout <= 0.0:
		machine.change("idle")
		return
	var speed := pet.walk_speed() * RUN * delta
	match _phase:
		"chase":
			var mouth := mouth_position()
			var dx := ball.position.x - mouth.x
			if absf(dx) <= pet.size().x * REACH and ball.can_be_picked():
				ball.carried = true
				ball.velocity = Vector2.ZERO
				_phase = "carry"
				_target_x = _bring_x()
				return
			if absf(dx) > 2.0:
				pet.face(dx)
				pet.position.x = clampf(pet.position.x + signf(dx) * minf(speed, absf(dx)), pet.min_x(), pet.max_x())
		"carry":
			ball.position = mouth_position()
			var dx := _target_x - pet.position.x
			if absf(dx) <= speed:
				pet.position.x = _target_x
				ball.position = mouth_position()
				ball.toss(Vector2(pet.facing * 60.0, -160.0))
				pet.interacted.emit("fetched")
				machine.change("emote", {"anim": "happy", "duration": 2.0})
				return
			pet.face(dx)
			pet.position.x += signf(dx) * speed
			ball.position = mouth_position()


## Ağzın yaklaşık yeri: başın önü, yüksekliğin ortasının biraz üstü.
func mouth_position() -> Vector2:
	var r := pet.get_rect()
	var front := 0.82 if pet.facing > 0 else 0.18
	return Vector2(r.position.x + r.size.x * front, r.position.y + r.size.y * 0.55)


## Topu nereye getirsin: imlecin hizasına (imleç ekrandaysa), yoksa olduğu yere.
func _bring_x() -> float:
	var win_pos := Vector2(DisplayServer.window_get_position(pet.get_window().get_window_id()))
	var mouse := Vector2(DisplayServer.mouse_get_position()) - win_pos
	var x := mouse.x if pet.bounds.has_point(Vector2(mouse.x, pet.bounds.get_center().y)) else pet.position.x
	return clampf(x, pet.min_x(), pet.max_x())

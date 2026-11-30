class_name PetState
extends RefCounted
## Tüm durumların temel sınıfı.

var pet: Pet
var machine: PetStateMachine


func enter(_data: Dictionary) -> void:
	pass


func exit() -> void:
	pass


func update(_delta: float) -> void:
	pass


func on_animation_finished(_anim: StringName) -> void:
	pass

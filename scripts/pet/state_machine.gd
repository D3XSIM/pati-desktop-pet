class_name PetStateMachine
extends RefCounted
## Basit durum makinesi. Her durum scripts/pet/states/ altında ayrı bir dosyadır.

signal state_changed(state_name: String)

var pet: Pet
var states := {}
var current: PetState
var current_name := ""


func _init(owner_pet: Pet) -> void:
	pet = owner_pet
	add("idle", PetIdleState.new())
	add("walk", PetWalkState.new())
	add("jump", PetJumpState.new())
	add("fall", PetFallState.new())
	add("dragged", PetDraggedState.new())
	add("sit", PetSitState.new())
	add("sleep", PetSleepState.new())
	add("emote", PetEmoteState.new())
	add("fetch", PetFetchState.new())


func add(state_name: String, state: PetState) -> void:
	state.pet = pet
	state.machine = self
	states[state_name] = state


func change(state_name: String, data := {}) -> void:
	if not states.has(state_name):
		push_warning("Bilinmeyen durum: %s" % state_name)
		return
	if current:
		current.exit()
	current = states[state_name]
	current_name = state_name
	current.enter(data)
	state_changed.emit(state_name)


func update(delta: float) -> void:
	if current:
		current.update(delta)

class_name Pet
extends Node2D
## Ekrandaki evcil hayvan. Konumu (position) ayaklarının ortasıdır.
## Hareket mantığı durumlara (scripts/pet/states) bölünmüştür; burada ortak
## yardımcılar, basit fizik ve fare etkileşimi bulunur.

signal said(text: String, duration: float)
signal context_menu_requested(screen_pos: Vector2i)
signal interacted(kind: String)          # "poke" | "petted" | "thrown" | "woke"
signal state_changed(state_name: String)

const GRAVITY := 1800.0
const BOUNCE := 0.35
const DRAG_THRESHOLD := 6.0

var pack: Dictionary = {}
## Karakteri çizen görüntüleyici: 2D piksel art (SpritePetView) ya da 3D voxel (VoxelPetView).
var view: PetView
var machine: PetStateMachine
var velocity := Vector2.ZERO
var bounds := Rect2(0, 0, 800, 600)
var scale_factor := 3
var facing := 1
var sleeping := false
var rng := RandomNumberGenerator.new()
var ball: PetBall = null           # top oyunu sürerken sahnedeki top
var home_offset := 0.0             # maskot modunda köşeden kayma (iki hayvan yan yana dursun)

var _press_pos := Vector2.ZERO
var _pressed := false


func setup(new_pack: Dictionary, new_bounds: Rect2) -> void:
	pack = new_pack
	bounds = new_bounds
	scale_factor = clampi(int(Settings.g("scale")), 1, 10)
	var want_voxel := str(pack.get("type", "sprite")) == "voxel"
	var current: StringName = view.anim if view != null else &"idle"
	if view == null or (view is VoxelPetView) != want_voxel:
		if view != null:
			view.queue_free()
		view = VoxelPetView.new() if want_voxel else SpritePetView.new()
		add_child(view)
		view.anim_finished.connect(_on_animation_finished)
	view.setup(pack, scale_factor, int(Settings.g("pixel_size")), bool(Settings.g("outline")))
	_clamp_inside()
	if machine == null:
		machine = PetStateMachine.new(self)
		machine.state_changed.connect(func(n: String) -> void: state_changed.emit(n))
		position = home_position()
		machine.change("idle")
	else:
		view.play(current)


func set_pet_scale(new_scale: int) -> void:
	scale_factor = clampi(new_scale, 1, 10)
	view.set_pixel_scale(scale_factor)
	_clamp_inside()


func set_bounds(new_bounds: Rect2) -> void:
	bounds = new_bounds
	_clamp_inside()


func _exit_tree() -> void:
	# Durumlar ile makine birbirini tutuyor; döngüyü kır ki bellek serbest kalsın.
	if machine:
		machine.states.clear()
		machine.current = null
		machine = null


func _physics_process(delta: float) -> void:
	if machine:
		machine.update(delta)


# --------------------------------------------------------------- Yardımcılar

func size() -> Vector2:
	return view.content_rect.size


## Pencere koordinatlarında Pati'nin kapladığı dikdörtgen.
func get_rect() -> Rect2:
	return Rect2(position + view.content_rect.position, view.content_rect.size)


func floor_y() -> float:
	return bounds.end.y - maxf(0.0, view.content_rect.end.y)


func min_x() -> float:
	return bounds.position.x - view.content_rect.position.x


func max_x() -> float:
	return bounds.end.x - view.content_rect.end.x


func is_on_floor() -> bool:
	return position.y >= floor_y() - 0.5


func is_mascot_mode() -> bool:
	return Settings.g("mode") == "mascot"


## Maskot modunda Pati'nin durduğu köşe.
func home_position() -> Vector2:
	var margin := size().x * 0.75
	var x := min_x() + margin if Settings.g("corner") == "left" else max_x() - margin
	x += home_offset if Settings.g("corner") == "left" else -home_offset
	return Vector2(clampf(x, min_x(), max_x()), floor_y())


func walk_speed() -> float:
	return float(pack.get("walk_speed", 40)) * scale_factor / 4.0 * 2.0 * float(Settings.g("speed"))


func set_accessory(id: String) -> void:
	view.set_accessory(id)


func play(anim: StringName) -> void:
	view.play(anim)


func has_anim(anim: StringName) -> bool:
	return view.has_anim(anim)


## Sağa (+) ya da sola (-) dön. 3D model yumuşakça o yöne döner.
func face(direction: float) -> void:
	if direction == 0:
		return
	facing = 1 if direction > 0 else -1
	view.set_facing(facing)


## Fareyi pencere koordinatlarında verir (fare pencerenin dışındayken de çalışır).
func mouse_local() -> Vector2:
	var global := DisplayServer.mouse_get_position()
	var win_pos := get_window().position
	return Vector2(global - win_pos)


func say(text: String, duration := -1.0) -> void:
	if text.strip_edges().is_empty():
		return
	text = Lang.t(text)   # sabit cümleler İngilizcede çevrilir (model cevapları sözlükte yoktur)
	if duration < 0:
		duration = clampf(2.5 + text.length() * 0.06, 2.5, 9.0)
	said.emit(text, duration)


## İngilizcede paketin "phrases_en" cümleleri kullanılır (yoksa Türkçeleri).
func random_phrase(category: String) -> String:
	var phrases: Dictionary = Lang.pack_value(pack, "phrases", {})
	var list: Array = phrases.get(category, [])
	if list.is_empty():
		return ""
	return str(list[rng.randi_range(0, list.size() - 1)])


func say_phrase(category: String) -> void:
	say(random_phrase(category))


## Pakette olmayan duygu animasyonları için en yakın yedekler.
const EMOTE_FALLBACKS := {
	"read": ["look", "sit"],
	"listen": ["dance", "happy"],
	"sad": ["sit", "look"],
	"love": ["happy"],
	"surprised": ["look", "think"],
	"sleepy": ["sleep"],
}


## Bir duygu animasyonu oynatır (mutlu, üzgün, dans...).
func emote(anim: String, duration := 2.5) -> void:
	if machine.current_name in ["dragged", "fall", "jump"]:
		return
	if anim == "sleepy":        # kısa bir esneme/uyuklama; gerçekten uyumaz
		anim = "sleep"
		machine.change("emote", {"anim": anim, "duration": duration})
		return
	if not has_anim(anim) and anim not in ["jump", "sleep", "idle"]:
		for alt: String in EMOTE_FALLBACKS.get(anim, []):
			if has_anim(alt):
				anim = alt
				break
	if anim == "jump":
		machine.change("jump")
	elif anim == "sleep":
		machine.change("sleep")
	elif anim == "idle":
		machine.change("idle")
	else:
		machine.change("emote", {"anim": anim, "duration": duration})


# --------------------------------------------------------------------- Fizik

## Yerçekimi uygular, kenarlardan sektirir. Yere tam oturunca true döner.
func step_physics(delta: float) -> bool:
	velocity.y += GRAVITY * delta
	position += velocity * delta
	var settled := false
	if position.x < min_x():
		position.x = min_x()
		velocity.x = absf(velocity.x) * 0.5
	elif position.x > max_x():
		position.x = max_x()
		velocity.x = -absf(velocity.x) * 0.5
	if position.y + view.content_rect.position.y < bounds.position.y:
		position.y = bounds.position.y - view.content_rect.position.y
		velocity.y = absf(velocity.y) * 0.3
	if position.y >= floor_y():
		position.y = floor_y()
		if velocity.y > 260.0:
			velocity.y = -velocity.y * BOUNCE
			velocity.x *= 0.7
		else:
			velocity = Vector2.ZERO
			settled = true
	return settled


func _clamp_inside() -> void:
	position.x = clampf(position.x, min_x(), max_x())
	position.y = minf(position.y, floor_y())


# ------------------------------------------------------------- Fare girişi

func _unhandled_input(event: InputEvent) -> void:
	if not visible or machine == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var inside := get_rect().grow(4).has_point(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and inside:
				if mb.double_click:
					_pressed = false
					interacted.emit("petted")
				else:
					_pressed = true
					_press_pos = mb.position
				get_viewport().set_input_as_handled()
			elif not mb.pressed and _pressed:
				_pressed = false
				if machine.current_name != "dragged":
					_on_click()
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and inside:
			context_menu_requested.emit(DisplayServer.mouse_get_position())
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pressed:
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_press_pos) > DRAG_THRESHOLD and machine.current_name != "dragged":
			set_hover(false)
			machine.change("dragged", {"grab_offset": position - _press_pos})
	elif event is InputEventMouseMotion:
		_track_hover(event as InputEventMouseMotion)


## Fareyle sevme: imleç karakterin üstündeyken pati imleci görünür; sağa-sola sevince tetiklenir.
var petting := PettingDetector.new()
var _hovering := false
var _paw_cursor: Texture2D = load("res://assets/ui/cursor_paw.png")


func set_hover(on: bool) -> void:
	if on == _hovering:
		return
	_hovering = on
	if on and _paw_cursor:
		Input.set_custom_mouse_cursor(_paw_cursor, Input.CURSOR_ARROW, _paw_cursor.get_size() / 2.0)
	else:
		Input.set_custom_mouse_cursor(null)
		petting.reset()


func _track_hover(mm: InputEventMouseMotion) -> void:
	var inside := get_rect().has_point(mm.position) and not _pressed and machine.current_name != "dragged"
	set_hover(inside)
	if inside and petting.feed(mm.relative.x, Time.get_ticks_msec() / 1000.0):
		interacted.emit("rubbed")


func is_dragging() -> bool:
	return machine != null and machine.current_name == "dragged"


func _on_click() -> void:
	if machine.current_name == "sleep":
		interacted.emit("woke")
		machine.change("idle")
		return
	interacted.emit("poke")


func _on_animation_finished(anim: StringName) -> void:
	if machine and machine.current:
		machine.current.on_animation_finished(anim)

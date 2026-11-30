class_name SpeechBubble
extends Control
## Piksel tarzı konuşma balonu. Pati'nin başının üstünde durur.

const MAX_TEXT_WIDTH := 240.0
const PADDING := Vector2(10, 8)
const FONT_SIZE := 15
const TEXT_COLOR := Color("2b1d2e")

var _bg: NinePatchRect
var _tail: TextureRect
var _label: Label
var _time_left := 0.0
var _text_size := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_bg = NinePatchRect.new()
	_bg.texture = load("res://assets/ui/bubble.png")
	_bg.patch_margin_left = 4
	_bg.patch_margin_top = 4
	_bg.patch_margin_right = 4
	_bg.patch_margin_bottom = 4
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_tail = TextureRect.new()
	_tail.texture = load("res://assets/ui/bubble_tail.png")
	_tail.stretch_mode = TextureRect.STRETCH_SCALE
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tail)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func show_text(text: String, duration: float) -> void:
	_label.text = text
	var font := _label.get_theme_font("font")
	var one_line := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var width := clampf(one_line.x + 2.0, 24.0, MAX_TEXT_WIDTH)
	_text_size = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, FONT_SIZE,
		-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	_text_size.x = width
	_label.position = PADDING
	_label.size = _text_size
	_bg.size = _text_size + PADDING * 2.0
	size = _bg.size + Vector2(0, 12)
	_time_left = duration
	visible = true


func hide_bubble() -> void:
	visible = false
	_time_left = 0.0


func _process(delta: float) -> void:
	if not visible or _time_left < 0.0:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		visible = false


## Balonu verilen dikdörtgenin (Pati) üstüne yerleştirir, pencere içinde tutar.
func follow(target: Rect2, area: Rect2, tail_scale: int) -> void:
	var bubble_size := _bg.size
	var x := target.get_center().x - bubble_size.x / 2.0
	var y := target.position.y - bubble_size.y - 10.0
	x = clampf(x, area.position.x + 4.0, area.end.x - bubble_size.x - 4.0)
	y = maxf(y, area.position.y + 4.0)
	position = Vector2(roundf(x), roundf(y))
	var ts := clampi(tail_scale / 2, 1, 3)
	_tail.size = Vector2(8, 5) * ts
	var tail_x := clampf(target.get_center().x - position.x - _tail.size.x / 2.0, 6.0, bubble_size.x - _tail.size.x - 6.0)
	_tail.position = Vector2(roundf(tail_x), bubble_size.y - ts)


func get_bubble_rect() -> Rect2:
	return Rect2(position, _bg.size + Vector2(0, _tail.size.y))

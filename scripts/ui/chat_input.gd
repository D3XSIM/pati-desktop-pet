class_name ChatInput
extends Control
## Karakterin hemen üstünde açılan küçük yazı kutusu (Codex maskotundaki gibi).
## Karaktere tıkla → kutu açılır → yaz, Enter'a bas → cevap konuşma balonunda görünür.
## Esc ya da karaktere tekrar tıklamak kutuyu kapatır.
## Görsel: assets/ui/input.png (proje sahibinin kutu tasarımı, tools/generate_ui.py).

signal submitted(text: String)
signal closed

const WIDTH := 280.0
const PAD_X := 14.0
const PAD_TOP := 11.0
const PAD_BOTTOM := 13.0
const FONT_SIZE := 15
const TEXT_COLOR := Color("321632")
const HINT_COLOR := Color("321632", 0.45)
const GAP := 6.0            # karakterin başı ile kutu arası

var _bg: NinePatchRect
var _edit: LineEdit
var _placeholder := ""


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = NinePatchRect.new()
	_bg.texture = load("res://assets/ui/input.png")
	_bg.patch_margin_left = 10
	_bg.patch_margin_right = 10
	_bg.patch_margin_top = 10
	_bg.patch_margin_bottom = 11
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_edit = LineEdit.new()
	_edit.flat = true
	_edit.max_length = 300
	_edit.caret_blink = true
	_edit.context_menu_enabled = false
	_edit.add_theme_font_size_override("font_size", FONT_SIZE)
	_edit.add_theme_color_override("font_color", TEXT_COLOR)
	_edit.add_theme_color_override("font_placeholder_color", HINT_COLOR)
	_edit.add_theme_color_override("caret_color", TEXT_COLOR)
	_edit.add_theme_color_override("selection_color", Color("e2bee6"))
	_edit.add_theme_color_override("font_selected_color", TEXT_COLOR)
	for style in ["normal", "focus", "read_only"]:
		_edit.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	_edit.text_submitted.connect(_on_submitted)
	_edit.gui_input.connect(_on_edit_input)
	add_child(_edit)

	var line_h := _edit.get_theme_font("font").get_height(FONT_SIZE)
	var h := ceilf(PAD_TOP + line_h + PAD_BOTTOM)
	size = Vector2(WIDTH, h)
	_bg.size = size
	_edit.position = Vector2(PAD_X, PAD_TOP - 2.0)
	_edit.size = Vector2(WIDTH - PAD_X * 2.0, line_h + 4.0)


## Kutuyu açar ve klavye odağını alır.
func open(placeholder: String) -> void:
	_placeholder = placeholder
	_edit.placeholder_text = placeholder
	_edit.editable = true
	visible = true
	get_window().grab_focus()      # arka plan penceresi odak alsın ki yazılabilsin
	_edit.grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	_edit.text = ""
	_edit.release_focus()
	closed.emit()


func set_text(text: String) -> void:
	_edit.text = text
	_edit.caret_column = text.length()


func is_empty() -> bool:
	return _edit.text.strip_edges().is_empty()


## Yapay zekâ düşünürken yazmayı kilitler.
func set_busy(busy: bool) -> void:
	_edit.editable = not busy
	_edit.placeholder_text = "Düşünüyor…" if busy else _placeholder
	if not busy and visible:
		_edit.grab_focus.call_deferred()


## Kutuyu karakterin başının üstüne yerleştirir, pencere içinde tutar. Kapladığı alanı döndürür.
func follow(target: Rect2, area: Rect2) -> Rect2:
	var x := target.get_center().x - size.x / 2.0
	var y := target.position.y - size.y - GAP
	x = clampf(x, area.position.x + 4.0, area.end.x - size.x - 4.0)
	y = maxf(y, area.position.y + 4.0)
	position = Vector2(x, y).round()
	return get_rect()


func _on_submitted(text: String) -> void:
	var t := text.strip_edges()
	if t.is_empty():
		return
	_edit.text = ""
	submitted.emit(t)


func _on_edit_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()

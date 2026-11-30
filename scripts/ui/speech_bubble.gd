class_name SpeechBubble
extends Control
## Piksel tarzı konuşma balonu. Pati'nin başının üstünde durur.
## Görseller tools/generate_ui.py ile üretilir (proje sahibinin balon tasarımı):
## krem iç, koyu kontur, üstte parlak çizgi, altta lila gölge, sağa kıvrılan kancalı kuyruk.
## Uzun cevaplar en fazla MAX_LINES satır gösterir; gerisi tekerlekle, kaydırma çubuğuyla
## ya da yazıyı tutup sürükleyerek okunur. Fare balonun üstündeyken balon kaybolmaz.

const PX := 2                            # 1 çizim pikseli = 2 ekran pikseli (generate_ui.SCALE)
const MARGIN := 5 * PX                   # 9-slice kenar payı (generate_ui.MARGIN)
const TAIL_OVERLAP := 3 * PX             # kuyruğun balonun alt bandına bindiği yükseklik
const MAX_TEXT_WIDTH := 240.0
const PAD_X := 7 * PX
const PAD_TOP := 5 * PX
const PAD_BOTTOM := 6 * PX               # lila bandın üstünde kalsın
const FONT_SIZE := 15
const TEXT_COLOR := Color("321632")
const MAX_LINES := 5                     # bundan uzun cevaplar kaydırılır
const SCROLL_W := 2 * PX                 # piksel kaydırma çubuğu genişliği
const SCROLL_GAP := 3 * PX               # yazı ile çubuk arası
const MIN_SCROLL_TIME := 12.0            # kaydırmalı balon en az bu kadar kalır
const AFTER_SCROLL_TIME := 5.0           # kaydırdıktan / fare çıktıktan sonra kalma süresi

var _bg: NinePatchRect
var _tail: TextureRect
var _scroll: ScrollContainer
var _label: Label
var _time_left := 0.0
var _text_size := Vector2.ZERO
var _line_h := 0.0
var _scrollable := false
var _hovered := false
var _dragging := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_bg = NinePatchRect.new()
	_bg.texture = load("res://assets/ui/bubble.png")
	_bg.patch_margin_left = MARGIN
	_bg.patch_margin_top = MARGIN
	_bg.patch_margin_right = MARGIN
	_bg.patch_margin_bottom = MARGIN
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_tail = TextureRect.new()
	_tail.texture = load("res://assets/ui/bubble_tail.png")
	_tail.stretch_mode = TextureRect.STRETCH_KEEP
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tail)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.add_theme_constant_override("scrollbar_v_separation", SCROLL_GAP)
	_scroll.gui_input.connect(_on_scroll_input)
	_scroll.mouse_entered.connect(func() -> void: _hovered = true)
	_scroll.mouse_exited.connect(_on_mouse_left)
	_style_scrollbar(_scroll.get_v_scroll_bar())
	add_child(_scroll)

	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Godot'nun kendiliğinden çevirisi kapalı: metin show_text'te açıkça çevrilir ki balonun
	# boyu (ölçülen metin) ile görünen metin aynı olsun.
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_scroll.add_child(_label)
	_line_h = _label.get_theme_font("font").get_height(FONT_SIZE) + _label.get_theme_constant("line_spacing")


## Balonun çizgileriyle uyumlu, köşesiz piksel kaydırma çubuğu.
func _style_scrollbar(bar: VScrollBar) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("e2bee6")
	var grab := StyleBoxFlat.new()
	grab.bg_color = TEXT_COLOR
	var grab_hi := StyleBoxFlat.new()
	grab_hi.bg_color = Color("6a3a6a")
	for box: StyleBoxFlat in [track, grab, grab_hi]:
		box.content_margin_left = SCROLL_W / 2.0
		box.content_margin_right = SCROLL_W / 2.0
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)
	bar.custom_minimum_size.x = SCROLL_W
	bar.mouse_entered.connect(func() -> void: _hovered = true)
	bar.mouse_exited.connect(_on_mouse_left)


## Sabit (Pati'nin kendi) cümleleri İngilizce arayüzde çevrilir; model cevapları sözlükte
## olmadığından olduğu gibi kalır.
func show_text(text: String, duration: float) -> void:
	text = Lang.t(text)
	_label.text = text
	var font := _label.get_theme_font("font")
	var one_line := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var width := clampf(one_line.x + 2.0, 24.0, MAX_TEXT_WIDTH)
	var lines := _count_lines(width)
	_scrollable = lines > MAX_LINES
	if _scrollable:   # çubuğa yer aç, yazıyı ona göre yeniden kır
		width = MAX_TEXT_WIDTH - SCROLL_W - SCROLL_GAP
		lines = _count_lines(width)
	_text_size = Vector2(width, lines * _line_h)
	_label.custom_minimum_size = _text_size
	var view_h := minf(_text_size.y, MAX_LINES * _line_h)
	var view_w: float = width + (SCROLL_W + SCROLL_GAP if _scrollable else 0.0)
	# Balonun boyu çizim pikseline (PX) yuvarlanır ki pikseller keskin kalsın.
	var box := Vector2(view_w, view_h) + Vector2(PAD_X * 2, PAD_TOP + PAD_BOTTOM)
	box = (box / PX).ceil() * PX
	_bg.size = box
	_scroll.position = Vector2(PAD_X, PAD_TOP + floorf((box.y - PAD_TOP - PAD_BOTTOM - view_h) / 2.0))
	_scroll.size = Vector2(view_w, view_h)
	_scroll.scroll_vertical = 0
	_tail.size = _tail.texture.get_size()
	size = _bg.size + Vector2(0, _tail_below())
	_time_left = maxf(duration, MIN_SCROLL_TIME) if _scrollable else duration
	_dragging = false
	visible = true


## Label'ın bu genişlikte kaç satıra kırılacağı (Label'ın kendi kırma kuralıyla).
func _count_lines(width: float) -> int:
	_label.custom_minimum_size = Vector2.ZERO
	_label.size = Vector2(width, _line_h)
	return maxi(_label.get_line_count(), 1)


func is_scrollable() -> bool:
	return _scrollable


func get_scroll() -> int:
	return _scroll.scroll_vertical


## Yazıyı satır satır kaydırır (pozitif = aşağı).
func scroll_lines(n: float) -> void:
	_scroll.scroll_vertical += int(roundf(n * _line_h))
	_keep_alive()


func _keep_alive() -> void:
	if _time_left >= 0.0:
		_time_left = maxf(_time_left, AFTER_SCROLL_TIME)


func _on_mouse_left() -> void:
	_hovered = false
	_keep_alive()


## Tekerlek bir satır kaydırır; sol tuşla tutup sürüklemek de yazıyı kaydırır.
func _on_scroll_input(event: InputEvent) -> void:
	if not _scrollable:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			scroll_lines(1.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			scroll_lines(-1.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		else:
			return
		_scroll.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_scroll.scroll_vertical -= int((event as InputEventMouseMotion).relative.y)
		_keep_alive()
		_scroll.accept_event()


func get_text() -> String:
	return _label.text


func hide_bubble() -> void:
	visible = false
	_time_left = 0.0


func _process(delta: float) -> void:
	if not visible or _time_left < 0.0 or _hovered or _dragging:
		return   # fare balonun üstündeyken okuyordur: kaybolma
	_time_left -= delta
	if _time_left <= 0.0:
		visible = false


func _tail_below() -> float:
	return _tail.texture.get_size().y - TAIL_OVERLAP


## Balonu verilen dikdörtgenin (karakter) üstüne yerleştirir, pencere içinde tutar.
func follow(target: Rect2, area: Rect2, _tail_scale := 0) -> void:
	var bubble_size := _bg.size
	var x := target.get_center().x - bubble_size.x / 2.0
	var y := target.position.y - bubble_size.y - _tail_below() - PX
	x = clampf(x, area.position.x + 4.0, area.end.x - bubble_size.x - 4.0)
	y = maxf(y, area.position.y + 4.0)
	position = (Vector2(x, y) / PX).round() * PX
	# Kuyruğun kıvrık ucu (sağ alt) karakterin başına baksın; köşelere taşmasın.
	var tw := _tail.texture.get_size().x
	var tail_x := clampf(target.get_center().x - position.x - tw * 0.7, MARGIN, bubble_size.x - MARGIN - tw)
	_tail.position = Vector2(roundf(tail_x / PX) * PX, bubble_size.y - TAIL_OVERLAP)


func get_bubble_rect() -> Rect2:
	return Rect2(position, _bg.size + Vector2(0, _tail_below()))

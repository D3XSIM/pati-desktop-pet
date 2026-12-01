class_name WardrobeWindow
extends Window
## Dolap ve başarımlar: seviye çubuğu, aksesuarlar (seviyeyle açılır), başarım listesi.

signal accessory_chosen(id: String)

var _level: Label
var _bar: ProgressBar
var _grid: GridContainer
var _seasonal: CheckBox
var _achievements: ItemList


func _init() -> void:
	title = "Dolap ve başarımlar"
	size = Vector2i(460, 520)
	min_size = Vector2i(380, 420)
	transient = true
	always_on_top = true
	visible = false
	wrap_controls = true
	close_requested.connect(hide)

	var root := UIHelpers.make_root(self)
	_level = Label.new()
	_level.add_theme_font_size_override("font_size", 18)
	root.add_child(_level)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 14
	root.add_child(_bar)
	root.add_child(UIHelpers.note("Sevdikçe, besledikçe, sohbet ettikçe, top oynadıkça ve odaklandıkça XP kazanırsın. Seviye atladıkça yeni aksesuarlar açılır."))

	var acc_title := Label.new()
	acc_title.text = "Aksesuarlar"
	root.add_child(acc_title)
	_grid = GridContainer.new()
	_grid.columns = 3
	root.add_child(_grid)
	_seasonal = CheckBox.new()
	_seasonal.text = "Kışın kendiliğinden giyinsin: Aralık'ta Noel kıyafeti, sonra bere (aksesuar seçili değilse)"
	_seasonal.toggled.connect(func(on: bool) -> void:
		Settings.set_value("general", "seasonal_outfit", on)
		accessory_chosen.emit(str(Settings.g("accessory"))))
	root.add_child(_seasonal)

	var ach_title := Label.new()
	ach_title.text = "Başarımlar"
	root.add_child(ach_title)
	_achievements = ItemList.new()
	_achievements.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_achievements)


func open() -> void:
	refresh()
	popup_centered()


func refresh() -> void:
	var p: PetProgress = SaveManager.progress
	var lvl := p.level()
	_level.text = Lang.t("Seviye %d · %d XP (sonraki seviye: %d XP)") % [lvl, p.xp, PetProgress.xp_for(lvl + 1)]
	_bar.value = p.level_progress()
	for c in _grid.get_children():
		c.queue_free()
	var current := str(Settings.g("accessory"))
	_grid.add_child(_item_button("", "Hiçbiri", null, true, current.is_empty()))
	for id: String in PetProgress.ACCESSORY_LEVELS:
		var tex: Texture2D = load("res://assets/accessories/%s.png" % id)
		var open_ := p.is_unlocked(id)
		var acc_name := Lang.t(str(PetProgress.ACCESSORY_NAMES[id]))
		var label := acc_name if open_ else Lang.t("%s (Seviye %d)") % [acc_name, int(PetProgress.ACCESSORY_LEVELS[id])]
		_grid.add_child(_item_button(id, label, tex, open_, current == id))
	_seasonal.set_pressed_no_signal(bool(Settings.g("seasonal_outfit")))
	_achievements.clear()
	for a: Array in PetProgress.ACHIEVEMENTS:
		var done := p.unlocked.has(str(a[0]))
		_achievements.add_item("%s %s — %s" % ["[✓]" if done else "[  ]", Lang.t(str(a[1])), Lang.t(str(a[2]))])
		if not done:
			_achievements.set_item_custom_fg_color(_achievements.item_count - 1, Color(0.6, 0.6, 0.65))


func _item_button(id: String, label: String, tex: Texture2D, enabled: bool, selected: bool) -> Button:
	var b := Button.new()
	b.text = label
	b.toggle_mode = true
	b.button_pressed = selected
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(130, 64)
	if tex:
		var img := tex.get_image()
		img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
		b.icon = ImageTexture.create_from_image(img)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not enabled:
		b.tooltip_text = Lang.t("Seviye %d'de açılır") % int(PetProgress.ACCESSORY_LEVELS.get(id, 0))
	b.pressed.connect(func() -> void:
		Settings.set_value("general", "accessory", id)
		accessory_chosen.emit(id)
		refresh())
	return b

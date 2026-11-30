class_name SettingsWindow
extends Window
## Ayarlar penceresi: Genel + Yapay Zekâ sekmeleri.

const SCALES := [1, 2, 3, 4]

var _packs: Array[Dictionary] = []

# Genel
var _pack_opt: OptionButton
var _scale_opt: OptionButton
var _mode_opt: OptionButton
var _corner_opt: OptionButton
var _speed: HSlider
var _pixel_opt: OptionButton
var _outline: CheckBox
var _top: CheckBox
var _autostart: CheckBox

# Yapay zekâ
var _preset_opt: OptionButton
var _url_row: Control
var _url: LineEdit
var _key_row: Control
var _key: LineEdit
var _model_row: Control
var _model: LineEdit
var _model_list: OptionButton
var _cmd_row: Control
var _cmd: LineEdit
var _cmd_note: Label
var _max_tokens: SpinBox
var _spontaneous: CheckBox
var _cloud_warn: Label
var _status: Label


func _init() -> void:
	title = "Pati Ayarları"
	size = Vector2i(520, 560)
	min_size = Vector2i(440, 480)
	transient = true
	always_on_top = true
	visible = false
	wrap_controls = true
	close_requested.connect(hide)

	var root := UIHelpers.make_root(self)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	tabs.add_child(_build_general())
	tabs.add_child(_build_ai())
	tabs.set_tab_title(0, "Genel")
	tabs.set_tab_title(1, "Yapay Zekâ")

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	var save := Button.new()
	save.text = "Kaydet"
	save.pressed.connect(func() -> void:
		apply()
		_set_status("Kaydedildi.", true))
	var close := Button.new()
	close.text = "Kapat"
	close.pressed.connect(func() -> void:
		apply()
		hide())
	buttons.add_child(save)
	buttons.add_child(close)
	root.add_child(buttons)


func _build_general() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_pack_opt = OptionButton.new()
	UIHelpers.row(v, "Karakter", _pack_opt)
	_scale_opt = UIHelpers.option(SCALES.map(func(s: int) -> String: return "%d×" % s))
	UIHelpers.row(v, "Boyut", _scale_opt)
	_mode_opt = UIHelpers.option(["Maskot (köşede durur)", "Gezgin (ekranda dolaşır)"])
	UIHelpers.row(v, "Mod", _mode_opt)
	_corner_opt = UIHelpers.option(["Sağ alt", "Sol alt"])
	UIHelpers.row(v, "Maskot köşesi", _corner_opt)
	_speed = HSlider.new()
	_speed.min_value = 0.5
	_speed.max_value = 2.0
	_speed.step = 0.1
	UIHelpers.row(v, "Yürüme hızı", _speed)
	_pixel_opt = UIHelpers.option(["Temiz voxel", "Hafif piksel", "Piksel", "İri piksel"])
	UIHelpers.row(v, "3D görünüm", _pixel_opt)
	_outline = CheckBox.new()
	_outline.text = "3D karakterlerin etrafına koyu kontur çiz"
	v.add_child(_outline)
	_top = CheckBox.new()
	_top.text = "Her zaman diğer pencerelerin üstünde"
	v.add_child(_top)
	_autostart = CheckBox.new()
	_autostart.text = "Bilgisayar açılınca başlat"
	v.add_child(_autostart)
	var open_packs := Button.new()
	open_packs.text = "Paket klasörünü aç"
	open_packs.pressed.connect(func() -> void: OS.shell_open(PackLoader.user_packs_dir()))
	v.add_child(open_packs)
	v.add_child(UIHelpers.note("Kendi karakterini yapmak için docs/pet-pack-format.md dosyasına bak. Klasörü paket klasörüne koy ve Pati'yi yeniden başlat."))
	var tab := MarginContainer.new()
	tab.name = "Genel"
	for side in ["left", "right", "top", "bottom"]:
		tab.add_theme_constant_override("margin_" + side, 8)
	tab.add_child(v)
	return tab


func _build_ai() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_preset_opt = UIHelpers.option(ProviderPresets.LIST.map(func(p: Dictionary) -> String: return p.name))
	_preset_opt.item_selected.connect(func(_i: int) -> void: _on_preset_changed(true))
	UIHelpers.row(v, "Sağlayıcı", _preset_opt)

	_url = LineEdit.new()
	_url.placeholder_text = "http://localhost:1234/v1"
	_url_row = UIHelpers.row(v, "Sunucu adresi", _url)

	_key = LineEdit.new()
	_key.secret = true
	_key_row = UIHelpers.row(v, "API anahtarı", _key)

	var model_box := HBoxContainer.new()
	_model = LineEdit.new()
	_model.placeholder_text = "boş = sunucudaki yüklü model"
	_model.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_box.add_child(_model)
	var list_btn := Button.new()
	list_btn.text = "Listele"
	list_btn.pressed.connect(_fetch_models)
	model_box.add_child(list_btn)
	_model_row = UIHelpers.row(v, "Model", model_box)
	_model_list = OptionButton.new()
	_model_list.visible = false
	_model_list.item_selected.connect(func(i: int) -> void: _model.text = _model_list.get_item_text(i))
	v.add_child(_model_list)

	_cmd = LineEdit.new()
	_cmd.placeholder_text = "llama-cli -m model.gguf -no-cnv --no-display-prompt -n 120 -p \"{prompt}\""
	_cmd_row = UIHelpers.row(v, "Komut şablonu", _cmd)
	_cmd_note = UIHelpers.note("Komut her mesajda çalışıp kapanır; model her seferinde yeniden yüklendiği için yavaştır ama arka planda hiçbir şey açık kalmaz. Daha hızlısı için terminalde llama-server çalıştırıp 'llama.cpp llama-server' seçeneğini kullan.")
	v.add_child(_cmd_note)

	_max_tokens = SpinBox.new()
	_max_tokens.min_value = 32
	_max_tokens.max_value = 4096
	_max_tokens.step = 8
	UIHelpers.row(v, "Max token", _max_tokens)

	_spontaneous = CheckBox.new()
	_spontaneous.text = "Olaylara kendiliğinden yorum yapsın (seyrek)"
	v.add_child(_spontaneous)

	_cloud_warn = UIHelpers.note("Uyarı: Bulut sağlayıcı seçtin. Sohbet mesajların bu sağlayıcının sunucusuna gönderilir ve kullanım ücreti API hesabına yansır.", Color(1.0, 0.75, 0.4))
	v.add_child(_cloud_warn)

	var test := Button.new()
	test.text = "Bağlantıyı test et"
	test.pressed.connect(_test)
	v.add_child(test)
	_status = UIHelpers.note("")
	v.add_child(_status)

	var scroll := ScrollContainer.new()
	scroll.name = "Yapay Zekâ"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	pad.add_child(v)
	scroll.add_child(pad)
	return scroll


func open() -> void:
	_load_values()
	if visible:
		grab_focus()
	else:
		popup_centered()


func _load_values() -> void:
	_packs = PackLoader.list_packs()
	_pack_opt.clear()
	for i in _packs.size():
		_pack_opt.add_item(_packs[i].name)
		if _packs[i].id == Settings.g("pack"):
			_pack_opt.select(i)
	_scale_opt.select(maxi(0, SCALES.find(int(Settings.g("scale")))))
	_mode_opt.select(0 if Settings.g("mode") == "mascot" else 1)
	_corner_opt.select(0 if Settings.g("corner") == "right" else 1)
	_speed.value = float(Settings.g("speed"))
	_pixel_opt.select(clampi(int(Settings.g("pixel_size")) - 1, 0, 3))
	_outline.button_pressed = bool(Settings.g("outline"))
	_top.button_pressed = bool(Settings.g("always_on_top"))
	_autostart.button_pressed = bool(Settings.g("autostart"))

	_preset_opt.select(ProviderPresets.index_of(str(Settings.ai("preset"))))
	_url.text = str(Settings.ai("base_url"))
	_model.text = str(Settings.ai("model"))
	_cmd.text = str(Settings.ai("command"))
	_max_tokens.value = int(Settings.ai("max_tokens"))
	_spontaneous.button_pressed = bool(Settings.ai("spontaneous"))
	_status.text = ""
	_on_preset_changed(false)


func _current_preset() -> Dictionary:
	return ProviderPresets.LIST[_preset_opt.selected]


func _on_preset_changed(user_changed: bool) -> void:
	var p := _current_preset()
	if user_changed:
		_url.text = ""
		_model.text = ""
		_model_list.visible = false
	_url_row.visible = ProviderPresets.uses_url(p)
	_url.placeholder_text = str(p.get("url", "")) if not str(p.get("url", "")).is_empty() else "http://sunucu:port/v1"
	_model_row.visible = ProviderPresets.uses_url(p)
	_model.placeholder_text = str(p.get("default_model", "")) if p.has("default_model") else "boş = sunucudaki yüklü model"
	_key_row.visible = ProviderPresets.uses_key(p)
	_key.text = ""
	if Secrets.from_env():
		_key.placeholder_text = "PATI_API_KEY ortam değişkeninden okunuyor"
	elif Secrets.has_api_key(p.id):
		_key.placeholder_text = "Kayıtlı: %s (değiştirmek için yaz)" % Secrets.mask(Secrets.get_api_key(p.id))
	else:
		_key.placeholder_text = "Anahtarını buraya yapıştır" if p.get("needs_key", false) else "(isteğe bağlı)"
	_cmd_row.visible = p.kind == "command"
	_cmd_note.visible = p.kind == "command"
	_cloud_warn.visible = bool(p.get("cloud", false))


## Formdaki değerleri kaydeder.
func apply() -> void:
	if not _packs.is_empty():
		Settings.set_value("general", "pack", _packs[_pack_opt.selected].id)
	Settings.set_value("general", "scale", SCALES[_scale_opt.selected])
	Settings.set_value("general", "mode", "mascot" if _mode_opt.selected == 0 else "roam")
	Settings.set_value("general", "corner", "right" if _corner_opt.selected == 0 else "left")
	Settings.set_value("general", "speed", snappedf(_speed.value, 0.1))
	Settings.set_value("general", "pixel_size", _pixel_opt.selected + 1)
	Settings.set_value("general", "outline", _outline.button_pressed)
	Settings.set_value("general", "always_on_top", _top.button_pressed)
	if _autostart.button_pressed != bool(Settings.g("autostart")):
		var err := Autostart.set_enabled(_autostart.button_pressed)
		if err.is_empty():
			Settings.set_value("general", "autostart", _autostart.button_pressed)
		else:
			_autostart.button_pressed = bool(Settings.g("autostart"))
			_set_status(err, false)

	var p := _current_preset()
	Settings.set_value("ai", "preset", p.id)
	Settings.set_value("ai", "base_url", _url.text.strip_edges())
	Settings.set_value("ai", "model", _model.text.strip_edges())
	Settings.set_value("ai", "command", _cmd.text.strip_edges())
	Settings.set_value("ai", "max_tokens", int(_max_tokens.value))
	Settings.set_value("ai", "spontaneous", _spontaneous.button_pressed)
	if not _key.text.strip_edges().is_empty():
		if Secrets.set_api_key(p.id, _key.text):
			_key.text = ""
			_on_preset_changed(false)
		else:
			_set_status("Anahtar kaydedilemedi.", false)


func _test() -> void:
	apply()
	_set_status("Deneniyor…", true)
	var res: Dictionary = await Brain.test_connection()
	_set_status(res.message, res.ok)


func _fetch_models() -> void:
	apply()
	_set_status("Model listesi alınıyor…", true)
	var res: Dictionary = await Brain.list_models()
	if not res.ok:
		_set_status("Liste alınamadı: " + str(res.error), false)
		return
	_model_list.clear()
	for m in res.models:
		_model_list.add_item(m)
	_model_list.visible = not res.models.is_empty()
	_set_status("%d model bulundu. Listeden seç." % res.models.size() if not res.models.is_empty() else "Sunucuda model bulunamadı.", not res.models.is_empty())


func _set_status(text: String, ok: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(0.55, 0.9, 0.55) if ok else Color(1.0, 0.5, 0.5))

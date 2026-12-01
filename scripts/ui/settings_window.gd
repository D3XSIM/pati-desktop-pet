class_name SettingsWindow
extends Window
## Ayarlar penceresi: Genel + Yapay Zekâ sekmeleri.

const SCALES := [1, 2, 3, 4]

var _packs: Array[Dictionary] = []

# Genel
var _lang_opt: OptionButton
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
var _tools: CheckBox
var _sense: CheckBox
var _focus_min: SpinBox
var _city: LineEdit
var _updates: CheckBox
var _cal_url: LineEdit
var _cal_notify: CheckBox
var _break_min: SpinBox
var _look: CheckBox
var _agent: CheckBox
var _web_opt: OptionButton
var _searx: LineEdit
var _searx_row: Control
var _brave_key: LineEdit
var _brave_row: Control
var _web_note: Label
var _cloud_warn: Label
var _mail_addr: LineEdit
var _mail_pass: LineEdit
var _imap_host: LineEdit
var _imap_port: SpinBox
var _smtp_host: LineEdit
var _smtp_port: SpinBox
var _mail_notify: CheckBox
var _mail_status: Label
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
	tabs.add_child(_build_email())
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
	# Dil seçimi hemen uygulanır ve kaydedilir (Kaydet'e basmak gerekmez).
	_lang_opt = UIHelpers.option(["Otomatik (sistem dili)", "Türkçe", "English"])
	_lang_opt.item_selected.connect(func(i: int) -> void:
		var code: String = Lang.LANGUAGES[i]
		Settings.set_value("general", "language", code)
		Lang.set_language(code))
	UIHelpers.row(v, "Dil / Language", _lang_opt)
	v.add_child(UIHelpers.note("Dil hemen değişir; bazı metinler (konuşma balonundaki eski cümleler, açık listeler) Pati yeniden başlayınca güncellenir."))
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
	_sense = CheckBox.new()
	_sense.text = "Ekranımı anlasın: müzikte dans, okurken gözlük, uzaklaşınca uyuma"
	_sense.tooltip_text = "Yalnızca öndeki pencerenin adı ve hoparlörden ses gelip gelmediği okunur. Ekran görüntüsü alınmaz, hiçbir şey kaydedilmez ya da gönderilmez. (Windows)"
	_sense.disabled = OS.get_name() != "Windows"
	v.add_child(_sense)
	_focus_min = SpinBox.new()
	_focus_min.min_value = 5
	_focus_min.max_value = 120
	_focus_min.suffix = Lang.t("dk")
	_break_min = SpinBox.new()
	_break_min.min_value = 1
	_break_min.max_value = 60
	_break_min.suffix = Lang.t("dk")
	var focus_box := HBoxContainer.new()
	focus_box.add_child(_focus_min)
	var mola := Label.new()
	mola.text = "  Mola"
	focus_box.add_child(mola)
	focus_box.add_child(_break_min)
	UIHelpers.row(v, "Odak modu", focus_box)
	_city = LineEdit.new()
	_city.placeholder_text = "ör. İstanbul (hava durumu için)"
	UIHelpers.row(v, "Şehir", _city)
	_updates = CheckBox.new()
	_updates.text = "Yeni sürüm çıkınca haber ver (günde bir kez GitHub'a bakar)"
	v.add_child(_updates)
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

	_tools = CheckBox.new()
	_tools.text = "Araç kullanabilsin: saat, hatırlatıcı, hesap makinesi, hafıza, internette arama"
	_tools.tooltip_text = "Araçlar dosyalara ya da başka programlara erişmez. İnternette arama açıksa yalnızca arama sorgusu seçtiğin servise gider."
	v.add_child(_tools)

	_web_opt = UIHelpers.option(WebSearch.BACKEND_NAMES)
	_web_opt.item_selected.connect(func(_i: int) -> void: _update_web_rows())
	UIHelpers.row(v, "İnternette arama", _web_opt)
	_searx = LineEdit.new()
	_searx.placeholder_text = "http://localhost:8888"
	_searx_row = UIHelpers.row(v, "SearXNG adresi", _searx)
	_brave_key = LineEdit.new()
	_brave_key.secret = true
	_brave_row = UIHelpers.row(v, "Brave API anahtarı", _brave_key)
	_web_note = UIHelpers.note("")
	v.add_child(_web_note)

	_look = CheckBox.new()
	_look.text = "Ekranıma bakabilsin (yalnızca \"ekranıma bak\" dediğimde)"
	_look.tooltip_text = "Ekran görüntüsü yalnızca sen isteyince alınır ve seçili modele gönderilir. Bulut sağlayıcıda görüntü o şirketin sunucusuna gider. Görüntü anlayabilen bir model gerekir (ör. Qwen2.5-VL, Gemma 3, Claude)."
	v.add_child(_look)

	_agent = CheckBox.new()
	_agent.text = "Bilgisayarda iş yapabilsin (program, site, dosya açma; not yazma; klasör düzenleme)"
	_agent.tooltip_text = "Kuki istediğinde program ve site açar, dosya bulur, Belgeler → Pati Notları klasörüne not yazar. Dosya taşımak gibi bir şeyi değiştirmeden önce her seferinde izin ister. Hiçbir dosyayı silmez, program dosyalarını açmaz."
	v.add_child(_agent)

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


func _build_email() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.add_child(UIHelpers.note("Pati okunmamış e-postalarını kontrol edebilir ve senin için taslak hazırlayabilir. Gelen kutun yalnızca okunur, postalar okundu yapılmaz; Pati sen \"Gönder\"e basmadan hiçbir şey göndermez."))
	_mail_addr = LineEdit.new()
	_mail_addr.placeholder_text = "adin@gmail.com"
	_mail_addr.text_changed.connect(func(_t: String) -> void: _update_mail_placeholders())
	UIHelpers.row(v, "E-posta adresi", _mail_addr)
	_mail_pass = LineEdit.new()
	_mail_pass.secret = true
	UIHelpers.row(v, "Uygulama şifresi", _mail_pass)
	_imap_host = LineEdit.new()
	_imap_port = SpinBox.new()
	_imap_port.max_value = 65535
	var imap_box := HBoxContainer.new()
	_imap_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imap_box.add_child(_imap_host)
	imap_box.add_child(_imap_port)
	UIHelpers.row(v, "IMAP (okuma)", imap_box)
	_smtp_host = LineEdit.new()
	_smtp_port = SpinBox.new()
	_smtp_port.max_value = 65535
	var smtp_box := HBoxContainer.new()
	_smtp_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	smtp_box.add_child(_smtp_host)
	smtp_box.add_child(_smtp_port)
	UIHelpers.row(v, "SMTP (gönderme)", smtp_box)
	_mail_notify = CheckBox.new()
	_mail_notify.text = "Yeni e-posta gelince haber ver (10 dakikada bir bakar)"
	v.add_child(_mail_notify)
	v.add_child(UIHelpers.note("Normal şifren çalışmaz; \"uygulama şifresi\" gerekir. Gmail: Google Hesabı → Güvenlik → 2 Adımlı Doğrulama'yı aç → Uygulama şifreleri. Yandex, Yahoo ve iCloud'da da benzer bir ayar var. Outlook/Hotmail şimdilik desteklenmiyor (Microsoft uygulama şifresine izin vermiyor). Şifre bu bilgisayarda şifreli saklanır. Bulut yapay zekâ kullanıyorsan e-posta başlıkların (gönderen, konu) o servise gider."))
	var cal_title := Label.new()
	cal_title.text = "Takvim"
	v.add_child(cal_title)
	_cal_url = LineEdit.new()
	_cal_url.secret = true
	UIHelpers.row(v, "iCal adresi", _cal_url)
	_cal_notify = CheckBox.new()
	_cal_notify.text = "Etkinliklerden 10 dakika önce hatırlat"
	v.add_child(_cal_notify)
	v.add_child(UIHelpers.note("Google Takvim: Ayarlar → takvimin → \"iCal biçimindeki gizli adres\". Adres şifreli saklanır, kimseyle paylaşma. Outlook ve Apple takviminin \"yayınla\" (ICS) adresleri de çalışır."))
	var test := Button.new()
	test.text = "Bağlantıyı dene"
	test.pressed.connect(_test_mail)
	v.add_child(test)
	_mail_status = UIHelpers.note("")
	v.add_child(_mail_status)
	var tab := ScrollContainer.new()
	tab.name = "E-posta ve takvim"
	tab.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	pad.add_child(v)
	tab.add_child(pad)
	return tab


## Adresin alan adına göre sunucu adlarını ipucu olarak gösterir (boş bırakılırsa bunlar kullanılır).
func _update_mail_placeholders() -> void:
	var known := EmailClient.provider_for(_mail_addr.text)
	_imap_host.placeholder_text = str(known.get("imap", "imap.ornek.com"))
	_smtp_host.placeholder_text = str(known.get("smtp", "smtp.ornek.com"))
	_mail_pass.placeholder_text = "••••••••" if Secrets.has_api_key("email") else "xxxx xxxx xxxx xxxx"


func _test_mail() -> void:
	apply()
	_mail_status.text = "Deneniyor…"
	var client := EmailClient.from_settings()
	if not client.is_configured():
		_mail_status.text = "Adresi ve uygulama şifresini gir."
		return
	var r: Dictionary = await Brain.run_blocking(client.check_unread.bind(1))
	if r.ok:
		_mail_status.text = Lang.t("Bağlandı! Okunmamış e-posta: %d") % int(r.total)
	else:
		_mail_status.text = Secrets.redact(str(r.error), client.password)


func _load_values() -> void:
	_lang_opt.select(maxi(0, Lang.LANGUAGES.find(str(Settings.g("language")))))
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
	_sense.button_pressed = bool(Settings.g("sense_screen"))
	_focus_min.value = int(Settings.g("focus_minutes"))
	_city.text = str(Settings.g("city"))
	_updates.button_pressed = bool(Settings.g("check_updates"))
	_cal_url.text = ""
	_cal_url.placeholder_text = "(kayıtlı — değiştirmek için yeni adres yapıştır)" if Secrets.has_api_key("calendar") else "https://calendar.google.com/calendar/ical/.../basic.ics"
	_cal_notify.button_pressed = bool(Settings.g("calendar_notify"))
	_break_min.value = int(Settings.g("break_minutes"))

	_preset_opt.select(ProviderPresets.index_of(str(Settings.ai("preset"))))
	_url.text = str(Settings.ai("base_url"))
	_model.text = str(Settings.ai("model"))
	_cmd.text = str(Settings.ai("command"))
	_max_tokens.value = int(Settings.ai("max_tokens"))
	_spontaneous.button_pressed = bool(Settings.ai("spontaneous"))
	_tools.button_pressed = bool(Settings.ai("tools"))
	_mail_addr.text = str(Settings.get_value("email", "address"))
	_mail_pass.text = ""
	_imap_host.text = str(Settings.get_value("email", "imap_host"))
	_imap_port.value = int(Settings.get_value("email", "imap_port"))
	_smtp_host.text = str(Settings.get_value("email", "smtp_host"))
	_smtp_port.value = int(Settings.get_value("email", "smtp_port"))
	_mail_notify.button_pressed = bool(Settings.get_value("email", "notify"))
	_update_mail_placeholders()
	_look.button_pressed = bool(Settings.ai("screen_look"))
	_agent.button_pressed = bool(Settings.ai("agent"))
	_web_opt.selected = maxi(0, WebSearch.BACKENDS.find(WebSearch.backend()))
	_searx.text = str(Settings.ai("searxng_url"))
	_brave_key.text = ""
	_update_web_rows()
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
		_key.placeholder_text = Lang.t("Kayıtlı: %s (değiştirmek için yaz)") % Secrets.mask(Secrets.get_api_key(p.id))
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
	Settings.set_value("general", "sense_screen", _sense.button_pressed)
	Settings.set_value("general", "focus_minutes", int(_focus_min.value))
	Settings.set_value("general", "city", _city.text.strip_edges())
	Settings.set_value("general", "check_updates", _updates.button_pressed)
	Settings.set_value("general", "calendar_notify", _cal_notify.button_pressed)
	if not _cal_url.text.strip_edges().is_empty():
		if Secrets.set_api_key("calendar", _cal_url.text.strip_edges()):
			_cal_url.text = ""
			_cal_url.placeholder_text = "(kayıtlı — değiştirmek için yeni adres yapıştır)"
	Settings.set_value("general", "break_minutes", int(_break_min.value))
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
	Settings.set_value("ai", "tools", _tools.button_pressed)
	var addr := _mail_addr.text.strip_edges()
	Settings.set_value("email", "address", addr)
	var known := EmailClient.provider_for(addr)
	Settings.set_value("email", "imap_host", _imap_host.text.strip_edges())
	Settings.set_value("email", "smtp_host", _smtp_host.text.strip_edges())
	# Sunucu adları boşsa bilinen servisin portları kullanılır.
	Settings.set_value("email", "imap_port", int(_imap_port.value) if not _imap_host.text.strip_edges().is_empty() or known.is_empty() else int(known.imap_port))
	Settings.set_value("email", "smtp_port", int(_smtp_port.value) if not _smtp_host.text.strip_edges().is_empty() or known.is_empty() else int(known.smtp_port))
	Settings.set_value("email", "notify", _mail_notify.button_pressed)
	if not _mail_pass.text.strip_edges().is_empty():
		if Secrets.set_api_key("email", _mail_pass.text.strip_edges().replace(" ", "")):
			_mail_pass.text = ""
		else:
			_set_status("E-posta şifresi kaydedilemedi.", false)
	Settings.set_value("ai", "screen_look", _look.button_pressed)
	Settings.set_value("ai", "agent", _agent.button_pressed)
	Settings.set_value("ai", "web_search", WebSearch.BACKENDS[_web_opt.selected])
	Settings.set_value("ai", "searxng_url", _searx.text.strip_edges())
	if not _brave_key.text.strip_edges().is_empty():
		if Secrets.set_api_key("brave", _brave_key.text):
			_brave_key.text = ""
			_update_web_rows()
		else:
			_set_status("Brave anahtarı kaydedilemedi.", false)
	if not _key.text.strip_edges().is_empty():
		if Secrets.set_api_key(p.id, _key.text):
			_key.text = ""
			_on_preset_changed(false)
		else:
			_set_status("Anahtar kaydedilemedi.", false)


func _update_web_rows() -> void:
	var b: String = WebSearch.BACKENDS[_web_opt.selected]
	_searx_row.visible = b == "searxng"
	_brave_row.visible = b == "brave"
	if b == "brave":
		_brave_key.placeholder_text = Secrets.mask(Secrets.get_api_key("brave")) if Secrets.has_api_key("brave") else "BSA..."
	_web_note.text = {
		"wikipedia": "Anahtar gerekmez. Yalnızca arama sorgusu Wikipedia'ya gönderilir; sohbetin gitmez. Tanımlar, kişiler, yerler için iyidir; güncel haberler için Brave daha iyi.",
		"brave": "search.brave.com/api adresinden ücretsiz anahtar alabilirsin. Yalnızca arama sorgusu Brave'e gider.",
		"searxng": "Kendi kurduğun açık kaynak SearXNG sunucusu. Sunucu ayarlarında 'json' biçimi açık olmalı.",
		"claude": "Yalnızca sağlayıcı Anthropic Claude ise çalışır. Arama Anthropic'te yapılır ve API hesabından ücretlendirilir.",
		"off": "Pati internette arama yapmaz.",
	}.get(b, "")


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
		_set_status(Lang.t("Liste alınamadı: %s") % str(res.error), false)
		return
	_model_list.clear()
	for m in res.models:
		_model_list.add_item(m)
	_model_list.visible = not res.models.is_empty()
	_set_status(Lang.t("%d model bulundu. Listeden seç.") % res.models.size() if not res.models.is_empty() else Lang.t("Sunucuda model bulunamadı."), not res.models.is_empty())


func _set_status(text: String, ok: bool) -> void:
	_status.text = Lang.t(text)
	_status.add_theme_color_override("font_color", Color(0.55, 0.9, 0.55) if ok else Color(1.0, 0.5, 0.5))

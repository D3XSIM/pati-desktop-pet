class_name EmailDraftWindow
extends Window
## Yapay zekânın hazırladığı e-posta taslağı. Posta YALNIZCA kullanıcı burada "Gönder"e basınca gider.
## Gönderme ayarlanmamışsa taslak e-posta uygulamasında açılabilir (mailto).

signal sent(to: String)

var _to: LineEdit
var _subject: LineEdit
var _body: TextEdit
var _send: Button
var _status: Label


func _init() -> void:
	title = "E-posta taslağı"
	size = Vector2i(480, 420)
	min_size = Vector2i(380, 320)
	transient = true
	always_on_top = true
	visible = false
	wrap_controls = true
	close_requested.connect(hide)

	var root := UIHelpers.make_root(self)
	root.add_child(UIHelpers.note("Pati bu taslağı hazırladı. Kontrol et, istediğin gibi düzelt. Sen \"Gönder\"e basmadan hiçbir şey gönderilmez."))
	_to = LineEdit.new()
	_to.placeholder_text = "alici@ornek.com"
	UIHelpers.row(root, "Kime", _to, 70)
	_subject = LineEdit.new()
	UIHelpers.row(root, "Konu", _subject, 70)
	_body = TextEdit.new()
	_body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body)
	_status = UIHelpers.note("")
	root.add_child(_status)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	var mailto := Button.new()
	mailto.text = "E-posta uygulamasında aç"
	mailto.pressed.connect(_open_mailto)
	buttons.add_child(mailto)
	var cancel := Button.new()
	cancel.text = "İptal"
	cancel.pressed.connect(hide)
	buttons.add_child(cancel)
	_send = Button.new()
	_send.text = "Gönder"
	_send.pressed.connect(_on_send)
	buttons.add_child(_send)
	root.add_child(buttons)


func open(to: String, subject: String, body: String) -> void:
	_to.text = to
	_subject.text = subject
	_body.text = body
	var can := EmailClient.from_settings().can_send()
	_send.disabled = not can
	_send.tooltip_text = "" if can else "Göndermek için Ayarlar → E-posta bölümünü doldur."
	_status.text = "" if can else "E-posta gönderme ayarlanmamış; taslağı e-posta uygulamanda açabilirsin."
	popup_centered()
	_to.grab_focus() if to.is_empty() else _body.grab_focus()


func _on_send() -> void:
	var to := _to.text.strip_edges()
	if to.is_empty():
		_status.text = "Alıcı adresini yaz."
		return
	_send.disabled = true
	_status.text = "Gönderiliyor…"
	var client := EmailClient.from_settings()
	var res: Dictionary = await Brain.run_blocking(client.send.bind(to, _subject.text, _body.text))
	_send.disabled = false
	if res.ok:
		_status.text = ""
		hide()
		sent.emit(to)
	else:
		_status.text = Secrets.redact(str(res.error), client.password)


func _open_mailto() -> void:
	var url := "mailto:%s?subject=%s&body=%s" % [_to.text.strip_edges().uri_encode().replace("%40", "@"),
		_subject.text.uri_encode(), _body.text.uri_encode()]
	OS.shell_open(url)
	hide()

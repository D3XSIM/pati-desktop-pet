class_name ChatWindow
extends Window
## Pati ile sohbet penceresi.

var _log: RichTextLabel
var _input: LineEdit
var _send: Button
var _status: Label


func _init() -> void:
	title = "Pati ile sohbet"
	size = Vector2i(380, 460)
	min_size = Vector2i(300, 300)
	transient = true
	always_on_top = true
	visible = false
	wrap_controls = true
	close_requested.connect(hide)

	var root := UIHelpers.make_root(self)
	_status = UIHelpers.note("")
	root.add_child(_status)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_log)

	var h := HBoxContainer.new()
	_input = LineEdit.new()
	_input.placeholder_text = "Bir şey yaz ve Enter'a bas…"
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.max_length = 500
	_input.text_submitted.connect(func(_t: String) -> void: _submit())
	h.add_child(_input)
	_send = Button.new()
	_send.text = "Gönder"
	_send.pressed.connect(_submit)
	h.add_child(_send)
	root.add_child(h)

	var clear := Button.new()
	clear.text = "Hafızayı temizle"
	clear.flat = true
	clear.pressed.connect(func() -> void:
		Brain.clear_memory()
		_log.clear()
		add_system("Hafıza temizlendi."))
	root.add_child(clear)


func _ready() -> void:
	Brain.reply_ready.connect(func(reply: String, _a: String, _m: int) -> void: add_pet(reply))
	Brain.failed.connect(func(msg: String) -> void:
		add_system(msg)
		_set_busy(false))
	Brain.thinking_started.connect(func() -> void: _set_busy(true))


func open() -> void:
	_status.text = Brain.describe()
	if _log.get_parsed_text().is_empty():
		for m in Brain.memory.history:
			if m.role == "user":
				add_user(m.content)
			else:
				add_pet(m.content)
		if not Brain.is_enabled():
			add_system("Yapay zekâ kapalı. Sağ tık → Ayarlar → Yapay Zekâ bölümünden LM Studio, terminal modeli ya da API anahtarı bağlayabilirsin.")
	if visible:
		grab_focus()
	else:
		popup_centered()
	_input.grab_focus()


func add_user(text: String) -> void:
	_log.append_text("[color=#9fb4ff][b]Sen:[/b][/color] %s\n" % _escape(text))


func add_pet(text: String) -> void:
	var name := str(Brain.pack.get("name", "Pati"))
	_log.append_text("[color=#f4a259][b]%s:[/b][/color] %s\n" % [_escape(name), _escape(text)])
	_set_busy(false)


func add_system(text: String) -> void:
	_log.append_text("[color=#a0a0b0][i]%s[/i][/color]\n" % _escape(text))


func _submit() -> void:
	var text := _input.text.strip_edges()
	if text.is_empty() or Brain.busy:
		return
	_input.clear()
	add_user(text)
	Brain.ask(text)


func _set_busy(value: bool) -> void:
	_send.disabled = value
	_send.text = "…" if value else "Gönder"


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")

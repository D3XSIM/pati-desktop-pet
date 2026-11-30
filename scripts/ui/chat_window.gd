class_name ChatWindow
extends Window
## Sohbet geçmişi penceresi.
## Solda tüm eski sohbetler (gün gün, en yeni üstte) ve arama kutusu; sağda seçili sohbet.
## Her sohbetin altında aynı konudan bahseden "ilgili sohbetler" bağlantıları vardır.
## Alttaki kutudan yazınca en son sohbete devam edilir.

var _log: RichTextLabel
var _input: LineEdit
var _send: Button
var _status: Label
var _list: ItemList
var _search: LineEdit
var _sessions: Array[Dictionary] = []
var _shown: Array[int] = []      # listede görünen sohbetlerin _sessions içindeki sırası
var _viewing := -1               # açık sohbet (-1 = en son sohbet)


func _init() -> void:
	title = "Pati ile sohbetler"
	size = Vector2i(760, 500)
	min_size = Vector2i(520, 320)
	transient = true
	always_on_top = true
	visible = false
	wrap_controls = true
	close_requested.connect(hide)

	var root := UIHelpers.make_root(self)
	_status = UIHelpers.note("")
	root.add_child(_status)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 0
	root.add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 230
	_search = LineEdit.new()
	_search.placeholder_text = "Sohbetlerde ara…"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: _refresh_list())
	left.add_child(_search)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i: int) -> void: _show_session(_shown[i]))
	left.add_child(_list)
	split.add_child(left)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.meta_clicked.connect(_on_link)
	right.add_child(_log)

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
	right.add_child(h)

	var tools := HBoxContainer.new()
	var recall := Button.new()
	recall.text = "Neleri hatırlıyor?"
	recall.flat = true
	recall.pressed.connect(_show_memory)
	tools.add_child(recall)
	var clear := Button.new()
	clear.text = "Hafızayı temizle"
	clear.flat = true
	clear.pressed.connect(func() -> void:
		Brain.clear_memory()
		_log.clear()
		_refresh_list()
		add_system("Hafıza temizlendi. Eski sohbetler ve hatırladıkları silindi."))
	tools.add_child(clear)
	right.add_child(tools)
	split.add_child(right)


func _ready() -> void:
	Brain.reply_ready.connect(func(reply: String, _a: String, _m: int) -> void:
		if _viewing == -1:
			add_pet(reply)
		_set_busy(false)
		if visible:
			_refresh_list())
	Brain.failed.connect(func(msg: String) -> void:
		add_system(msg)
		_set_busy(false))
	Brain.thinking_started.connect(func() -> void: _set_busy(true))
	Brain.tool_used.connect(func(tool: String, summary: String) -> void:
		if _viewing == -1:
			add_system(Lang.t("Araç: %s%s") % [tool, (" → " + summary) if not summary.is_empty() else ""]))


func open() -> void:
	_status.text = Brain.describe()
	_refresh_list()
	_show_session(_sessions.size() - 1)
	if not Brain.is_enabled():
		add_system("Yapay zekâ kapalı. Sağ tık → Ayarlar → Yapay Zekâ bölümünden LM Studio, terminal modeli ya da API anahtarı bağlayabilirsin.")
	if visible:
		grab_focus()
	else:
		popup_centered()
	_input.grab_focus()


# --------------------------------------------------------------- Liste

func _refresh_list() -> void:
	_sessions = Brain.memory.sessions()
	var q := _search.text.strip_edges()
	var keep: Array[int] = []
	if q.is_empty():
		for j in _sessions.size():
			keep.append(j)
	else:
		keep = Brain.memory.search_sessions(_sessions, q)
	keep.reverse()   # en yeni üstte
	_shown = keep
	_list.clear()
	var at := PetMemory.now()
	for j in _shown:
		var s := _sessions[j]
		var label := "%s · %s" % [PetMemory.session_label(int(s.start), at), s.title]
		_list.add_item(label)
		_list.set_item_tooltip(_list.item_count - 1, Lang.t("%d mesaj") % int(s.count))
	if _shown.is_empty():
		_list.add_item("(sohbet yok)" if q.is_empty() else "(bulunamadı)")
		_list.set_item_disabled(0, true)
		_shown = [-1]


## Bir sohbeti sağda gösterir; altına ilgili eski sohbetlerin bağlantılarını ekler.
func _show_session(j: int) -> void:
	_log.clear()
	if j < 0 or j >= _sessions.size():
		_viewing = -1
		return
	_viewing = -1 if j == _sessions.size() - 1 else j
	var s := _sessions[j]
	var at := PetMemory.now()
	_log.append_text("[color=#a0a0b0][b]%s[/b] · %s[/color]\n" % [
		_escape(PetMemory.session_label(int(s.start), at)), Lang.t("%d mesaj") % int(s.count)])
	var mem := Brain.memory
	for i in range(int(s.from), int(s.to) + 1):
		var m: Dictionary = mem.history[i]
		if m.role == "user":
			add_user(str(m.content))
		else:
			add_pet(str(m.content))
	var related := mem.related_sessions(_sessions, j)
	if not related.is_empty():
		var links: Array[String] = []
		for r in related:
			var o := _sessions[int(r.index)]
			links.append("[url=s:%d]%s · %s[/url]" % [int(r.index), _escape(PetMemory.session_label(int(o.start), at)), _escape(str(o.title))])
		_log.append_text("\n[color=#a0a0b0]%s[/color] %s\n" % [Lang.t("İlgili sohbetler:"), " | ".join(links)])
	if _viewing != -1:
		_log.append_text("[color=#a0a0b0][i]%s[/i][/color]\n" % Lang.t("Bu eski bir sohbet. Aşağıya yazarsan en son sohbetten devam edilir."))
	for k in _shown.size():
		if _shown[k] == j:
			_list.select(k)


func _on_link(meta: Variant) -> void:
	var m := str(meta)
	if m.begins_with("s:"):
		_search.text = ""
		_refresh_list()
		_show_session(int(m.substr(2)))


# --------------------------------------------------------------- Mesajlar

## Pati'nin senin hakkında hatırladıklarını gösterir (hepsi yalnızca bu bilgisayarda).
func _show_memory() -> void:
	var m := Brain.memory
	var lines: Array[String] = []
	if m.facts.has("user_name"):
		lines.append(Lang.t("Adın: %s") % m.facts.user_name)
	if m.facts.has("age"):
		lines.append(Lang.t("Yaşın: %d") % int(m.facts.age))
	if m.facts.has("city"):
		lines.append(Lang.t("Şehrin: %s") % m.facts.city)
	var at := PetMemory.now()
	for n in m.notes:
		var when := PetMemory.relative_time(int(n.t), at)
		lines.append("%s%s" % [when + ": " if not when.is_empty() else "", n.text])
	if lines.is_empty():
		add_system("Henüz senin hakkında hatırladığı bir şey yok. Kendinden bahset!")
		return
	add_system(Lang.t("Hatırladıkları (%d sohbet, %d mesaj saklı):\n• %s") % [
		m.sessions().size(), m.history.size(), "\n• ".join(lines)])


func add_user(text: String) -> void:
	_log.append_text("[color=#9fb4ff][b]%s[/b][/color] %s\n" % [Lang.t("Sen:"), _escape(text)])


func add_pet(text: String) -> void:
	var name := str(Brain.pack.get("name", "Pati"))
	_log.append_text("[color=#f4a259][b]%s:[/b][/color] %s\n" % [_escape(name), _escape(text)])


## Pati'nin kendi (sabit) iletileri: İngilizcede çevrilir. Model cevapları add_pet ile, çevrilmeden.
func add_system(text: String) -> void:
	_log.append_text("[color=#a0a0b0][i]%s[/i][/color]\n" % _escape(Lang.t(text)))


func _submit() -> void:
	var text := _input.text.strip_edges()
	if text.is_empty() or Brain.busy:
		return
	_input.clear()
	if _viewing != -1:   # eski bir sohbete bakıyordu: en son sohbete dön
		_refresh_list()
		_show_session(_sessions.size() - 1)
	add_user(text)
	Brain.ask(text)


func _set_busy(value: bool) -> void:
	_send.disabled = value
	_send.text = "…" if value else "Gönder"


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")

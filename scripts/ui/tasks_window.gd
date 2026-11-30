class_name TasksWindow
extends Window
## Tekrar eden görevler (rutinler) penceresi: listele, ekle, düzenle, aç/kapat, sil, hemen çalıştır.
## Görevler sohbetten de kurulabilir: "her gün 9'da maillerimi kontrol et".

signal run_now(task: Dictionary)

var _list: ItemList
var _enabled: CheckBox
var _action: OptionButton
var _text: LineEdit
var _text_label: Label
var _to: LineEdit
var _to_row: Control
var _kind: OptionButton
var _time: LineEdit
var _time_row: Control
var _day_boxes: Array[CheckBox] = []
var _days_row: Control
var _every: SpinBox
var _every_row: Control
var _status: Label
var _editing := -1         # düzenlenen görevin id'si (-1 = yeni)


func _init() -> void:
	title = "Pati görevleri"
	size = Vector2i(720, 440)
	min_size = Vector2i(560, 360)
	transient = true
	always_on_top = true
	visible = false
	wrap_controls = true
	close_requested.connect(hide)

	var root := UIHelpers.make_root(self)
	root.add_child(UIHelpers.note("Tekrar eden işler: hatırlatmalar, e-posta kontrolü, e-posta taslağı, yapay zekâya soru. Sohbetten de kurabilirsin: \"her gün 9'da maillerimi kontrol et\", \"hafta içi 15:00'te su içmeyi hatırlat\"."))
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i: int) -> void: _load_task(Brain.tasks.items[i]))
	left.add_child(_list)
	var new_btn := Button.new()
	new_btn.text = "+ Yeni görev"
	new_btn.pressed.connect(_new_task)
	left.add_child(new_btn)
	split.add_child(left)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enabled = CheckBox.new()
	_enabled.text = "Açık"
	_enabled.button_pressed = true
	form.add_child(_enabled)
	_action = UIHelpers.option(TaskScheduler.ACTIONS.map(func(a: String) -> String: return TaskScheduler.ACTION_NAMES[a]))
	_action.item_selected.connect(func(_i: int) -> void: _update_rows())
	UIHelpers.row(form, "Ne yapsın", _action, 110)
	_text = LineEdit.new()
	var text_row := UIHelpers.row(form, "Hatırlatılacak", _text, 110)
	_text_label = text_row.get_child(0) as Label
	_to = LineEdit.new()
	_to.placeholder_text = "alici@ornek.com"
	_to_row = UIHelpers.row(form, "Kime", _to, 110)
	_kind = UIHelpers.option(TaskScheduler.KINDS.map(func(k: String) -> String: return TaskScheduler.KIND_NAMES[k]))
	_kind.item_selected.connect(func(_i: int) -> void: _update_rows())
	UIHelpers.row(form, "Ne zaman", _kind, 110)
	_time = LineEdit.new()
	_time.placeholder_text = "09:00"
	_time_row = UIHelpers.row(form, "Saat", _time, 110)
	var days := HBoxContainer.new()
	for d in [1, 2, 3, 4, 5, 6, 0]:
		var cb := CheckBox.new()
		cb.text = TaskScheduler.DAY_SHORT[d]
		cb.set_meta("day", d)
		_day_boxes.append(cb)
		days.add_child(cb)
	_days_row = UIHelpers.row(form, "Günler", days, 110)
	_every = SpinBox.new()
	_every.min_value = TaskScheduler.MIN_INTERVAL
	_every.max_value = 24 * 60
	_every.step = 5
	_every.suffix = Lang.t("dk")
	_every_row = UIHelpers.row(form, "Her", _every, 110)

	var buttons := HBoxContainer.new()
	var save_btn := Button.new()
	save_btn.text = "Kaydet"
	save_btn.pressed.connect(_save)
	buttons.add_child(save_btn)
	var run_btn := Button.new()
	run_btn.text = "Şimdi çalıştır"
	run_btn.pressed.connect(func() -> void:
		var t := Brain.tasks.find(_editing)
		if not t.is_empty():
			run_now.emit(t))
	buttons.add_child(run_btn)
	var del_btn := Button.new()
	del_btn.text = "Sil"
	del_btn.pressed.connect(_delete)
	buttons.add_child(del_btn)
	form.add_child(buttons)
	_status = UIHelpers.note("")
	form.add_child(_status)
	split.add_child(form)


func open() -> void:
	_refresh()
	if Brain.tasks.items.is_empty():
		_new_task()
	else:
		_list.select(0)
		_load_task(Brain.tasks.items[0])
	popup_centered()


func _refresh() -> void:
	_list.clear()
	for t in Brain.tasks.items:
		var label := TaskScheduler.describe(t)
		if not bool(t.get("enabled", true)):
			label = Lang.t("(kapalı) %s") % label
		_list.add_item(label)
		_list.set_item_tooltip(_list.item_count - 1, Lang.t("Sonraki: %s") % Reminders.format_local(int(t.next_run)) if int(t.next_run) > 0 else "")


func _new_task() -> void:
	_editing = -1
	_list.deselect_all()
	_enabled.button_pressed = true
	_action.selected = 0
	_text.text = ""
	_to.text = ""
	_kind.selected = 0
	_time.text = "09:00"
	_every.value = 60
	for cb in _day_boxes:
		cb.button_pressed = false
	_status.text = ""
	_update_rows()
	_text.grab_focus()


func _load_task(t: Dictionary) -> void:
	_editing = int(t.id)
	var p: Dictionary = t.get("params", {})
	var s: Dictionary = t.get("schedule", {})
	_enabled.button_pressed = bool(t.get("enabled", true))
	_action.selected = maxi(0, TaskScheduler.ACTIONS.find(str(t.action)))
	_text.text = str(p.get("message", p.get("prompt", p.get("city", ""))))
	_to.text = str(p.get("to", ""))
	_kind.selected = maxi(0, TaskScheduler.KINDS.find(str(s.get("kind", "daily"))))
	_time.text = str(s.get("time", "09:00"))
	_every.value = int(s.get("every_minutes", 60))
	var days: Array = s.get("days", [])
	for cb in _day_boxes:
		var d: int = cb.get_meta("day")
		cb.button_pressed = d in days or float(d) in days
	_status.text = Lang.t("Sonraki çalışma: %s") % Reminders.format_local(int(t.next_run)) if int(t.next_run) > 0 else ""
	_update_rows()


func _update_rows() -> void:
	var action: String = TaskScheduler.ACTIONS[_action.selected]
	var kind: String = TaskScheduler.KINDS[_kind.selected]
	_text_label.text = {"remind": "Hatırlatılacak", "check_email": "Not (isteğe bağlı)",
		"draft_email": "Ne yazılsın", "ask": "Soru", "weather": "Şehir (isteğe bağlı)", "calendar": "Not (isteğe bağlı)"}.get(action, "Metin")
	_text.placeholder_text = {"remind": "Su iç", "check_email": "", "draft_email": "Haftalık rapor maili",
		"ask": "Bana günün sözünü söyle", "weather": "İstanbul", "calendar": ""}.get(action, "")
	_to_row.visible = action == "draft_email"
	_time_row.visible = kind != "interval"
	_days_row.visible = kind == "weekly"
	_every_row.visible = kind == "interval"


func _save() -> void:
	var action: String = TaskScheduler.ACTIONS[_action.selected]
	var kind: String = TaskScheduler.KINDS[_kind.selected]
	var schedule := {"kind": kind}
	if kind == "interval":
		schedule.every_minutes = int(_every.value)
	else:
		var hm := TaskScheduler.parse_time(_time.text)
		if hm.x < 0:
			_status.text = "Saati SS:DD biçiminde yaz (ör. 09:00)."
			return
		schedule.time = "%02d:%02d" % [hm.x, hm.y]
	if kind == "weekly":
		var days: Array[int] = []
		for cb in _day_boxes:
			if cb.button_pressed:
				days.append(int(cb.get_meta("day")))
		days.sort()
		schedule.days = days
	var params := {}
	match action:
		"remind":
			params.message = _text.text.strip_edges()
		"draft_email":
			params.to = _to.text.strip_edges()
			params.prompt = _text.text.strip_edges()
		"ask":
			params.prompt = _text.text.strip_edges()
		"weather":
			params.city = _text.text.strip_edges()
	if _editing == -1:
		var res := Brain.tasks.add(action, params, schedule)
		if not res.ok:
			_status.text = str(res.error)
			return
		_editing = int(res.task.id)
	else:
		Brain.tasks.update(_editing, {"action": action, "params": params, "schedule": schedule,
			"enabled": _enabled.button_pressed})
	var t := Brain.tasks.find(_editing)
	if not _enabled.button_pressed and bool(t.get("enabled", true)):
		Brain.tasks.update(_editing, {"enabled": false})
	_refresh()
	for i in Brain.tasks.items.size():
		if int(Brain.tasks.items[i].id) == _editing:
			_list.select(i)
	_status.text = Lang.t("Kaydedildi. Sonraki çalışma: %s") % Reminders.format_local(int(Brain.tasks.find(_editing).next_run))


func _delete() -> void:
	if _editing == -1:
		return
	Brain.tasks.remove(_editing)
	_refresh()
	_new_task()
	_status.text = "Görev silindi."

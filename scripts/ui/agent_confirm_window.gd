class_name AgentConfirmWindow
extends Window
## Ajan bilgisayarda bir şeyi değiştirmeden önce (dosya taşıma, notun üzerine yazma) izin ister.
## "İzin ver"e basılmazsa hiçbir şey yapılmaz; pencere kapatılırsa da cevap "hayır" sayılır.

signal answered(ok: bool)

var _question: Label
var _details: RichTextLabel
var _yes: Button
var _done := true


func _init() -> void:
	title = "Kuki izin istiyor"
	size = Vector2i(500, 360)
	min_size = Vector2i(380, 220)
	always_on_top = true     # (üstte duran pencere "transient" olamaz)
	visible = false
	wrap_controls = false    # açıkken sarmalayan etiket pencereyi ekran boyunca uzatıyordu
	unresizable = false
	close_requested.connect(_answer.bind(false))

	var root := UIHelpers.make_root(self)
	_question = Label.new()
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question.custom_minimum_size = Vector2(440, 0)
	root.add_child(_question)
	_details = RichTextLabel.new()
	_details.fit_content = false
	_details.scroll_active = true
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.custom_minimum_size = Vector2(0, 120)
	root.add_child(_details)
	root.add_child(UIHelpers.note("Bir şeyi yanlış anladıysa \"Vazgeç\" de; hiçbir şey değişmez."))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	var no := Button.new()
	no.text = "Vazgeç"
	no.pressed.connect(_answer.bind(false))
	buttons.add_child(no)
	_yes = Button.new()
	_yes.text = "İzin ver"
	_yes.pressed.connect(_answer.bind(true))
	buttons.add_child(_yes)
	root.add_child(buttons)


func ask(question: String, details: PackedStringArray) -> void:
	_done = false
	_question.text = question
	_details.text = "\n".join(details)
	_details.visible = not details.is_empty()
	popup_centered(Vector2i(500, 300 if details.is_empty() else 380))
	_yes.grab_focus()


func _answer(ok: bool) -> void:
	if _done:
		hide()
		return
	_done = true
	hide()
	answered.emit(ok)

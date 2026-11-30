class_name FocusTimer
extends RefCounted
## Odak modu (Pomodoro): 25 dakika odaklan, 5 dakika mola; her 4 turda bir 15 dakikalık uzun mola.
## Süreler ayarlardan değiştirilebilir. Karakter odak sırasında gözlüğüyle sessizce bekler,
## araya girmez; mola gelince seni dinlenmeye çağırır.

signal phase_changed(phase: String, seconds: int)   # "focus" | "break" | "long_break" | "idle"
signal finished_focus(round: int)

var phase := "idle"
var remaining := 0.0
var round := 0                 # tamamlanan odak turu
var focus_minutes := 25
var break_minutes := 5
var long_break_minutes := 15
var rounds_before_long := 4


func is_active() -> bool:
	return phase != "idle"


func is_focusing() -> bool:
	return phase == "focus"


func start(minutes := -1) -> void:
	if minutes > 0:
		focus_minutes = minutes
	_enter("focus", focus_minutes * 60)


func stop() -> void:
	_enter("idle", 0)


## Moladan sonra yeni bir tura geçer (kullanıcı onaylayınca ya da kendiliğinden).
func next_round() -> void:
	_enter("focus", focus_minutes * 60)


func tick(delta: float) -> void:
	if phase == "idle":
		return
	remaining -= delta
	if remaining > 0.0:
		return
	match phase:
		"focus":
			round += 1
			finished_focus.emit(round)
			if round % rounds_before_long == 0:
				_enter("long_break", long_break_minutes * 60)
			else:
				_enter("break", break_minutes * 60)
		"break", "long_break":
			_enter("idle", 0)


## "24:59" biçiminde kalan süre.
func clock() -> String:
	var s := maxi(int(ceilf(remaining)), 0)
	return "%02d:%02d" % [s / 60, s % 60]


func _enter(p: String, seconds: int) -> void:
	phase = p
	remaining = float(seconds)
	phase_changed.emit(p, seconds)


## "25 dakika odaklanmam lazım", "pomodoro başlat", "ders çalışacağım" gibi istekler.
## Dönüş: başlatılacak dakika (0 = varsayılan), -1 = odak isteği değil, -2 = durdurma isteği.
static func parse_request(text: String) -> int:
	var t := text.replace("I", "ı").replace("İ", "i").to_lower()
	if RegEx.create_from_string("(odak|pomodoro|focus)\\S*\\s*(modunu\\s+)?(bitir|durdur|kapat|iptal|stop)").search(t):
		return -2
	if RegEx.create_from_string("(odaklan|pomodoro|odak modu|ders çalış|dikkatimi topla|focus mode|çalışmaya başla)").search(t) == null:
		return -1
	var m := RegEx.create_from_string("(\\d{1,3})\\s*(dakika|dk|min)").search(t)
	if m:
		return clampi(int(m.get_string(1)), 1, 180)
	m = RegEx.create_from_string("(\\d{1,2})\\s*saat").search(t)
	if m:
		return clampi(int(m.get_string(1)) * 60, 1, 180)
	return 0

class_name ActivityReactor
extends Node
## Ekranda olanlara küçük tepkiler: müzik açılınca dans eder, okurken gözlük takar, kod yazarken
## seni izler, video açılınca o da izler, uzaklaşınca uyuyakalır, dönünce sevinir, gece geç
## saatte esneyip uyumanı söyler.
##
## Sık konuşmaz: aynı türden cümle en fazla 10 dakikada bir, herhangi bir cümle en fazla 2 dakikada bir.
## Sohbet ederken, balon açıkken ya da karakter sürüklenirken araya girmez.

const LINES := {
	Activity.MUSIC: ["Bu şarkıya bayıldım!", "Müzik! Dans zamanı!", "Ritmi hissediyorum!", "Sesi biraz açar mısın?"],
	Activity.READING: ["Gözlüğümü taktım, birlikte okuyalım.", "Ne okuyoruz? Ben de bakayım.", "Çok bilgili görünüyorsun!"],
	Activity.CODING: ["Kod mu yazıyoruz? Gözlüğümü taktım.", "Hata çıkarsa ben buradayım!", "Bu kod çok havalı görünüyor."],
	Activity.VIDEO: ["Ne izliyoruz? Ben de izleyebilir miyim?", "Patlamış mısır olsa ne güzel olurdu."],
	"back": ["Hoş geldin! Seni özledim.", "Geri döndün! Uyuyakalmışım.", "Neredeydin? Seni bekliyordum!"],
	"late": ["Saat çok geç oldu... Biraz uyusan mı?", "Gözlerim kapanıyor, senin de uyuman lazım.", "Gece yarısını geçtik, yarın yorgun olacaksın."],
}
const LINE_GAP := 120.0          # herhangi iki cümle arası en az (saniye)
const SAME_LINE_GAP := 600.0     # aynı tür cümle arası en az

var pet: Node                    # Pet
var can_talk: Callable           # () -> bool: balon/sohbet boşta mı?
var paused: Callable             # () -> bool: odak modundaysa animasyon ve laf yok
var mirror: Callable             # (anim, saniye): arkadaş hayvan da eşlik etsin
var tracker := Activity.new()
var watcher := ActivityWatcher.new()

var _next_emote := 0.0
var _dance_turn := true
var _last_line := -INF
var _last_line_by := {}
var _late_said_day := -1
var _late_check := 0.0
var _battery_warned := 0         # 0 = uyarılmadı, 20 / 10 = o eşikte uyarıldı


func _ready() -> void:
	add_child(watcher)
	watcher.sampled.connect(_on_sample)


func set_enabled(on: bool) -> void:
	if on:
		watcher.start()
	else:
		watcher.stop()
		if tracker.current != Activity.NONE:
			tracker = Activity.new()
			Brain.activity_hint = ""


func current() -> String:
	return tracker.current


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _on_sample(sample: Dictionary) -> void:
	var battery := int(sample.get("battery", -1))
	if battery >= 0:
		_check_battery(battery, bool(sample.get("charging", true)))
	var before := tracker.current
	var changed := tracker.feed(sample)
	if changed.is_empty():
		return
	Brain.activity_hint = Activity.describe(changed)
	_react(changed, before)


func _react(now_doing: String, before: String) -> void:
	if pet == null:
		return
	if before == Activity.AWAY:
		# Uyuyakalmıştı: uyan, sevin, selam ver.
		pet.machine.change("idle")
		pet.emote("wave", 2.4)
		_say("back", true)
		_next_emote = _now() + 4.0
		if now_doing == Activity.NONE:
			return
	match now_doing:
		Activity.MUSIC:
			_say(Activity.MUSIC)
			_play("dance", 6.0)
			_dance_turn = false
		Activity.READING, Activity.CODING:
			_say(now_doing)
			_play("read", 30.0)
		Activity.VIDEO:
			_say(Activity.VIDEO)
			_play("look", 15.0)
		Activity.AWAY:
			if _idle_enough():
				pet.emote("sleepy", -1.0)     # sen dönene kadar uyur
				if mirror.is_valid():
					mirror.call("sleepy", -1.0)
		Activity.NONE:
			if pet.machine.current_name == "emote":
				pet.machine.change("idle")


## Dizüstünde pil azalınca uyarır (%20 ve %10), şarja takılınca teşekkür eder.
func _check_battery(level: int, charging: bool) -> void:
	if charging:
		if _battery_warned > 0:
			_battery_warned = 0
			pet.emote("happy", 2.0)
			pet.say(Lang.t("Teşekkürler, şarj oluyorum! Mmm, enerji!"), 4.0)
		return
	if level <= 10 and _battery_warned != 10:
		_battery_warned = 10
		pet.emote("sad", 4.0)
		pet.say(Lang.t("Pilimiz neredeyse bitti (%%%d)! Hemen şarja tak, yoksa uyuyakalacağız!") % level, 8.0)
	elif level <= 20 and _battery_warned == 0:
		_battery_warned = 20
		pet.emote("sleepy", 3.0)
		pet.say(Lang.t("Pilimiz azaldı (%%%d). Beni şarja takar mısın?") % level, 6.0)


func _process(delta: float) -> void:
	if pet == null or not watcher.is_running():
		return
	if paused.is_valid() and paused.call():
		return
	_late_check -= delta
	if _late_check <= 0.0:
		_late_check = 60.0
		_check_late_night()
	var doing := tracker.current
	if doing in [Activity.NONE, Activity.AWAY] or _now() < _next_emote:
		return
	if not _idle_enough():
		_next_emote = _now() + 3.0
		return
	match doing:
		Activity.MUSIC:
			# Dans ile ritme uyup sallanma arasında gidip gelir.
			if _dance_turn:
				_play("dance", 5.0)
			else:
				_play("listen", 10.0)
			_dance_turn = not _dance_turn
		Activity.READING, Activity.CODING:
			_play("read", 30.0)
		Activity.VIDEO:
			_play("look", 12.0)


func _play(anim: String, seconds: float) -> void:
	if not _idle_enough() and pet.machine.current_name != "emote":
		_next_emote = _now() + 3.0
		return
	pet.emote(anim, seconds)
	if mirror.is_valid():
		mirror.call(anim, seconds)
	_next_emote = _now() + seconds + randf_range(1.5, 5.0)


## Karakter boşta mı (yürümüyor, sürüklenmiyor, uyumuyor)?
func _idle_enough() -> bool:
	return pet.machine.current_name in ["idle", "sit"] and not pet.is_dragging()


func _say(kind: String, force := false) -> void:
	var t := _now()
	if not force and (t - _last_line < LINE_GAP or t - float(_last_line_by.get(kind, -INF)) < SAME_LINE_GAP):
		return
	if can_talk.is_valid() and not can_talk.call():
		return
	var options: Array = LINES.get(kind, [])
	if options.is_empty():
		return
	_last_line = t
	_last_line_by[kind] = t
	pet.say(Lang.t(str(options.pick_random())), 4.0)


## Gece 00:30 - 05:00 arası hâlâ bilgisayardaysan, gecede bir kez esneyip uyumanı söyler.
func _check_late_night() -> void:
	if tracker.current == Activity.AWAY:
		return
	var d := Time.get_datetime_dict_from_system()
	var minutes := int(d.hour) * 60 + int(d.minute)
	if minutes < 30 or minutes > 5 * 60 or int(d.day) == _late_said_day:
		return
	if not _idle_enough() or (can_talk.is_valid() and not can_talk.call()):
		return
	_late_said_day = int(d.day)
	pet.emote("sleepy", 3.0)
	_say("late", true)

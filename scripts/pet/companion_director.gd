class_name CompanionDirector
extends Node
## İki hayvan bir arada: ana karakter ile arkadaşı ara sıra birbirine yaklaşır, sohbet eder,
## birlikte dans eder ya da birbirini kovalar. Sohbet yapay zekâ gerektirmez (hazır diyaloglar).

const DIALOGS := [
	["Hey {b}, top oynayalım mı?", "Olur! Ama bu sefer ben kazanacağım!", "jump"],
	["{b}, bugün ne yaptın?", "Ekranda dolaştım, bir de seni izledim!", ""],
	["Sence bizi seviyor mu?", "Tabii ki! Bize hep tıklıyor.", "love"],
	["Acıktım...", "Ben de! Sence mama zamanı mı?", ""],
	["{b}, dans edelim mi?", "Hadi! Müzik olmasa da olur!", "dance"],
	["Psst, {b}... uyuyor musun?", "Hayır! ...belki biraz.", ""],
	["Bak, imleç geçti!", "Yakala onu!", "jump"],
	["{b}, en sevdiğin renk ne?", "Hmm... senin rengin!", "love"],
	["Bugün çok çalıştı, değil mi?", "Evet, ona bir mola lazım.", ""],
	["Bir fıkra biliyor musun?", "Biliyorum ama unuttum, hah!", "happy"],
]
const WAIT_MIN := 35.0
const WAIT_MAX := 80.0

var main_pet: Pet
var friend: Pet
var can_talk: Callable           # () -> bool
var _timer := 20.0
var _busy := false


func _process(delta: float) -> void:
	if main_pet == null or friend == null or not is_instance_valid(friend) or _busy:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(WAIT_MIN, WAIT_MAX)
	if not _both_free():
		return
	var gap := absf(friend.position.x - main_pet.position.x)
	var near := main_pet.size().x * 1.6
	if gap > near * 2.5:
		# Uzaktaysa arkadaşı yanına gelir.
		var side := -1.0 if friend.position.x < main_pet.position.x else 1.0
		friend.machine.change("walk", {"target_x": main_pet.position.x + side * near})
		_timer = 6.0
		return
	_dialog()


func _both_free() -> bool:
	for p: Pet in [main_pet, friend]:
		if p.sleeping or p.is_dragging() or not p.machine.current_name in ["idle", "sit"]:
			return false
	return can_talk.is_valid() and can_talk.call()


## İkisi birbirine döner, biri söyler, öteki cevap verir; bazen birlikte bir hareket yaparlar.
func _dialog() -> void:
	_busy = true
	var d: Array = DIALOGS.pick_random()
	var first := main_pet if randf() < 0.5 else friend
	var second := friend if first == main_pet else main_pet
	first.face(second.position.x - first.position.x)
	second.face(first.position.x - second.position.x)
	var b_name := str(second.pack.get("name", ""))
	first.say(Lang.t(str(d[0])).replace("{b}", b_name), 3.2)
	first.emote("talk", 2.0)
	await get_tree().create_timer(2.8).timeout
	if not is_instance_valid(friend) or not is_instance_valid(main_pet):
		_busy = false
		return
	second.say(Lang.t(str(d[1])).replace("{b}", str(first.pack.get("name", ""))), 3.2)
	second.emote("talk", 2.0)
	var together := str(d[2])
	if not together.is_empty():
		await get_tree().create_timer(2.2).timeout
		if is_instance_valid(friend) and is_instance_valid(main_pet):
			for p: Pet in [main_pet, friend]:
				if not p.is_dragging() and not p.sleeping:
					p.emote(together, 2.5)
	_busy = false


## Arkadaş da ana karakterin etkinliğine eşlik eder (müzikte dans, uzaklaşınca uyku).
func mirror(anim: String, seconds: float) -> void:
	if friend and is_instance_valid(friend) and not friend.is_dragging() and friend.machine.current_name in ["idle", "sit", "emote"]:
		friend.emote(anim, seconds)

class_name PetProgress
extends RefCounted
## Seviye, deneyim puanı (XP) ve başarımlar. save.json içinde "progress" olarak saklanır.
## Sevmek, beslemek, sohbet etmek, top getirmek, odaklanmak... hepsi XP kazandırır.
## Seviye atladıkça gardıroptaki yeni aksesuarların kilidi açılır.

signal leveled_up(level: int, unlocked: Array)
signal achievement_unlocked(id: String, title: String)

## Olay başına XP
const XP := {"petted": 2, "rubbed": 1, "fed": 3, "chat": 4, "fetched": 5, "focus_done": 15,
	"task_done": 3, "daily": 10, "played": 2}
## Olay → sayaç adı
const COUNTERS := {"petted": "pets", "rubbed": "pets", "fed": "feeds", "chat": "chats", "fetched": "fetches",
	"focus_done": "focus", "task_done": "tasks", "daily": "days", "played": "plays"}
## Seviye n için gereken toplam XP (n = indeks + 1); sonrası her seviye +800
const LEVELS := [0, 50, 150, 300, 500, 800, 1200, 1700, 2300, 3000]
## Aksesuar → açıldığı seviye
const ACCESSORY_LEVELS := {"noel": 1, "fiyonk": 1, "cicek": 2, "bere": 3, "parti": 4, "tac": 5}
const ACCESSORY_NAMES := {"noel": "Noel kıyafeti", "fiyonk": "Fiyonk", "cicek": "Çiçek", "bere": "Bere", "parti": "Parti şapkası", "tac": "Taç"}

## Başarımlar: [kimlik, başlık, açıklama, sayaç, eşik]
const ACHIEVEMENTS := [
	["ilk_sohbet", "İlk sohbet", "İlk kez konuştunuz.", "chats", 1],
	["geveze", "Lafı bol", "50 kez sohbet ettiniz.", "chats", 50],
	["sevgi", "Sevgi dolu", "10 kez sevdin.", "pets", 10],
	["kucak", "Kucak dolusu", "100 kez sevdin.", "pets", 100],
	["ilk_top", "İlk top", "İlk kez topu getirdi.", "fetches", 1],
	["top_ustasi", "Top ustası", "25 kez top getirdi.", "fetches", 25],
	["tok", "Karnım tok", "10 kez besledin.", "feeds", 10],
	["ilk_odak", "Odaklan!", "İlk odak oturumunu bitirdin.", "focus", 1],
	["odak_ustasi", "Odak ustası", "10 odak oturumu bitirdin.", "focus", 10],
	["duzenli", "Düzenli", "5 görev zamanında yapıldı.", "tasks", 5],
	["hafta", "Bir haftalık dost", "7 farklı gün birlikteydiniz.", "days", 7],
	["can_dostu", "Can dostu", "30 farklı gün birlikteydiniz.", "days", 30],
	["seviye5", "Taç giyme töreni", "5. seviyeye ulaştın.", "level", 5],
]

var xp := 0
var counters := {}
var unlocked := {}           # başarım kimliği → açıldığı zaman (unix)
var last_day := ""           # "2026-11-30": günlük ziyaret sayımı için


static func level_for(total_xp: int) -> int:
	var lvl := 1
	for i in LEVELS.size():
		if total_xp >= int(LEVELS[i]):
			lvl = i + 1
	var extra := total_xp - int(LEVELS[LEVELS.size() - 1])
	if extra >= 800:
		lvl += extra / 800
	return lvl


static func xp_for(level: int) -> int:
	if level <= LEVELS.size():
		return int(LEVELS[level - 1])
	return int(LEVELS[LEVELS.size() - 1]) + (level - LEVELS.size()) * 800


func level() -> int:
	return level_for(xp)


## Bu seviyedeki ilerleme 0..1
func level_progress() -> float:
	var lvl := level()
	var a := xp_for(lvl)
	var b := xp_for(lvl + 1)
	return clampf(float(xp - a) / float(maxi(b - a, 1)), 0.0, 1.0)


func count(name: String) -> int:
	return int(counters.get(name, 0))


func is_unlocked(accessory: String) -> bool:
	return level() >= int(ACCESSORY_LEVELS.get(accessory, 99))


## Bir olayı kaydeder: sayaç artar, XP eklenir; seviye/başarım değiştiyse sinyal yayılır.
func record(event: String) -> void:
	var counter: String = COUNTERS.get(event, "")
	if not counter.is_empty():
		counters[counter] = count(counter) + 1
	var before := level()
	xp += int(XP.get(event, 0))
	var after := level()
	if after > before:
		var items: Array = []
		for a: String in ACCESSORY_LEVELS:
			var at := int(ACCESSORY_LEVELS[a])
			if at > before and at <= after:
				items.append(a)
		leveled_up.emit(after, items)
	_check_achievements()


## Günde bir kez çağrılır (açılışta ve gün değişince): kaç farklı gün birlikte olduğunuzu sayar.
func visit(today: String) -> void:
	if today == last_day:
		return
	last_day = today
	record("daily")


func _check_achievements() -> void:
	for a: Array in ACHIEVEMENTS:
		var id := str(a[0])
		if unlocked.has(id):
			continue
		var value := level() if str(a[3]) == "level" else count(str(a[3]))
		if value >= int(a[4]):
			unlocked[id] = int(Time.get_unix_time_from_system())
			achievement_unlocked.emit(id, str(a[1]))


func to_dict() -> Dictionary:
	return {"xp": xp, "counters": counters, "unlocked": unlocked, "last_day": last_day}


static func from_dict(d: Dictionary) -> PetProgress:
	var p := PetProgress.new()
	p.xp = int(d.get("xp", 0))
	p.counters = d.get("counters", {}) if typeof(d.get("counters")) == TYPE_DICTIONARY else {}
	p.unlocked = d.get("unlocked", {}) if typeof(d.get("unlocked")) == TYPE_DICTIONARY else {}
	p.last_day = str(d.get("last_day", ""))
	return p

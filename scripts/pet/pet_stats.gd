class_name PetStats
extends RefCounted
## Açlık, enerji ve mutluluk değerleri. Arayüzden bağımsız saf mantık, testi kolay.
##   hunger    0 = tok        100 = çok aç
##   energy    0 = bitkin     100 = dinç
##   happiness 0 = mutsuz     100 = çok mutlu

# Saatlik değişim hızları
const HUNGER_PER_HOUR := 18.0
const ENERGY_DRAIN_PER_HOUR := 14.0
const ENERGY_SLEEP_GAIN_PER_HOUR := 60.0
const HAPPINESS_DRAIN_PER_HOUR := 8.0
const HUNGRY_EXTRA_SADNESS_PER_HOUR := 10.0
## Uygulama kapalıyken en fazla bu kadar süre hesaba katılır (12 saat).
const MAX_OFFLINE_SECONDS := 12.0 * 3600.0

var hunger := 20.0
var energy := 90.0
var happiness := 70.0


func tick(seconds: float, sleeping := false) -> void:
	var hours := seconds / 3600.0
	hunger += HUNGER_PER_HOUR * hours * (0.5 if sleeping else 1.0)
	if sleeping:
		energy += ENERGY_SLEEP_GAIN_PER_HOUR * hours
	else:
		energy -= ENERGY_DRAIN_PER_HOUR * hours
		happiness -= HAPPINESS_DRAIN_PER_HOUR * hours
	if hunger > 70.0:
		happiness -= HUNGRY_EXTRA_SADNESS_PER_HOUR * hours
	_clamp()


## Uygulama kapalıyken Pati "uyuyordu" sayılır.
func apply_offline(seconds: float) -> void:
	tick(minf(seconds, MAX_OFFLINE_SECONDS), true)


func feed() -> void:
	hunger -= 35.0
	happiness += 5.0
	_clamp()


func pet() -> void:
	happiness += 10.0
	_clamp()


func play() -> void:
	happiness += 15.0
	energy -= 8.0
	hunger += 4.0
	_clamp()


func change_happiness(amount: float) -> void:
	happiness += amount
	_clamp()


## Ruh hâli: en acil ihtiyaç kazanır.
func mood() -> String:
	if hunger >= 75.0:
		return "hungry"
	if energy <= 20.0:
		return "sleepy"
	if happiness <= 25.0:
		return "sad"
	if happiness >= 75.0:
		return "happy"
	return "content"


func mood_tr() -> String:
	return {
		"hungry": "aç",
		"sleepy": "uykulu",
		"sad": "üzgün",
		"happy": "mutlu",
		"content": "keyfi yerinde",
	}[mood()]


func to_dict() -> Dictionary:
	return {"hunger": hunger, "energy": energy, "happiness": happiness}


static func from_dict(d: Dictionary) -> PetStats:
	var s := PetStats.new()
	s.hunger = float(d.get("hunger", s.hunger))
	s.energy = float(d.get("energy", s.energy))
	s.happiness = float(d.get("happiness", s.happiness))
	s._clamp()
	return s


func _clamp() -> void:
	hunger = clampf(hunger, 0.0, 100.0)
	energy = clampf(energy, 0.0, 100.0)
	happiness = clampf(happiness, 0.0, 100.0)

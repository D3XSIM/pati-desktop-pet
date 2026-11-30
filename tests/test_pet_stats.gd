extends TestCase


func test_values_stay_in_range() -> void:
	var s := PetStats.new()
	for i in 20:
		s.feed()
	assert_almost(s.hunger, 0.0)
	for i in 20:
		s.play()
	assert_almost(s.happiness, 100.0)
	assert_almost(s.energy, 0.0)


func test_tick_awake_makes_hungry_and_tired() -> void:
	var s := PetStats.new()
	var h := s.hunger
	var e := s.energy
	s.tick(3600.0)
	assert_almost(s.hunger, h + PetStats.HUNGER_PER_HOUR)
	assert_almost(s.energy, e - PetStats.ENERGY_DRAIN_PER_HOUR)


func test_sleep_restores_energy() -> void:
	var s := PetStats.new()
	s.energy = 10.0
	s.tick(1800.0, true)
	assert_true(s.energy > 10.0)


func test_offline_time_is_capped() -> void:
	var a := PetStats.new()
	var b := PetStats.new()
	a.apply_offline(12 * 3600.0)
	b.apply_offline(1000 * 3600.0)
	assert_almost(a.hunger, b.hunger, 0.001, "12 saatten uzun süre fark etmemeli")


func test_mood_priority() -> void:
	var s := PetStats.new()
	s.hunger = 90.0
	s.energy = 5.0
	s.happiness = 5.0
	assert_eq(s.mood(), "hungry", "açlık en önemlisi")
	s.hunger = 0.0
	assert_eq(s.mood(), "sleepy")
	s.energy = 80.0
	assert_eq(s.mood(), "sad")
	s.happiness = 90.0
	assert_eq(s.mood(), "happy")
	s.happiness = 50.0
	assert_eq(s.mood(), "content")


func test_dict_roundtrip() -> void:
	var s := PetStats.new()
	s.hunger = 12.5
	s.energy = 33.0
	s.happiness = 77.0
	var t := PetStats.from_dict(s.to_dict())
	assert_almost(t.hunger, 12.5)
	assert_almost(t.energy, 33.0)
	assert_almost(t.happiness, 77.0)


func test_from_bad_dict_is_clamped() -> void:
	var s := PetStats.from_dict({"hunger": 500, "energy": -3})
	assert_almost(s.hunger, 100.0)
	assert_almost(s.energy, 0.0)

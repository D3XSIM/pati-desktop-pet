extends TestCase
## Odak modu (Pomodoro).


func test_cycle() -> void:
	var f := FocusTimer.new()
	f.break_minutes = 5
	f.rounds_before_long = 2
	var phases: Array[String] = []
	f.phase_changed.connect(func(p: String, _s: int) -> void: phases.append(p))
	f.start(25)
	assert_true(f.is_focusing())
	assert_eq(f.clock(), "25:00")
	f.tick(25 * 60 - 1)
	assert_eq(f.clock(), "00:01")
	f.tick(2)
	assert_eq(f.phase, "break")
	assert_eq(f.round, 1)
	f.tick(5 * 60 + 1)
	assert_eq(f.phase, "idle", "mola bitince durur")
	f.next_round()
	f.tick(25 * 60 + 1)
	assert_eq(f.phase, "long_break", "2. turdan sonra uzun mola")
	assert_eq(phases, ["focus", "break", "idle", "focus", "long_break"] as Array[String])


func test_parse_request() -> void:
	assert_eq(FocusTimer.parse_request("25 dakika odaklanmam lazım"), 25)
	assert_eq(FocusTimer.parse_request("Pomodoro başlat"), 0)
	assert_eq(FocusTimer.parse_request("1 saat ders çalışacağım"), 60)
	assert_eq(FocusTimer.parse_request("Odak modunu bitir"), -2)
	assert_eq(FocusTimer.parse_request("Merhaba Kuki"), -1)
	assert_eq(FocusTimer.parse_request("Bugün çok yorgunum"), -1)

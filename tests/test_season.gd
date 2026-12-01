extends TestCase
## Kar ve yılbaşı: takvim kuralları, kar taneleri ve havai fişek.


func _d(month: int, day: int, hour := 12, minute := 0, second := 0) -> Dictionary:
	return {"year": 2026, "month": month, "day": day, "hour": hour, "minute": minute, "second": second}


func test_winter_and_snow_setting() -> void:
	assert_true(Season.is_winter(_d(12, 1)))
	assert_true(Season.is_winter(_d(1, 15)))
	assert_false(Season.is_winter(_d(1, 16)))
	assert_false(Season.is_winter(_d(11, 30)))
	assert_true(Season.snow_on("auto", _d(12, 20)))
	assert_false(Season.snow_on("auto", _d(7, 1)))
	assert_true(Season.snow_on("on", _d(7, 1)), "elle açılınca yazın da yağar")
	assert_false(Season.snow_on("off", _d(12, 20)))


func test_countdown_and_new_year() -> void:
	assert_eq(Season.countdown(_d(12, 31, 23, 59, 50)), 10)
	assert_eq(Season.countdown(_d(12, 31, 23, 59, 59)), 1)
	assert_eq(Season.countdown(_d(12, 31, 23, 59, 49)), -1, "10 saniyeden önce saymaz")
	assert_eq(Season.countdown(_d(12, 31, 23, 58, 55)), -1)
	assert_eq(Season.countdown(_d(12, 30, 23, 59, 55)), -1)
	assert_true(Season.is_new_year_day(_d(1, 1, 0, 0, 0)))
	assert_false(Season.is_new_year_day(_d(1, 2)))
	assert_true(Season.is_new_years_eve(_d(12, 31)))


func test_clock_override() -> void:
	assert_true(Season.set_clock("2026-12-31T23:59:55"))
	var d := Season.now()
	assert_eq([int(d.month), int(d.day), int(d.hour), int(d.minute)], [12, 31, 23, 59])
	assert_true(Season.countdown(d) in [6, 5, 4, 3], str(d))
	assert_false(Season.set_clock("yarın"), "geçersiz saat")
	Season.clock_offset = 0


func test_snow_layer() -> void:
	var s := SnowLayer.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	s.start(Rect2(0, 0, 1000, 600), 2)
	var rects := s.rects()
	assert_eq(rects.size(), SnowLayer.COUNT_PER_1000PX, "1000 piksel genişlikte tane sayısı")
	for r in rects:
		assert_true(r.size.x <= 6.0 and r.size.x >= 2.0, "taneler küçük: %s" % r)
		assert_true(Rect2(-20, -20, 1040, 640).encloses(r), str(r))   # kenardaki tane biraz taşabilir
	s._process(30.0)   # uzun süre geçse de taneler alanın içinde kalır (alta düşen üste döner)
	for r in s.rects():
		assert_true(r.position.y <= 600.0, str(r))
	s.stop()
	assert_false(s.is_snowing())
	assert_true(s.rects().is_empty())
	s.queue_free()


func test_fireworks_layer() -> void:
	var f := FireworksLayer.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(f)
	assert_false(f.is_active())
	f.celebrate(Rect2(100, 0, 600, 400), 1.0, 2)
	assert_true(f.is_active())
	for i in 40:
		f._process(0.05)
	assert_false(f._bursts.is_empty() and f._rockets.is_empty() and f._time_left > 0.0)
	var max_rects := 0
	for i in 80:
		f._process(0.05)
		max_rects = maxi(max_rects, f.rects().size())
	assert_true(max_rects >= 1, "patlama bölgeye eklenir")
	assert_true(max_rects <= 12, "her patlama tek dikdörtgen (%d)" % max_rects)
	for i in 100:
		f._process(0.05)
	assert_false(f.is_active(), "süre bitince durur")
	assert_true(f.rects().is_empty())
	f.queue_free()

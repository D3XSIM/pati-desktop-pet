extends TestCase
## Günün özeti.


func test_summary_text() -> void:
	var d := DayLog.new(temp_path("daylog.json"))
	assert_eq(d.summary("2026-11-30"), "", "boş gün özetsiz")
	for i in 3:
		d.record("chat", "2026-11-30")
	d.record("fetched", "2026-11-30")
	d.record("focus_done", "2026-11-30")
	d.add_activity("coding", 7800.0, "2026-11-30")
	d.add_activity("music", 2400.0, "2026-11-30")
	d.add_activity("video", 120.0, "2026-11-30")
	d.add_activity("none", 9999.0, "2026-11-30")
	assert_eq(d.summary("2026-11-30"), "Bugün 3 kez sohbet ettik, 1 kez top getirdim ve 1 odak turu bitirdin. 2 saat 10 dakika kod yazdın ve 40 dakika müzik dinledin.")


func test_keeps_two_weeks_and_saves() -> void:
	var path := temp_path("daylog2.json")
	var d := DayLog.new(path)
	for i in 20:
		d.record("chat", "2026-11-%02d" % (i + 1))
	assert_eq(d.days.size(), DayLog.KEEP_DAYS)
	assert_false(d.days.has("2026-11-01"), "en eski günler silinir")
	d.mark_summarized("2026-11-20")
	var e := DayLog.new(path)
	e.load_file()
	assert_true(e.was_summarized("2026-11-20"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(DayLog.duration_text(3600.0), "1 saat")

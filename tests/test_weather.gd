extends TestCase
## Hava durumu (Open-Meteo). Gerçek internete çıkılmaz: servis sahte sunucudan taklit edilir.

const MOCK_ROOT := "http://127.0.0.1:8765"

const RAINY := {"ok": true, "now_temp": 12.4, "now_code": 61, "now_wind": 14.2, "today_max": 15.2, "today_min": 8.6,
	"today_code": 61, "rain_chance": 70, "tomorrow_max": 13.1, "tomorrow_min": 7.9, "tomorrow_code": 80}


func test_describe_code() -> void:
	assert_eq(Weather.describe_code(0), "açık")
	assert_eq(Weather.describe_code(2), "parçalı bulutlu")
	assert_eq(Weather.describe_code(45), "sisli")
	assert_eq(Weather.describe_code(53), "çiseleme")
	assert_eq(Weather.describe_code(61), "hafif yağmur")
	assert_eq(Weather.describe_code(63), "yağmurlu")
	assert_eq(Weather.describe_code(73), "kar")
	assert_eq(Weather.describe_code(81), "sağanak")
	assert_eq(Weather.describe_code(95), "gök gürültülü fırtına")
	assert_eq(Weather.describe_code(1234), "bilinmeyen hava durumu")


func test_summary_and_advice() -> void:
	assert_eq(Weather.summary("İstanbul", RAINY),
		"İstanbul: şu an 12°C, hafif yağmur. Bugün en yüksek 15°, en düşük 9°, yağmur ihtimali %70. "
		+ "Yarın en yüksek 13°, en düşük 8°, hafif sağanak. Şemsiyeni al!")
	var cold := {"now_temp": 1.6, "now_code": 71, "today_max": 3.0, "today_min": -4.4, "rain_chance": 20}
	var s := Weather.summary("Erzurum", cold)
	assert_eq(s, "Erzurum: şu an 2°C, hafif kar. Bugün en yüksek 3°, en düşük -4°, yağmur ihtimali %20. Sıkı giyin, hava çok soğuk!")
	var hot := {"now_temp": 27.0, "now_code": 0, "today_max": 34.4, "today_min": 22.0, "rain_chance": 0}
	assert_true(Weather.summary("Adana", hot).ends_with("Bol su iç, hava çok sıcak!"), Weather.summary("Adana", hot))
	assert_false("Şemsiye" in Weather.summary("Adana", hot))
	var unknown_rain := {"now_temp": 15.0, "now_code": 3, "today_max": 18.0, "today_min": 10.0, "rain_chance": -1}
	assert_eq(Weather.summary("", unknown_rain), "Şu an 15°C, kapalı. Bugün en yüksek 18°, en düşük 10°.")


func _server_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, MOCK_ROOT + "/v1/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		print("    (sahte sunucu kapalı, hava durumu HTTP testleri atlandı)")
		assert_true(true)
	return res.ok


func _with_mock(fn: Callable) -> void:
	var old_geo := Weather.GEOCODE_URL
	var old_fc := Weather.FORECAST_URL
	Weather.GEOCODE_URL = MOCK_ROOT + "/geo/v1/search"
	Weather.FORECAST_URL = MOCK_ROOT + "/meteo/v1/forecast"
	await fn.call()
	Weather.GEOCODE_URL = old_geo
	Weather.FORECAST_URL = old_fc


func test_weather_against_mock() -> void:
	if not await _server_up():
		return
	await _with_mock(func() -> void:
		var city: Dictionary = await Weather.search_city(Brain, "İstanbul")
		assert_true(city.ok, str(city))
		assert_eq(city.name, "İstanbul")
		assert_eq(city.country, "Türkiye")
		assert_almost(city.lat, 41.01384, 0.0001)
		assert_almost(city.lon, 28.94966, 0.0001)

		var f: Dictionary = await Weather.forecast(Brain, city.lat, city.lon)
		assert_true(f.ok, str(f))
		assert_almost(f.now_temp, 12.4)
		assert_eq(f.now_code, 61)
		assert_eq(f.rain_chance, 70)
		assert_almost(f.tomorrow_min, 7.9)
		assert_eq(f.tomorrow_code, 80)

		var w: Dictionary = await Weather.get_weather(Brain, "istanbul")
		assert_true(w.ok, str(w))
		assert_eq(w.city, "İstanbul")
		assert_true(str(w.summary).begins_with("İstanbul: şu an 12°C, hafif yağmur."), str(w.summary))
		assert_true(str(w.summary).ends_with("Şemsiyeni al!"), str(w.summary))

		var none: Dictionary = await Weather.get_weather(Brain, "Bilinmeyenyer")
		assert_false(none.ok)
		assert_true("bulamadım" in str(none.error), str(none))
		var empty: Dictionary = await Weather.search_city(Brain, "  ")
		assert_false(empty.ok))
	assert_eq(Weather.GEOCODE_URL, "https://geocoding-api.open-meteo.com/v1/search", "adres geri alınmalı")

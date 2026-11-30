class_name Weather
extends RefCounted
## Hava durumu (Open-Meteo; API anahtarı gerekmez, ücretsiz).
##
## Akış: şehir adı → koordinat (geocoding) → anlık durum + bugün/yarın tahmini.
## Gizlilik: servise yalnızca şehir adı ve koordinat gider.
## Testlerde adresler sahte sunucuya çevrilir (GEOCODE_URL / FORECAST_URL).

static var GEOCODE_URL := "https://geocoding-api.open-meteo.com/v1/search"
static var FORECAST_URL := "https://api.open-meteo.com/v1/forecast"

const USER_AGENT := "PatiDesktopPet (open-source desktop pet; Godot)"
const TIMEOUT := 12.0

## WMO hava kodları → Türkçe ad.
const CODE_NAMES := {
	0: "açık", 1: "çoğunlukla açık", 2: "parçalı bulutlu", 3: "kapalı",
	45: "sisli", 48: "kırağılı sis",
	51: "hafif çiseleme", 53: "çiseleme", 55: "yoğun çiseleme",
	56: "hafif dondurucu çiseleme", 57: "dondurucu çiseleme",
	61: "hafif yağmur", 63: "yağmurlu", 65: "şiddetli yağmur",
	66: "hafif dondurucu yağmur", 67: "dondurucu yağmur",
	71: "hafif kar", 73: "kar", 75: "yoğun kar", 77: "kar taneleri",
	80: "hafif sağanak", 81: "sağanak", 82: "şiddetli sağanak",
	85: "hafif kar sağanağı", 86: "yoğun kar sağanağı",
	95: "gök gürültülü fırtına", 96: "dolulu gök gürültülü fırtına", 99: "şiddetli dolulu gök gürültülü fırtına",
}


static func describe_code(code: int) -> String:
	return Lang.t(str(CODE_NAMES.get(code, "bilinmeyen hava durumu")))


## Şehir adından koordinat bulur. Dönüş: {ok, name, country, lat, lon} ya da {ok: false, error}
static func search_city(brain: Node, name: String) -> Dictionary:
	var q := name.strip_edges()
	if q.is_empty():
		return {"ok": false, "error": Lang.t("Hangi şehrin havasına bakayım?")}
	var url := "%s?name=%s&count=1&language=%s&format=json" % [GEOCODE_URL, q.uri_encode(), Lang.current()]
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, url, _headers(), null, TIMEOUT)
	if not res.ok:
		return _fail(Lang.t("Şehir araması"), res)
	var data: Variant = res.data
	var results: Array = []
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("results")) == TYPE_ARRAY:
		results = data.results
	if results.is_empty() or typeof(results[0]) != TYPE_DICTIONARY:
		return {"ok": false, "error": Lang.t("'%s' adında bir yer bulamadım.") % q}
	var r: Dictionary = results[0]
	return {"ok": true, "name": str(r.get("name", q)), "country": str(r.get("country", "")),
		"lat": float(r.get("latitude", 0.0)), "lon": float(r.get("longitude", 0.0))}


## Koordinat için anlık durum ve bugün/yarın tahmini.
## Dönüş: {ok, now_temp, now_code, now_wind, today_max, today_min, today_code, rain_chance,
##         tomorrow_max, tomorrow_min, tomorrow_code}   (rain_chance bilinmiyorsa -1)
static func forecast(brain: Node, lat: float, lon: float) -> Dictionary:
	var url := ("%s?latitude=%.4f&longitude=%.4f&current=temperature_2m,weather_code,wind_speed_10m"
		+ "&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code"
		+ "&timezone=auto&forecast_days=2") % [FORECAST_URL, lat, lon]
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, url, _headers(), null, TIMEOUT)
	if not res.ok:
		return _fail(Lang.t("Hava durumu"), res)
	var data: Variant = res.data
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("current")) != TYPE_DICTIONARY \
			or typeof(data.get("daily")) != TYPE_DICTIONARY:
		return {"ok": false, "error": Lang.t("Hava durumu servisi beklenmedik bir yanıt verdi.")}
	var cur: Dictionary = data.current
	var daily: Dictionary = data.daily
	return {
		"ok": true,
		"now_temp": _num(cur.get("temperature_2m"), 0.0),
		"now_code": int(_num(cur.get("weather_code"), -1.0)),
		"now_wind": _num(cur.get("wind_speed_10m"), 0.0),
		"today_max": _at(daily, "temperature_2m_max", 0, 0.0),
		"today_min": _at(daily, "temperature_2m_min", 0, 0.0),
		"today_code": int(_at(daily, "weather_code", 0, -1.0)),
		"rain_chance": int(_at(daily, "precipitation_probability_max", 0, -1.0)),
		"tomorrow_max": _at(daily, "temperature_2m_max", 1, 0.0),
		"tomorrow_min": _at(daily, "temperature_2m_min", 1, 0.0),
		"tomorrow_code": int(_at(daily, "weather_code", 1, -1.0)),
	}


## Kısa Türkçe özet + küçük tavsiyeler.
## "İstanbul: şu an 12°C, hafif yağmur. Bugün en yüksek 15°, en düşük 9°, yağmur ihtimali %70. ..."
static func summary(city: String, f: Dictionary) -> String:
	var now_temp := float(f.get("now_temp", 0.0))
	var today_max := float(f.get("today_max", 0.0))
	var parts: Array[String] = []
	var head := Lang.t("şu an %d°C, %s.") % [roundi(now_temp), describe_code(int(f.get("now_code", -1)))]
	parts.append(("%s: %s" % [city, head]) if not city.strip_edges().is_empty() else head.left(1).to_upper() + head.substr(1))
	var today := Lang.t("Bugün en yüksek %d°, en düşük %d°") % [roundi(today_max), roundi(float(f.get("today_min", 0.0)))]
	var rain := int(f.get("rain_chance", -1))
	if rain >= 0:
		today += Lang.t(", yağmur ihtimali %%%d") % rain
	parts.append(today + ".")
	if f.has("tomorrow_max"):
		var tomorrow := Lang.t("Yarın en yüksek %d°, en düşük %d°") % [roundi(float(f.tomorrow_max)), roundi(float(f.get("tomorrow_min", 0.0)))]
		var tcode := int(f.get("tomorrow_code", -1))
		if tcode >= 0:
			tomorrow += ", " + describe_code(tcode)
		parts.append(tomorrow + ".")
	# Tavsiyeler
	if rain >= 50:
		parts.append(Lang.t("Şemsiyeni al!"))
	if now_temp <= 3.0:
		parts.append(Lang.t("Sıkı giyin, hava çok soğuk!"))
	elif maxf(now_temp, today_max) >= 30.0:
		parts.append(Lang.t("Bol su iç, hava çok sıcak!"))
	return " ".join(parts)


## Şehir adından hava durumu. Dönüş: {ok, summary, city, country, lat, lon, ...forecast alanları}
static func get_weather(brain: Node, city: String) -> Dictionary:
	var place := await search_city(brain, city)
	if not place.ok:
		return place
	var f := await forecast(brain, float(place.lat), float(place.lon))
	if not f.ok:
		return f
	var out := f.duplicate()
	out.merge({"city": place.name, "country": place.country, "lat": place.lat, "lon": place.lon,
		"summary": summary(str(place.name), f)}, true)
	return out


static func _headers() -> PackedStringArray:
	return PackedStringArray(["Accept: application/json", "User-Agent: " + USER_AGENT])


static func _num(v: Variant, fallback: float) -> float:
	return float(v) if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT else fallback


static func _at(daily: Dictionary, key: String, i: int, fallback: float) -> float:
	var arr: Variant = daily.get(key)
	if typeof(arr) != TYPE_ARRAY or i >= (arr as Array).size():
		return fallback
	return _num((arr as Array)[i], fallback)


static func _fail(what: String, res: Dictionary) -> Dictionary:
	var code := int(res.get("code", 0))
	var why := str(res.get("error", ""))
	if code == 429:
		why = Lang.t("çok fazla istek, biraz sonra dene")
	elif code != 0:
		why = "HTTP %d" % code
	return {"ok": false, "error": Lang.t("%s başarısız (%s).") % [what, why]}

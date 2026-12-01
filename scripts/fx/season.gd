class_name Season
extends RefCounted
## Kış ve yılbaşı takvimi: kar ne zaman yağar, yılbaşı geri sayımı ne zaman başlar.
## Saat testlerde ve --clock ile kaydırılabilir (clock_offset, saniye).

static var clock_offset := 0

const COUNTDOWN_FROM := 10      # gece yarısından kaç saniye önce saymaya başlar


## Yerel saat ve tarih (Time.get_datetime_dict_from_system gibi; clock_offset uygulanmış).
static func now() -> Dictionary:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	var t := int(Time.get_unix_time_from_system()) + clock_offset + bias * 60
	return Time.get_datetime_dict_from_unix_time(t)


## "2026-12-31T23:59:52" gibi yerel bir an için clock_offset'i ayarlar (geliştirici: --clock=…).
static func set_clock(local_iso: String) -> bool:
	var target := Time.get_unix_time_from_datetime_string(local_iso.strip_edges().replace(" ", "T"))
	if target <= 0:
		return false
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	clock_offset = int(target - bias * 60 - Time.get_unix_time_from_system())
	return true


## Kış süsleri dönemi: 1 Aralık – 15 Ocak.
static func is_winter(d: Dictionary) -> bool:
	return int(d.month) == 12 or (int(d.month) == 1 and int(d.day) <= 15)


## Kar yağsın mı? Ayar: "auto" (kış döneminde) | "on" | "off"
static func snow_on(setting: String, d: Dictionary) -> bool:
	match setting:
		"on":
			return true
		"off":
			return false
	return is_winter(d)


## Yılbaşı gecesi son saniyeler: 10…1 ("-1" = geri sayım zamanı değil)
static func countdown(d: Dictionary) -> int:
	if int(d.month) == 12 and int(d.day) == 31 and int(d.hour) == 23 and int(d.minute) == 59:
		var left := 60 - int(d.second)
		return left if left <= COUNTDOWN_FROM else -1
	return -1


## 1 Ocak mı? (kutlama: gece yarısı, ya da o gün Pati ilk açıldığında)
static func is_new_year_day(d: Dictionary) -> bool:
	return int(d.month) == 1 and int(d.day) == 1


static func is_new_years_eve(d: Dictionary) -> bool:
	return int(d.month) == 12 and int(d.day) == 31

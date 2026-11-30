class_name TimeInfo
extends RefCounted
## Türkçe tarih/saat yazımı.

const DAYS := ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
const MONTHS := ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos",
	"Eylül", "Ekim", "Kasım", "Aralık"]


## Şu anki yerel tarih ve saat: {saat, tarih, gun, ozet}
static func now_local() -> Dictionary:
	var d := Time.get_datetime_dict_from_system()
	var saat := "%02d:%02d" % [d.hour, d.minute]
	var tarih := "%d %s %d" % [d.day, Lang.t(MONTHS[int(d.month) - 1]), d.year]
	var gun := Lang.t(DAYS[int(d.weekday)])
	return {"saat": saat, "tarih": tarih, "gun": gun, "ozet": Lang.t("Saat %s. Bugün %s, %s.") % [saat, tarih, gun]}

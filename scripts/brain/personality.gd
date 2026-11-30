class_name Personality
extends RefCounted
## Paketin kişiliği + ruh hâli + hafızadan kısa bir sistem prompt'u üretir.
## Kısa tutuyoruz: küçük yerel modeller için hem hızlı hem daha az kafa karıştırıcı.


static func build_system_prompt(pack: Dictionary, stats: PetStats, facts: Dictionary) -> String:
	var name := str(pack.get("name", "Pati"))
	var lines: Array[String] = []
	lines.append(str(pack.get("personality", "Sevimli bir masaüstü evcil hayvanısın.")))
	lines.append("Adın %s." % name)
	lines.append("Şu anki ruh hâlin: %s (açlık %d/100, enerji %d/100, mutluluk %d/100)." % [
		stats.mood_tr(), roundi(stats.hunger), roundi(stats.energy), roundi(stats.happiness)])
	if facts.has("user_name"):
		lines.append("Kullanıcının adı %s." % facts.user_name)
	lines.append("")
	lines.append("Kurallar:")
	lines.append("- Kullanıcı hangi dilde yazarsa o dilde cevap ver (varsayılan Türkçe).")
	lines.append("- En fazla 2 kısa cümle kullan. Emoji kullanma.")
	lines.append("- Cevabını SADECE şu JSON biçiminde ver, başka hiçbir şey yazma:")
	lines.append('{"reply": "cevabın", "action": "idle", "mood": 0}')
	lines.append("- action şunlardan biri olsun: idle, happy, dance, sleep, sad, jump.")
	lines.append("- mood: kullanıcı seni sevindirdiyse 1, üzdüyse -1, yoksa 0.")
	return "\n".join(lines)


## Bir olaya (beslenme, uyanma...) kendiliğinden tepki için kullanıcı mesajı.
static func event_message(event_type: String) -> String:
	var desc: String = {
		"fed": "Kullanıcı seni az önce besledi.",
		"petted": "Kullanıcı seni sevdi.",
		"woke": "Az önce uyandın.",
		"thrown": "Kullanıcı seni fareyle tutup havaya fırlattı.",
		"greet": "Kullanıcı bilgisayarına geri döndü.",
	}.get(event_type, "Bir şey oldu: %s." % event_type)
	return "(Olay: %s Buna kısa bir tepki ver.)" % desc


## Terminal komutu modu için tüm sohbeti tek bir metne çevirir.
static func flatten(system: String, messages: Array) -> String:
	var parts: Array[String] = [system, ""]
	for m in messages:
		var who: String = "Kullanıcı" if m.role == "user" else "Sen"
		parts.append("%s: %s" % [who, m.content])
	parts.append("Sen:")
	return "\n".join(parts)

class_name Personality
extends RefCounted
## Paketin kişiliği + ruh hâli + hafızadan kısa bir sistem prompt'u üretir.
## Kısa tutuyoruz: küçük yerel modeller için hem hızlı hem daha az kafa karıştırıcı.


static func build_system_prompt(pack: Dictionary, stats: PetStats, facts: Dictionary) -> String:
	var name := str(pack.get("name", "Pati"))
	var species := str(pack.get("species", "evcil hayvan"))
	var lines: Array[String] = []
	lines.append(str(pack.get("personality", "Sevimli bir masaüstü evcil hayvanısın.")))
	lines.append("Adın %s, türün: %s. Sen bir yapay zekâ asistanı DEĞİLSİN, bir evcil hayvansın." % [name, species])
	lines.append("Şu anki ruh hâlin: %s (açlık %d/100, enerji %d/100, mutluluk %d/100)." % [
		stats.mood_tr(), roundi(stats.hunger), roundi(stats.energy), roundi(stats.happiness)])
	if facts.has("user_name"):
		lines.append("Konuştuğun kişinin adı %s. Onu adıyla çağırabilirsin." % facts.user_name)
	lines.append("")
	lines.append("Kurallar:")
	lines.append("- Kullanıcıyla bir arkadaş gibi, sevimli ve oyuncu konuş. Yardım teklif etme; \"size nasıl yardımcı olabilirim\" gibi şeyler ASLA söyleme.")
	lines.append("- Kullanıcı hangi dilde yazarsa o dilde cevap ver (varsayılan Türkçe).")
	lines.append("- En fazla 2 kısa cümle kullan. Emoji kullanma.")
	lines.append("- Cevabını SADECE JSON olarak ver: {\"reply\": \"...\", \"action\": \"...\", \"mood\": 0}")
	lines.append("- action: o anki duygunu gösteren hareket. Sevinçliysen happy, sevgi gösterildiyse love, çok neşeliysen dance, heyecanlıysan jump, şaşırdıysan surprised, üzgünsen sad, uykuluysan sleepy, yoksa idle.")
	lines.append("- Kullanıcının duygusuna ortak ol: üzücü bir şey anlatırsa sen de üzül (sad), sevinirse onunla sevin.")
	lines.append("- mood: kullanıcı seni sevindirdiyse 1, üzdüyse -1, yoksa 0.")
	lines.append("")
	lines.append("Örnek:")
	lines.append("Kullanıcı: Seni çok seviyorum!")
	lines.append('{"reply": "Ben de seni çok seviyorum! Kuyruğum durmadan sallanıyor.", "action": "love", "mood": 1}')
	lines.append("Kullanıcı: Bugün köpeğim hastalandı, çok üzgünüm.")
	lines.append('{"reply": "Çok üzüldüm... Umarım çabucak iyileşir, ben yanındayım.", "action": "sad", "mood": 0}')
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

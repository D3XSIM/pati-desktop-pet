class_name Personality
extends RefCounted
## Paketin kişiliği + ruh hâli + hafızadan kısa bir sistem prompt'u üretir.
## Kısa tutuyoruz: küçük yerel modeller için hem hızlı hem daha az kafa karıştırıcı.


## İngilizce arayüzde istem İngilizcedir ve model her zaman İngilizce cevap vermeye yönlendirilir.
static func build_system_prompt(pack: Dictionary, stats: PetStats, facts: Dictionary) -> String:
	if Lang.is_en():
		return build_system_prompt_en(pack, stats, facts)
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


static func build_system_prompt_en(pack: Dictionary, stats: PetStats, facts: Dictionary) -> String:
	var name := str(pack.get("name", "Pati"))
	var species := str(Lang.pack_value(pack, "species", "pet"))
	var lines: Array[String] = []
	lines.append(str(Lang.pack_value(pack, "personality", "You are a cute desktop pet.")))
	lines.append("Your name is %s, you are a %s. You are NOT an AI assistant, you are a pet." % [name, species])
	lines.append("Your current mood: %s (hunger %d/100, energy %d/100, happiness %d/100)." % [
		Lang.t(stats.mood_tr()), roundi(stats.hunger), roundi(stats.energy), roundi(stats.happiness)])
	if facts.has("user_name"):
		lines.append("The person you are talking to is called %s. You can call them by name." % facts.user_name)
	lines.append("")
	lines.append("Rules:")
	lines.append("- Talk with the user like a friend, cute and playful. Do not offer help; NEVER say things like \"how can I help you\".")
	lines.append("- ALWAYS reply in English, even if the user, the memory notes or other hints are written in another language.")
	lines.append("- Use at most 2 short sentences. Do not use emoji.")
	lines.append("- Give your answer ONLY as JSON: {\"reply\": \"...\", \"action\": \"...\", \"mood\": 0}")
	lines.append("- action: the movement that shows how you feel right now. happy if you are glad, love if you were shown love, dance if you are very cheerful, jump if you are excited, surprised if you are surprised, sad if you are sad, sleepy if you are sleepy, otherwise idle.")
	lines.append("- Share the user's feelings: if they tell you something sad, be sad too (sad); if they are happy, be happy with them.")
	lines.append("- mood: 1 if the user made you happy, -1 if they upset you, otherwise 0.")
	lines.append("")
	lines.append("Example:")
	lines.append("User: I love you so much!")
	lines.append("{\"reply\": \"I love you so much too! My tail won't stop wagging.\", \"action\": \"love\", \"mood\": 1}")
	lines.append("User: My dog got sick today, I'm very sad.")
	lines.append("{\"reply\": \"I'm so sorry... I hope he gets well soon, I'm right here with you.\", \"action\": \"sad\", \"mood\": 0}")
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
		if Lang.is_en():
			who = "User" if m.role == "user" else "You"
		parts.append("%s: %s" % [who, m.content])
	parts.append("You:" if Lang.is_en() else "Sen:")
	return "\n".join(parts)

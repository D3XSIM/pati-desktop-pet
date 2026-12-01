class_name PetMemory
extends RefCounted
## Pati'nin hafızası. Dosya: user://memory.json (yalnızca bu bilgisayarda kalır).
##
## Üç katman var, hiçbiri ek model çağrısı gerektirmez (bilgisayarı yormaz):
##   history  Tüm sohbet (zaman damgalı). Son PROMPT_HISTORY mesaj modele aynen gider.
##   facts    Kullanıcı hakkında kalıcı bilgiler: ad, yaş, şehir.
##   notes    Hatırlamaya değer anlar: "köpeğim hastalandı", "en sevdiğim renk mavi"...
##            Her mesajda yalnızca konuyla ilgili ve en yeni birkaç not modele hatırlatılır.
## Eski mesajlar arasında da kelime benzerliğiyle arama yapılır ("geçen sefer pizzadan bahsetmiştik").

const PATH := "user://memory.json"
const MAX_HISTORY := 5000         # dosyada tutulan mesaj sayısı (çok eski sohbetler de açılabilsin)
const PROMPT_HISTORY := 8         # modele aynen giden son mesajlar
const MAX_NOTES := 60
const PROMPT_NOTES := 5           # her mesajda hatırlatılan not sayısı
const RECALL_NOTES := 8           # "hatırlıyor musun?" sorulunca
const NOTE_LENGTH := 140
const SESSION_GAP := 3 * 3600     # bu kadar ara verilince yeni bir konuşma sayılır

## Hatırlamaya değer duygular (sevgi, dans, yorgunluk gibi anlık şeyler değil).
const MEMORABLE_EMOTIONS := ["sad", "happy", "scared", "angry", "excited"]
# i18n-skip-begin (modele giden hafıza metinleri)
const EMOTION_TR := {"sad": "üzgündü", "happy": "mutluydu", "scared": "endişeliydi",
	"angry": "sinirliydi", "excited": "heyecanlıydı"}
# i18n-skip-end

## Kendinden bahsettiği cümleler: yaş, şehir, okul, iş, sevdikleri, hayvanları, planları...
const SELF_PATTERN := "(?i)(yaşındayım|yaşıyorum|oturuyorum|öğrenciyim|sınıf|okuyorum|okulum|çalışıyorum|mesleğim|işim|en sevdiğim|favori|sevmiyorum|nefret ediyorum|\\p{L}+(y[ıiuü]|[ıiuü]) (çok )?seviyorum|doğum günüm|yarın|haftaya|benim (bir )?\\p{L}+|\\p{L}+(ım|im|um|üm|m) var|\\p{L}+(ımın|imin|umun|ümün|mın|min|mun|mün|nın|nin) ad[ıi]|i live|my favorite|i have a|i'?m a)"
const RECALL_PATTERN := "(?i)(hatırl(?!at)|konuşmuştuk|demiştim|söylemiştim|anlatmıştım|bahsetmiştim|unuttun|remember|told you)"

## Arama yaparken yok sayılan sık kelimeler.
const STOPWORDS := ["ben", "sen", "bir", "çok", "ama", "için", "gibi", "daha", "bunu", "şunu", "neden",
	"nasıl", "şimdi", "bugün", "benim", "senin", "evet", "hayır", "tamam", "merhaba", "selam", "kuki",
	"nane", "pati", "the", "and", "you", "what", "that", "this", "with", "have"]

var history: Array[Dictionary] = []   # [{role: "user"|"assistant", content: String, t: unix}]
var facts := {}                      # {"user_name": "Ada", "age": 12, "city": "İzmir"}
var notes: Array[Dictionary] = []     # [{t: unix, text: String, emotion: String}]
var path := PATH


func _init(file_path := PATH) -> void:
	path = file_path


static func now() -> int:
	return int(Time.get_unix_time_from_system())


func add(role: String, content: String, t := -1) -> void:
	history.append({"role": role, "content": content, "t": now() if t < 0 else t})
	while history.size() > MAX_HISTORY:
		history.pop_front()


## Modele gönderilecek son mesajlar. İlk mesaj her zaman "user" olur.
func history_for_prompt() -> Array[Dictionary]:
	var start := maxi(0, history.size() - PROMPT_HISTORY)
	var out: Array[Dictionary] = []
	for i in range(start, history.size()):
		out.append({"role": history[i].role, "content": history[i].content})
	while not out.is_empty() and out[0].role != "user":
		out.pop_front()
	return out


# --------------------------------------------------------------- Öğrenme

## Mesajdan kalıcı bilgiler çıkarır: ad, yaş, şehir.
func remember_facts(text: String) -> void:
	var m := RegEx.create_from_string(
		"(?i)(?:benim ad[ıi]m|ad[ıi]m|ismim|my name is|call me)\\s+([A-Za-zÇĞİÖŞÜçğıöşü]{2,20})").search(text)
	if m:
		facts["user_name"] = _capitalize(m.get_string(1))
	m = RegEx.create_from_string("(?i)(?:(\\d{1,2}) yaşındayım|i'?m (\\d{1,2}) years? old|i am (\\d{1,2}) years? old)").search(text)
	if m:
		for g in range(1, 4):
			if not m.get_string(g).is_empty():
				facts["age"] = int(m.get_string(g))
	m = RegEx.create_from_string("([A-ZÇĞİÖŞÜ][a-zçğıöşü]{2,20})'?(?:da|de|ta|te) (?:yaşıyorum|oturuyorum)").search(text)
	if m == null:
		m = RegEx.create_from_string("(?i)i live in ([A-Za-z]{3,20})").search(text)
	if m and not m.get_string(1) in ["Bura", "Ora", "Şura", "Here"]:  # i18n-skip
		facts["city"] = _capitalize(m.get_string(1))


## Mesaj hatırlamaya değerse not olarak saklar. Not eklendiyse true döner.
func remember_note(text: String, feel := {}, t := -1) -> bool:
	var note := memorable_part(text, str(feel.get("emotion", "neutral")))
	if note.is_empty():
		return false
	var stamp := now() if t < 0 else t
	var key := Emotion.normalize(note)
	for n in notes:   # aynı şeyi tekrar söylediyse yalnızca tarihini yenile
		var other := Emotion.normalize(n.text)
		if other == key or (key.length() > 12 and (key in other or other in key)):
			n.t = stamp
			return false
	var emo := str(feel.get("emotion", ""))
	notes.append({"t": stamp, "text": note, "emotion": emo if emo in MEMORABLE_EMOTIONS else ""})
	while notes.size() > MAX_NOTES:
		notes.pop_front()
	return true


## Metnin hatırlamaya değer cümlelerini döndürür (yoksa "").
static func memorable_part(text: String, emotion := "neutral") -> String:
	var clean := text.strip_edges()
	if clean.length() < 8:
		return ""
	var norm := Emotion.normalize(clean)
	if "seni sev" in norm or "seni çok sev" in norm:  # i18n-skip
		return ""   # Pati'ye sevgi sözü kalıcı bir bilgi değil
	var self_re := RegEx.create_from_string(SELF_PATTERN)
	var emotional := emotion in MEMORABLE_EMOTIONS
	var kept: Array[String] = []
	# Cümlelere böl; "5. sınıfa gidiyorum" gibi sıra sayılarındaki nokta cümleyi bitirmez.
	for m in RegEx.create_from_string("(?:[^.!?…\\n]|(?<=\\d)\\.)+[.!?…]*").search_all(clean):
		var s := m.get_string().strip_edges()
		if s.length() < 6 or s.ends_with("?"):
			continue   # sorular bilgi değildir
		if emotional or self_re.search(s) != null:
			kept.append(s)
	var out := " ".join(kept)
	if out.length() > NOTE_LENGTH:
		out = out.left(NOTE_LENGTH - 1).strip_edges() + "…"
	return out


# ------------------------------------------------------------ Hatırlama

## Sistem prompt'una eklenecek hafıza bölümü. Hatırlanacak bir şey yoksa "".
# i18n-skip-begin (modele gider)
func build_context(user_text: String, t := -1) -> String:
	var stamp := now() if t < 0 else t
	var recall := RegEx.create_from_string(RECALL_PATTERN).search(user_text) != null
	var lines: Array[String] = []

	var about: Array[String] = []
	if facts.has("age"):
		about.append("%d yaşında" % int(facts.age))
	if facts.has("city"):
		about.append("%s'da yaşıyor" % str(facts.city))
	if not about.is_empty():
		lines.append("- Kullanıcı " + ", ".join(about) + ".")

	for n in pick_notes(user_text, RECALL_NOTES if recall else PROMPT_NOTES):
		var when := relative_time(int(n.t), stamp)
		var feel: String = EMOTION_TR.get(str(n.get("emotion", "")), "")
		lines.append("- %sKullanıcı (senin değil, onun hayatı) şunu söyledi: \"%s\"%s" % [when + " " if not when.is_empty() else "", n.text,
			" (" + feel + ")" if not feel.is_empty() else ""])

	for pair in search_history(user_text, 3 if recall else 2):
		var when := relative_time(int(pair.t), stamp)
		var line := "- %sKullanıcı: \"%s\"" % [when + " konuşurken " if not when.is_empty() else "", _short(pair.user)]
		if not str(pair.reply).is_empty():
			line += " / Sen: \"%s\"" % _short(pair.reply)
		lines.append(line)

	var last := last_message_time()
	var gap := stamp - last
	if last > 0 and gap >= SESSION_GAP:
		lines.append("- En son %s konuştunuz." % relative_time(last, stamp))

	if lines.is_empty():
		return ""
	var head := "\nHafızan (kullanıcıyla daha önce konuştukların, kullanıcının söyledikleri):"
	var tail := "Uygun düşerse bunlara değin: hatırladığını göster, nasıl olduğunu sor. Her cevapta tekrar etme, uydurma."
	if recall:
		tail = "Kullanıcı geçmişi soruyor: yukarıdakilerden hatırladıklarını söyle. Listede olmayan bir şeyi hatırlıyormuş gibi yapma."
	return "\n".join([head] + lines + [tail])
# i18n-skip-end


## Şu anki mesajla ilgili ve en yeni notları (eskiden yeniye sıralı) seçer.
func pick_notes(user_text: String, count: int) -> Array[Dictionary]:
	var words := keywords(user_text)
	var scored: Array = []
	for i in notes.size():
		var overlap := _overlap(words, keywords(notes[i].text))
		var recency := float(i + 1) / float(notes.size())       # 0..1, yeni olan büyük
		scored.append([overlap * 3.0 + recency, i])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var idx: Array[int] = []
	for k in mini(count, scored.size()):
		idx.append(int(scored[k][1]))
	idx.sort()
	var out: Array[Dictionary] = []
	for i in idx:
		out.append(notes[i])
	return out


## Modele zaten gönderilen son mesajlardan ÖNCEKİ konuşmalarda, bu mesajla ortak kelimesi
## olan kullanıcı mesajlarını (ve Pati'nin cevabını) bulur.
func search_history(user_text: String, count: int) -> Array[Dictionary]:
	var words := keywords(user_text)
	if words.is_empty():
		return []
	var limit := history.size() - PROMPT_HISTORY
	var found: Array = []
	for i in range(0, maxi(limit, 0)):
		if history[i].role != "user":
			continue
		var overlap := _overlap(words, keywords(str(history[i].content)))
		if overlap > 0:
			found.append([overlap, i])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] > b[1]))
	var out: Array[Dictionary] = []
	for k in mini(count, found.size()):
		var i := int(found[k][1])
		var reply := ""
		if i + 1 < history.size() and history[i + 1].role == "assistant":
			reply = str(history[i + 1].content)
		out.append({"t": int(history[i].get("t", 0)), "user": str(history[i].content), "reply": reply})
	return out


## Aramada kullanılan kelime kökleri: 4+ harfli, sık kelime olmayan, ilk 5 harf
## (Türkçe ekleri yok saymak için: "pizzayı" ve "pizzadan" ikisi de "pizza").
static var _kw_cache := {}


static func keywords(text: String) -> PackedStringArray:
	if _kw_cache.has(text):
		return _kw_cache[text]
	if _kw_cache.size() > 20000:
		_kw_cache.clear()
	var out := _keywords(text)
	_kw_cache[text] = out
	return out


static func _keywords(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in Emotion.normalize(text).split(" ", false):
		if w.length() < 4 or w in STOPWORDS:
			continue
		var stem := w.left(5)
		if not stem in out:
			out.append(stem)
	return out


static func _overlap(a: PackedStringArray, b: PackedStringArray) -> int:
	var n := 0
	for w in a:
		if w in b:
			n += 1
	return n


func last_message_time() -> int:
	for i in range(history.size() - 1, -1, -1):
		if int(history[i].get("t", 0)) > 0:
			return int(history[i].t)
	return 0


## "az önce", "bugün", "dün", "3 gün önce", "2 hafta önce"... Zaman bilinmiyorsa "".
static func relative_time(t: int, at: int) -> String:
	if t <= 0:
		return ""
	var d := maxi(at - t, 0)
	if d < 3600:
		return Lang.t("az önce")
	var day_t := Time.get_date_dict_from_unix_time(t)
	var day_now := Time.get_date_dict_from_unix_time(at)
	var days := int((Time.get_unix_time_from_datetime_dict(day_now) - Time.get_unix_time_from_datetime_dict(day_t)) / 86400)
	if days == 0:
		return Lang.t("bugün")
	if days == 1:
		return Lang.t("dün")
	if days < 7:
		return Lang.t("%d gün önce") % days
	if days < 30:
		return Lang.t("%d hafta önce") % (days / 7)
	if days < 365:
		return Lang.t("%d ay önce") % (days / 30)
	return Lang.t("%d yıl önce") % (days / 365)


static func _short(text: String) -> String:
	var t := text.strip_edges().replace("\n", " ")
	return t if t.length() <= 90 else t.left(89).strip_edges() + "…"


static func _capitalize(word: String) -> String:
	var first := word.left(1)
	first = "İ" if first == "i" else ("I" if first == "ı" else first.to_upper())
	return first + word.substr(1)


# ------------------------------------------- Modelden bağımsız hatırlama

## "Hatırlıyor musun?" türü bir soru mu?
static func is_recall(text: String) -> bool:
	return RegEx.create_from_string(RECALL_PATTERN).search(text) != null


## Hatırlama sorusuna notlardan cevap: 'Hatırlıyorum! 3 gün önce bana "..." demiştin.'
## Küçük modeller hafızayı kullanmazsa bu cevap kullanılır. Uygun not yoksa "".
func recall_answer(user_text: String, t := -1) -> String:
	if notes.is_empty() or not is_recall(user_text):
		return ""
	var stamp := now() if t < 0 else t
	var words := keywords(user_text)
	var best: Array[Dictionary] = []
	for n in notes:
		if _overlap(words, keywords(n.text)) > 0:
			best.append(n)
	if best.is_empty():           # genel soru: en yeni iki not
		best = notes.slice(maxi(0, notes.size() - 2))
	else:
		best = best.slice(maxi(0, best.size() - 1))
	var parts: Array[String] = []
	for n in best:
		var when := relative_time(int(n.t), stamp)
		parts.append(Lang.t("%s\"%s\" demiştin") % [when + " " if not when.is_empty() else "", str(n.text).trim_suffix(".")])
	return Lang.t("Hatırlıyorum! %s.") % ", ".join(parts)


## Cevap, hatırlanan notlardan en az birinin anahtar kelimesini içeriyor mu?
func mentions_memory(reply: String, user_text: String) -> bool:
	var reply_words := keywords(reply)
	for n in pick_notes(user_text, RECALL_NOTES):
		if _overlap(reply_words, keywords(n.text)) > 0:
			return true
	return false


## Uzun bir aradan sonra, yakın zamanda anlatılmış üzücü/korkutucu bir olayı bir kez sorar.
## ("Dün sınavından korktuğunu söylemiştin, nasıl geçti?") Sorulacak bir şey yoksa "".
func follow_up(t := -1) -> String:
	var stamp := now() if t < 0 else t
	var last := last_message_time()
	if last <= 0 or stamp - last < SESSION_GAP:
		return ""
	for i in range(notes.size() - 1, -1, -1):
		var n := notes[i]
		if bool(n.get("asked", false)) or str(n.get("emotion", "")) not in ["sad", "scared", "angry"]:
			continue
		if stamp - int(n.t) > 7 * 86400:
			break
		n["asked"] = true
		var when := relative_time(int(n.t), stamp)
		var lead := (_capitalize(when) + " bana " if not when.is_empty() else "Bana ")  # i18n-skip
		if Lang.is_en():
			lead = (_capitalize(when) + " you told me " if not when.is_empty() else "You told me ")
		return Lang.t("%s\"%s\" demiştin. Şimdi nasılsın, ne oldu?") % [lead, str(n.text).trim_suffix(".")]
	return ""


# --------------------------------------------------------------- Sohbetler

## Geçmişi sohbetlere böler: 3 saatten uzun ara ya da gün değişimi yeni bir sohbet başlatır.
## Dönüş (eskiden yeniye): [{from, to, start, end, title, count}]
func sessions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cur := {}
	for i in history.size():
		var t := int(history[i].get("t", 0))
		var new_one := cur.is_empty()
		if not new_one and t > 0 and int(cur.end) > 0:
			new_one = t - int(cur.end) >= SESSION_GAP or _local_day(t) != _local_day(int(cur.end))
		if new_one:
			cur = {"from": i, "to": i, "start": t, "end": t}
			out.append(cur)
		else:
			cur.to = i
			if t > 0:
				cur.end = t
				if int(cur.start) <= 0:
					cur.start = t
	for s in out:
		s["count"] = int(s.to) - int(s.from) + 1
		s["title"] = _session_title(s)
	return out


static func _local_day(t: int) -> int:
	return int((t + Reminders.tz_offset()) / 86400)


func _session_title(s: Dictionary) -> String:
	for i in range(int(s.from), int(s.to) + 1):
		if history[i].role == "user":
			return _short(str(history[i].content)).left(48)
	return Lang.t("(sohbet)")


## Bir sohbetteki kullanıcı mesajlarının anahtar kelimeleri.
func session_keywords(s: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for i in range(int(s.from), int(s.to) + 1):
		if history[i].role != "user":
			continue
		for w in keywords(str(history[i].content)):
			if not w in out:
				out.append(w)
	return out


## Bu sohbetle aynı konulardan bahseden diğer sohbetler (en ilgili önce).
## Dönüş: [{index, shared: [ortak kelimeler]}]
func related_sessions(all: Array[Dictionary], index: int, count := 3) -> Array[Dictionary]:
	var mine := session_keywords(all[index])
	var scored: Array = []
	for j in all.size():
		if j == index:
			continue
		var shared: Array[String] = []
		for w in session_keywords(all[j]):
			if w in mine:
				shared.append(w)
		if shared.size() >= 2 or (shared.size() == 1 and shared[0].length() >= 5):
			scored.append({"index": j, "shared": shared})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.shared.size() > b.shared.size() or (a.shared.size() == b.shared.size() and a.index > b.index))
	var out: Array[Dictionary] = []
	for k in mini(count, scored.size()):
		out.append(scored[k])
	return out


## Sohbetlerde arama: kelimelerin hepsi sohbette geçiyorsa eşleşir.
func search_sessions(all: Array[Dictionary], query: String) -> Array[int]:
	var words := Emotion.normalize(query).split(" ", false)
	var out: Array[int] = []
	for j in all.size():
		var text := ""
		for i in range(int(all[j].from), int(all[j].to) + 1):
			text += " " + Emotion.normalize(str(history[i].content))
		var ok := true
		for w in words:
			if not w in text:
				ok = false
				break
		if ok:
			out.append(j)
	return out


## Sohbet listesinde gösterilecek tarih: "Bugün 19:40", "Dün 21:05", "28 Kasım 14:10".
static func session_label(t: int, at := -1) -> String:
	if t <= 0:
		return Lang.t("Eski")
	var ref := now() if at < 0 else at
	var d := Time.get_datetime_dict_from_unix_time(t + Reminders.tz_offset())
	var hm := "%02d:%02d" % [d.hour, d.minute]
	var days := _local_day(ref) - _local_day(t)
	if days == 0:
		return Lang.t("Bugün %s") % hm
	if days == 1:
		return Lang.t("Dün %s") % hm
	var label := "%d %s" % [d.day, Lang.t(TimeInfo.MONTHS[int(d.month) - 1])]
	if days > 300:
		label += " %d" % d.year
	return label + " " + hm


# ------------------------------------------------------------------ Dosya

func clear() -> void:
	history.clear()
	facts.clear()
	notes.clear()
	save()


func load_memory() -> void:
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return
	history.clear()
	for item in data.get("history", []):
		if typeof(item) == TYPE_DICTIONARY and item.has("role") and item.has("content"):
			history.append({"role": str(item.role), "content": str(item.content), "t": int(item.get("t", 0))})
	facts = data.get("facts", {}) if typeof(data.get("facts")) == TYPE_DICTIONARY else {}
	notes.clear()
	for item in data.get("notes", []):
		if typeof(item) == TYPE_DICTIONARY and item.has("text"):
			notes.append({"t": int(item.get("t", 0)), "text": str(item.text), "emotion": str(item.get("emotion", "")),
				"asked": bool(item.get("asked", false))})


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": 2, "history": history, "facts": facts, "notes": notes}, "\t"))

class_name ResponseParser
extends RefCounted
## Modelin cevabını { reply, action, mood } biçimine çevirir.
## Küçük modeller JSON'u sık sık bozar; bu yüzden her adımda yedek plan var:
##   1) <think> bloklarını ve ```kod çitlerini``` temizle
##   2) Metindeki ilk {...} bloğunu JSON olarak çözmeyi dene
##   3) Olmazsa "reply": "..." alanını regex ile çek
##   4) O da olmazsa metnin kendisini cevap say

const ALLOWED_ACTIONS := ["idle", "happy", "dance", "sleep", "sleepy", "sad", "jump", "talk", "love", "surprised"]
const MAX_REPLY_LENGTH := 280


static func parse(raw: String) -> Dictionary:
	var result := {"reply": "", "action": "idle", "mood": 0, "json": false}
	var text := clean(raw)
	if text.is_empty():
		return result

	var start := text.find("{")
	var end := text.rfind("}")
	if start != -1 and end > start:
		var data: Variant = JSON.parse_string(text.substr(start, end - start + 1))
		if typeof(data) == TYPE_DICTIONARY and data.has("reply"):
			result.reply = str(data.reply)
			result.action = normalize_action(data.get("action", "idle"))
			result.mood = normalize_mood(data.get("mood", 0))
			result.json = true
			result.reply = _finish(result.reply)
			return result

	var re := RegEx.create_from_string("\"reply\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
	var m := re.search(text)
	if m == null:   # kapanmamış JSON: "reply": "... (token sınırında kesilmiş)
		m = RegEx.create_from_string("\"reply\"\\s*:\\s*\"([^\"]*)").search(text)
	if m:
		result.reply = _finish(m.get_string(1).replace("\\n", " ").replace("\\\"", "\""))
		var ra := RegEx.create_from_string("\"action\"\\s*:\\s*\"(\\w+)\"")
		var am := ra.search(text)
		if am:
			result.action = normalize_action(am.get_string(1))
		return result

	result.reply = _finish(text)
	return result


## <think>...</think> düşünme bloklarını ve kod çitlerini siler.
static func clean(raw: String) -> String:
	var text := raw
	var think := RegEx.create_from_string("(?s)<think>.*?</think>")
	text = think.sub(text, "", true)
	var open := text.find("<think>")
	if open != -1:   # kapanmamış düşünme bloğu: cevap hiç başlamamış
		text = text.substr(0, open)
	var fence := RegEx.create_from_string("```(?:json)?")
	text = fence.sub(text, "", true)
	return text.strip_edges()


static func normalize_action(value: Variant) -> String:
	var a := str(value).strip_edges().to_lower()
	return a if a in ALLOWED_ACTIONS else "idle"


static func normalize_mood(value: Variant) -> int:
	var n := 0
	if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
		n = int(value)
	elif typeof(value) == TYPE_STRING and str(value).is_valid_int():
		n = str(value).to_int()
	return clampi(n, -2, 2)


## Emojileri ve benzeri sembolleri siler: konuşma balonunun yazı tipi bunları gösteremez.
static func strip_emoji(text: String) -> String:
	var out := ""
	for ch in text:
		var c := ch.unicode_at(0)
		var is_emoji := c >= 0x1F000 or (c >= 0x2600 and c <= 0x27BF) or (c >= 0x2B00 and c <= 0x2BFF)
		var is_joiner := c == 0xFE0F or c == 0x200D
		if is_emoji or is_joiner:
			continue
		out += ch
	return out


## Küçük modeller kurallara rağmen asistan gibi konuşabiliyor ("Size nasıl yardımcı olabilirim?").
## Bu kalıbı taşıyan cümleleri siler; geriye hiçbir şey kalmazsa metni olduğu gibi bırakır.
static func strip_assistant_phrases(text: String) -> String:
	var bad := RegEx.create_from_string(
		"(?i)(yard[ıi]mc[ıi] olabilir|yard[ıi]m edebilir|how (can|may) i (help|assist)|i'?m an? (ai|assistant)|yapay zek[aâ] (asistan|model))")
	var parts := RegEx.create_from_string("[^.!?…]+[.!?…]*").search_all(text)
	var kept: Array[String] = []
	var removed := false
	for m in parts:
		var sentence := m.get_string().strip_edges()
		if sentence.is_empty():
			continue
		if bad.search(sentence) == null:
			kept.append(sentence)
		else:
			removed = true
	if not removed:
		return text      # hiçbir şey silinmediyse metne dokunma
	return " ".join(kept)


## Küçük modellerin bıraktığı artıkları siler: <tool_call> gibi etiketler, süslü parantez, backtick...
static func clean_junk(text: String) -> String:
	var t := RegEx.create_from_string("<[^<>]{1,24}>").sub(text, " ", true)
	t = RegEx.create_from_string("[`{}\\[\\]|]+").sub(t, " ", true)
	t = t.strip_edges()
	while t.length() >= 1 and t[0] in ["'", "\"", ",", ":"]:
		t = t.substr(1).strip_edges()
	while t.length() >= 1 and t[t.length() - 1] in ["'", "\"", ",", ":"]:
		t = t.substr(0, t.length() - 1).strip_edges()
	# Hiç harf yoksa anlamlı bir cevap değildir.
	if RegEx.create_from_string("\\p{L}").search(t) == null:
		return ""
	return t


static func _finish(reply: String) -> String:
	var r := strip_assistant_phrases(clean_junk(strip_emoji(reply))).strip_edges()
	while "  " in r:
		r = r.replace("  ", " ")
	if r.length() >= 2 and r.begins_with("\"") and r.ends_with("\""):
		r = r.substr(1, r.length() - 2).strip_edges()
	if r.length() > MAX_REPLY_LENGTH:
		r = r.substr(0, MAX_REPLY_LENGTH - 1).strip_edges() + "…"
	return r

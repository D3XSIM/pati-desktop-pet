class_name ResponseParser
extends RefCounted
## Modelin cevabını { reply, action, mood } biçimine çevirir.
## Küçük modeller JSON'u sık sık bozar; bu yüzden her adımda yedek plan var:
##   1) <think> bloklarını ve ```kod çitlerini``` temizle
##   2) Metindeki ilk {...} bloğunu JSON olarak çözmeyi dene
##   3) Olmazsa "reply": "..." alanını regex ile çek
##   4) O da olmazsa metnin kendisini cevap say

const ALLOWED_ACTIONS := ["idle", "happy", "dance", "sleep", "sad", "jump", "talk"]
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


static func _finish(reply: String) -> String:
	var r := reply.strip_edges()
	if r.length() >= 2 and r.begins_with("\"") and r.ends_with("\""):
		r = r.substr(1, r.length() - 2).strip_edges()
	if r.length() > MAX_REPLY_LENGTH:
		r = r.substr(0, MAX_REPLY_LENGTH - 1).strip_edges() + "…"
	return r

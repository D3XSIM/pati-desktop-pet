class_name PetMemory
extends RefCounted
## Kısa süreli sohbet hafızası ve kullanıcı hakkında birkaç küçük bilgi.
## Dosya: user://memory.json (yalnızca bu bilgisayarda kalır).

const PATH := "user://memory.json"
const MAX_HISTORY := 12
const PROMPT_HISTORY := 8

var history: Array[Dictionary] = []   # [{role: "user"|"assistant", content: String}]
var facts := {}                      # ör. {"user_name": "Ada"}
var path := PATH


func _init(file_path := PATH) -> void:
	path = file_path


func add(role: String, content: String) -> void:
	history.append({"role": role, "content": content})
	while history.size() > MAX_HISTORY:
		history.pop_front()


## Modele gönderilecek son mesajlar. İlk mesaj her zaman "user" olur.
func history_for_prompt() -> Array[Dictionary]:
	var start := maxi(0, history.size() - PROMPT_HISTORY)
	var out: Array[Dictionary] = []
	for i in range(start, history.size()):
		out.append(history[i])
	while not out.is_empty() and out[0].role != "user":
		out.pop_front()
	return out


## Mesajdan basit bilgiler çıkarır ("benim adım Ada" → user_name = Ada).
func remember_facts(text: String) -> void:
	var re := RegEx.create_from_string(
		"(?i)(?:benim ad[ıi]m|ad[ıi]m|ismim|my name is|call me)\\s+([A-Za-zÇĞİÖŞÜçğıöşü]{2,20})")
	var m := re.search(text)
	if m:
		var name := m.get_string(1)
		facts["user_name"] = name.left(1).to_upper() + name.substr(1)


func clear() -> void:
	history.clear()
	facts.clear()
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
			history.append({"role": str(item.role), "content": str(item.content)})
	facts = data.get("facts", {}) if typeof(data.get("facts")) == TYPE_DICTIONARY else {}


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"history": history, "facts": facts}, "\t"))

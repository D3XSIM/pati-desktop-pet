class_name OpenAICompatProvider
extends BaseProvider
## OpenAI uyumlu /chat/completions uç noktası.
## LM Studio, llama.cpp llama-server, KoboldCpp, Jan, Ollama ve bulutta
## OpenAI, Gemini, OpenRouter, Groq, DeepSeek, Mistral ile çalışır.


func _headers(opts: Dictionary) -> PackedStringArray:
	var h := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	var key := str(opts.get("api_key", ""))
	if not key.is_empty():
		h.append("Authorization: Bearer " + key)
	if opts.get("preset_id", "") == "openrouter":
		h.append("X-Title: Pati Desktop Pet")
	return h


## Cevabın biçimi: küçük modeller serbest bırakılınca JSON'u sık sık bozar.
## Destekleyen sunucularda (LM Studio, llama.cpp, Ollama, OpenAI) cevap bu şemaya zorlanır.
const REPLY_SCHEMA := {
	"type": "json_schema",
	"json_schema": {
		"name": "pet_reply",
		"strict": true,
		"schema": {
			"type": "object",
			"properties": {
				"reply": {"type": "string"},
				"action": {"type": "string", "enum": ["idle", "happy", "love", "dance", "jump", "surprised", "sad", "sleepy"]},
				"mood": {"type": "integer", "enum": [-1, 0, 1]},
			},
			"required": ["reply", "action", "mood"],
			"additionalProperties": false,
		},
	},
}


static func build_body(system: String, messages: Array, opts: Dictionary, structured: bool) -> Dictionary:
	var msgs: Array = [{"role": "system", "content": system}]
	msgs.append_array(messages)
	var body := {
		"messages": msgs,
		"max_tokens": int(opts.get("max_tokens", 120)),
		"temperature": 0.8,
		"stream": false,
	}
	var model := str(opts.get("model", ""))
	if not model.is_empty():
		body["model"] = model   # yerel sunucular boş bırakılınca yüklü modeli kullanır
	if structured:
		body["response_format"] = REPLY_SCHEMA
	var tools: Array = opts.get("tools", [])
	if not tools.is_empty():
		var defs: Array = []
		for t in tools:
			defs.append({"type": "function", "function": {
				"name": t.name, "description": t.description, "parameters": t.parameters}})
		body["tools"] = defs
		body["tool_choice"] = "auto"
	return body


func supports_tools() -> bool:
	return true


func image_content(text: String, jpeg_base64: String) -> Variant:
	return [
		{"type": "text", "text": text},
		{"type": "image_url", "image_url": {"url": "data:image/jpeg;base64," + jpeg_base64}},
	]


func tool_result_messages(calls: Array, results: Array) -> Array:
	var out: Array = []
	for i in calls.size():
		out.append({"role": "tool", "tool_call_id": calls[i].id, "content": str(results[i])})
	return out


## Cevaptaki tool_calls'u ortak biçime çevirir: [{id, name, args}]
static func parse_tool_calls(message: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = message.get("tool_calls")
	if typeof(raw) != TYPE_ARRAY:
		return out
	for i in raw.size():
		var c: Variant = raw[i]
		if typeof(c) != TYPE_DICTIONARY or typeof(c.get("function")) != TYPE_DICTIONARY:
			continue
		var fn: Dictionary = c.function
		var args: Variant = fn.get("arguments", {})
		if typeof(args) == TYPE_STRING:
			args = JSON.parse_string(args) if not str(args).strip_edges().is_empty() else {}
		var id := str(c.get("id", ""))
		out.append({"id": id if not id.is_empty() else "call_%d" % i, "name": str(fn.get("name", "")),
			"args": args if typeof(args) == TYPE_DICTIONARY else {}})
	return out


## Denenecek adresler: önce yazılan, sonra (sonunda /v1 yoksa) /v1 eklenmiş hâli.
## Kullanıcılar adresi sık sık "http://localhost:1234" diye /v1 olmadan yazıyor.
static func base_candidates(base: String) -> Array[String]:
	var b := base.strip_edges().trim_suffix("/")
	var out: Array[String] = [b]
	if not b.ends_with("/v1") and not "/v1/" in b and not b.ends_with("/openai"):
		out.append(b + "/v1")
	return out


## 2xx gelse bile gövdede "error" varsa ya da beklenen alan yoksa bu adres yanlıştır.
static func looks_wrong_endpoint(res: Dictionary, expected_key: String) -> bool:
	var code := int(res.get("code", 0))
	if code == 404 or code == 405:
		return true
	if not res.ok:
		return false
	var data: Variant = res.get("data")
	return typeof(data) != TYPE_DICTIONARY or data.has("error") or not data.has(expected_key)


func chat(brain: Node, system: String, messages: Array, opts: Dictionary) -> Dictionary:
	var base := str(opts.get("base_url", ""))
	if base.is_empty():
		return fail(Lang.t("Sunucu adresi boş. Ayarlardan adres gir."))
	var structured := bool(opts.get("structured", false))
	var timeout := float(opts.get("timeout", 30))
	var res := {}
	for candidate in base_candidates(base):
		var url := join_url(candidate, "chat/completions")
		res = await brain.request_json(
			HTTPClient.METHOD_POST, url, _headers(opts), build_body(system, messages, opts, structured), timeout)
		# Sunucu şemalı cevabı desteklemiyorsa (400/422) şemasız tekrar dene.
		if not res.ok and structured and int(res.get("code", 0)) in [400, 422]:
			res = await brain.request_json(
				HTTPClient.METHOD_POST, url, _headers(opts), build_body(system, messages, opts, false), timeout)
		if int(res.get("code", 0)) == 0 or not looks_wrong_endpoint(res, "choices"):
			break   # bağlanılamadı (başka adres denemek boşuna) ya da doğru adres bulundu
	if not res.ok:
		return fail(error_from_response(res), int(res.get("code", 0)))
	var data: Variant = res.get("data")
	if typeof(data) == TYPE_DICTIONARY and data.has("error"):
		return fail(error_from_response(res), int(res.get("code", 0)))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("choices")) != TYPE_ARRAY or data.choices.is_empty():
		return fail(Lang.t("Sunucudan beklenmeyen cevap geldi. Adresin sonunda /v1 olduğundan emin ol."), int(res.get("code", 0)))
	var message: Variant = data.choices[0].get("message", {})
	if typeof(message) != TYPE_DICTIONARY:
		message = {}
	var content: Variant = message.get("content")
	var text := "" if content == null else str(content)
	var calls := parse_tool_calls(message)
	if not calls.is_empty():
		var out := success(text)
		out["tool_calls"] = calls
		var raw_calls: Array = []
		for c in calls:
			raw_calls.append({"id": c.id, "type": "function",
				"function": {"name": c.name, "arguments": JSON.stringify(c.args)}})
		out["assistant_message"] = {"role": "assistant", "content": text, "tool_calls": raw_calls}
		return out
	if text.strip_edges().is_empty():
		return fail(Lang.t("Model boş cevap verdi. Max token değerini artırmayı dene."))
	return success(text)


func list_models(brain: Node, opts: Dictionary) -> Dictionary:
	var base := str(opts.get("base_url", ""))
	if base.is_empty():
		return {"ok": false, "models": [], "error": Lang.t("Sunucu adresi boş.")}
	var res := {}
	for candidate in base_candidates(base):
		res = await brain.request_json(
			HTTPClient.METHOD_GET, join_url(candidate, "models"), _headers(opts), null, 15.0)
		if int(res.get("code", 0)) == 0 or not looks_wrong_endpoint(res, "data"):
			break
	if not res.ok or looks_wrong_endpoint(res, "data"):
		return {"ok": false, "models": [], "error": error_from_response(res)}
	var models: Array[String] = []
	var data: Variant = res.get("data")
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("data")) == TYPE_ARRAY:
		for m in data.data:
			if typeof(m) == TYPE_DICTIONARY and m.has("id"):
				models.append(str(m.id).trim_prefix("models/"))
	models.sort()
	return {"ok": true, "models": models, "error": ""}

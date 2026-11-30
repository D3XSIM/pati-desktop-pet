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
				"action": {"type": "string", "enum": ["idle", "happy", "dance", "sleep", "sad", "jump"]},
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
	return body


func chat(brain: Node, system: String, messages: Array, opts: Dictionary) -> Dictionary:
	var base := str(opts.get("base_url", ""))
	if base.is_empty():
		return fail("Sunucu adresi boş. Ayarlardan adres gir.")
	var structured := bool(opts.get("structured", false))
	var url := join_url(base, "chat/completions")
	var timeout := float(opts.get("timeout", 30))
	var res: Dictionary = await brain.request_json(
		HTTPClient.METHOD_POST, url, _headers(opts), build_body(system, messages, opts, structured), timeout)
	# Sunucu şemalı cevabı desteklemiyorsa (400/422) şemasız tekrar dene.
	if not res.ok and structured and int(res.get("code", 0)) in [400, 422]:
		res = await brain.request_json(
			HTTPClient.METHOD_POST, url, _headers(opts), build_body(system, messages, opts, false), timeout)
	if not res.ok:
		return fail(error_from_response(res), int(res.get("code", 0)))
	var data: Variant = res.get("data")
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("choices")) != TYPE_ARRAY or data.choices.is_empty():
		return fail("Sunucudan beklenmeyen cevap geldi.")
	var message: Variant = data.choices[0].get("message", {})
	var content: Variant = message.get("content") if typeof(message) == TYPE_DICTIONARY else null
	if content == null or str(content).strip_edges().is_empty():
		return fail("Model boş cevap verdi. Max token değerini artırmayı dene.")
	return success(str(content))


func list_models(brain: Node, opts: Dictionary) -> Dictionary:
	var base := str(opts.get("base_url", ""))
	if base.is_empty():
		return {"ok": false, "models": [], "error": "Sunucu adresi boş."}
	var res: Dictionary = await brain.request_json(
		HTTPClient.METHOD_GET, join_url(base, "models"), _headers(opts), null, 15.0)
	if not res.ok:
		return {"ok": false, "models": [], "error": error_from_response(res)}
	var models: Array[String] = []
	var data: Variant = res.get("data")
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("data")) == TYPE_ARRAY:
		for m in data.data:
			if typeof(m) == TYPE_DICTIONARY and m.has("id"):
				models.append(str(m.id).trim_prefix("models/"))
	models.sort()
	return {"ok": true, "models": models, "error": ""}

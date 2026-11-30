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


func chat(brain: Node, system: String, messages: Array, opts: Dictionary) -> Dictionary:
	var base := str(opts.get("base_url", ""))
	if base.is_empty():
		return fail("Sunucu adresi boş. Ayarlardan adres gir.")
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
	var res: Dictionary = await brain.request_json(
		HTTPClient.METHOD_POST, join_url(base, "chat/completions"), _headers(opts), body,
		float(opts.get("timeout", 30)))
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

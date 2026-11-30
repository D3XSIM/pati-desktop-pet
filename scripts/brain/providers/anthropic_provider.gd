class_name AnthropicProvider
extends BaseProvider
## Anthropic Claude Messages API (POST /v1/messages), kullanıcının kendi API anahtarıyla.
## GDScript için resmi SDK olmadığından ham HTTP kullanılır.
##
## Notlar:
## - Güncel modellerde düşünme (thinking) her zaman açıktır ve düşünme token'ları
##   max_tokens'a dahildir. Kısa cevap istesek de max_tokens'ı geniş tutuyoruz
##   (yalnızca kullanılan token ücretlendirilir); kısalığı prompt sağlıyor.
## - Sohbet basit olduğu için destekleyen modellerde effort "low" gönderilir.
## - Destekleyen modellerde güvenlik reddi olursa sunucu tarafı yedek model
##   (fallbacks: "default") isteği otomatik olarak devralır.

const API_VERSION := "2026-10-21"
const MIN_MAX_TOKENS := 2048

# Bu ön eklerle başlayan modeller output_config.effort destekler.
const EFFORT_MODELS := [
	"claude-fable-", "claude-mythos-", "claude-opus-5", "claude-sonnet-5", "claude-haiku-5",
	"claude-opus-4-6", "claude-opus-4-7", "claude-opus-4-8", "claude-sonnet-4-6",
]
# Sunucu tarafı yedek model (fallbacks: "default") desteklenen modeller.
const FALLBACK_MODELS := ["claude-opus-5-5", "claude-opus-5", "claude-fable-5-2", "claude-fable-5-1", "claude-sonnet-5-5"]


func _headers(opts: Dictionary, with_fallback := false) -> PackedStringArray:
	var h := PackedStringArray([
		"content-type: application/json",
		"anthropic-version: " + API_VERSION,
		"x-api-key: " + str(opts.get("api_key", "")),
	])
	if with_fallback:
		h.append("anthropic-beta: server-side-fallback-2026-07-01")
	return h


static func supports_effort(model: String) -> bool:
	for prefix in EFFORT_MODELS:
		if model.begins_with(prefix):
			return true
	return false


static func supports_fallback(model: String) -> bool:
	return model in FALLBACK_MODELS


## Claude, mesajların user/assistant sırasıyla gelmesini ve user ile başlamasını ister.
## İçeriği blok dizisi olan mesajlar (araç çağrısı / araç sonucu) olduğu gibi korunur.
static func normalize_messages(messages: Array) -> Array:
	var out: Array = []
	for m in messages:
		var role := "assistant" if m.role == "assistant" else "user"
		if out.is_empty() and role != "user":
			continue
		var blocks := typeof(m.content) == TYPE_ARRAY
		if not blocks and not out.is_empty() and out.back().role == role and typeof(out.back().content) == TYPE_STRING:
			out.back().content += "\n" + str(m.content)
		else:
			out.append({"role": role, "content": m.content if blocks else str(m.content)})
	return out


func supports_tools() -> bool:
	return true


func image_content(text: String, jpeg_base64: String) -> Variant:
	return [
		{"type": "image", "source": {"type": "base64", "media_type": "image/jpeg", "data": jpeg_base64}},
		{"type": "text", "text": text},
	]


## Tüm araç sonuçları tek bir user mesajında döner (paralel çağrılar için gerekli).
func tool_result_messages(calls: Array, results: Array) -> Array:
	var blocks: Array = []
	for i in calls.size():
		blocks.append({"type": "tool_result", "tool_use_id": calls[i].id, "content": str(results[i])})
	return [{"role": "user", "content": blocks}]


func build_body(system: String, messages: Array, opts: Dictionary) -> Dictionary:
	var model := str(opts.get("model", ""))
	if model.is_empty():
		model = "claude-opus-5-5"
	var body := {
		"model": model,
		"max_tokens": maxi(int(opts.get("max_tokens", 120)), MIN_MAX_TOKENS),
		"system": system,
		"messages": normalize_messages(messages),
	}
	if supports_effort(model):
		body["output_config"] = {"effort": "low"}
	if supports_fallback(model):
		body["fallbacks"] = "default"
	var defs: Array = []
	for t in opts.get("tools", []):
		defs.append({"name": t.name, "description": t.description, "input_schema": t.parameters})
	if bool(opts.get("web_search_native", false)):
		# Anthropic'in sunucu tarafı web araması: arama Anthropic'te yapılır, sonuç aynı cevapta gelir.
		defs.append({"type": native_search_type(model), "name": "web_search", "max_uses": 2})
	if not defs.is_empty():
		body["tools"] = defs
	return body


## Dinamik filtreli yeni sürüm 4.6 ve sonrası modellerde (Haiku hariç); eskilerde temel sürüm.
static func native_search_type(model: String) -> String:
	if supports_effort(model) and not model.begins_with("claude-haiku"):
		return "web_search_20260209"
	return "web_search_20250305"


func chat(brain: Node, system: String, messages: Array, opts: Dictionary) -> Dictionary:
	if str(opts.get("api_key", "")).is_empty():
		return fail(Lang.t("Anthropic API anahtarı girilmemiş."), 401)
	var body := build_body(system, messages, opts)
	var res := {}
	# Sunucu tarafı araç (web araması) uzun sürerse cevap "pause_turn" ile yarıda gelir:
	# o ana kadarki içeriği ekleyip aynı isteği sürdürürüz.
	for attempt in 3:
		res = await brain.request_json(
			HTTPClient.METHOD_POST, join_url(str(opts.base_url), "messages"),
			_headers(opts, body.has("fallbacks")), body, float(opts.get("timeout", 30)))
		if not res.ok:
			return fail(error_from_response(res), int(res.get("code", 0)))
		var data: Variant = res.get("data")
		if typeof(data) != TYPE_DICTIONARY or str(data.get("stop_reason", "")) != "pause_turn":
			break
		var msgs: Array = body.messages.duplicate()
		msgs.append({"role": "assistant", "content": data.get("content", [])})
		body["messages"] = msgs
	return parse_response(res.get("data"))


## Cevaptaki "text" bloklarını birleştirir; thinking/fallback bloklarını atlar.
static func parse_response(data: Variant) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return fail(Lang.t("Claude'dan beklenmeyen cevap geldi."))
	var stop := str(data.get("stop_reason", ""))
	if stop == "refusal":
		return fail(Lang.t("Bu isteğe cevap veremem (güvenlik reddi)."), 200)
	var text := ""
	var calls: Array = []
	for block in data.get("content", []):
		if typeof(block) != TYPE_DICTIONARY:
			continue
		if block.get("type") == "text":
			text += str(block.get("text", ""))
		elif block.get("type") == "tool_use":
			var input: Variant = block.get("input", {})
			calls.append({"id": str(block.get("id", "")), "name": str(block.get("name", "")),
				"args": input if typeof(input) == TYPE_DICTIONARY else {}})
	if not calls.is_empty() and stop == "tool_use":
		var out := success(text)
		out["tool_calls"] = calls
		# İçerik (düşünme blokları dahil) değiştirilmeden geri gönderilmeli.
		out["assistant_message"] = {"role": "assistant", "content": data.get("content", [])}
		return out
	if text.strip_edges().is_empty():
		if stop == "max_tokens":
			return fail(Lang.t("Cevap token sınırına takıldı. Max token değerini artır."))
		return fail(Lang.t("Claude boş cevap verdi."))
	return success(text)


func list_models(brain: Node, opts: Dictionary) -> Dictionary:
	if str(opts.get("api_key", "")).is_empty():
		return {"ok": false, "models": [], "error": Lang.t("Önce API anahtarını gir.")}
	var res: Dictionary = await brain.request_json(
		HTTPClient.METHOD_GET, join_url(str(opts.base_url), "models?limit=100"), _headers(opts), null, 15.0)
	if not res.ok:
		return {"ok": false, "models": [], "error": error_from_response(res)}
	var models: Array[String] = []
	var data: Variant = res.get("data")
	if typeof(data) == TYPE_DICTIONARY:
		for m in data.get("data", []):
			if typeof(m) == TYPE_DICTIONARY and m.has("id"):
				models.append(str(m.id))
	return {"ok": true, "models": models, "error": ""}

class_name BaseProvider
extends RefCounted
## Tüm sağlayıcıların ortak arayüzü.
##
## opts: { base_url, api_key, model, max_tokens, timeout, command, preset_id }
## chat() dönüşü:        { ok: bool, text: String, error: String, code: int }
##                        araç çağrısı varsa ayrıca: tool_calls: [{id, name, args}], assistant_message
## opts.tools verilirse (PetTools.DEFINITIONS) model araç çağırabilir; Brain aracı çalıştırır,
## sonucu tool_result_messages() ile sohbete ekler ve chat()'i tekrar çağırır.
## list_models() dönüşü: { ok: bool, models: Array[String], error: String }
##
## HTTP istekleri Brain autoload'unun request_json() yardımcısıyla yapılır
## (HTTPRequest düğümünün sahnede olması gerekiyor).


func chat(_brain: Node, _system: String, _messages: Array, _opts: Dictionary) -> Dictionary:
	return fail(Lang.t("Bu sağlayıcı sohbet desteklemiyor."))


func list_models(_brain: Node, _opts: Dictionary) -> Dictionary:
	return {"ok": false, "models": [], "error": Lang.t("Bu sağlayıcı model listesi vermiyor.")}


## Bu sağlayıcı araç çağırmayı (tool calling) destekliyor mu?
func supports_tools() -> bool:
	return false


## Metin + JPEG görüntüden (base64) kullanıcı mesajı içeriği. Görüntü desteklenmiyorsa null.
func image_content(_text: String, _jpeg_base64: String) -> Variant:
	return null


## Araç sonuçlarını sağlayıcının mesaj biçimine çevirir (sohbete eklenecek mesajlar).
func tool_result_messages(_calls: Array, _results: Array) -> Array:
	return []


static func fail(message: String, code := 0) -> Dictionary:
	return {"ok": false, "text": "", "error": message, "code": code}


static func success(text: String) -> Dictionary:
	return {"ok": true, "text": text, "error": "", "code": 200}


static func join_url(base: String, path: String) -> String:
	return base.strip_edges().trim_suffix("/") + "/" + path.trim_prefix("/")


## Sağlayıcının döndürdüğü hata gövdesinden okunabilir bir mesaj çıkarır.
static func error_from_response(res: Dictionary) -> String:
	var data: Variant = res.get("data")
	if typeof(data) == TYPE_DICTIONARY:
		var err: Variant = data.get("error")
		if typeof(err) == TYPE_DICTIONARY and err.has("message"):
			return str(err.message)
		if typeof(err) == TYPE_STRING:
			return err
		if data.has("message"):
			return str(data.message)
	var text := str(res.get("text", "")).strip_edges()
	return text.left(200) if not text.is_empty() else str(res.get("error", Lang.t("Bilinmeyen hata")))

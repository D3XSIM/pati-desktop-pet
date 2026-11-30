extends Node
## Pati'nin "beyni" (autoload: Brain).
##
## Bilgisayarı yormamak için:
## - Hiçbir modeli kendisi yüklemez; kullanıcının açtığı sunucuya ya da buluta bağlanır.
## - Yalnızca sohbette ya da (açıksa) seyrek olaylarda çağrılır.
## - Aynı anda tek istek çalışır.

signal thinking_started
signal reply_ready(reply: String, action: String, mood: int)
signal failed(message: String)

const SPONTANEOUS_COOLDOWN_SECONDS := 15.0 * 60.0

var busy := false
var memory := PetMemory.new()
var pack: Dictionary = {}

var _last_spontaneous := -INF
var _orphan_threads: Array[Thread] = []
var _providers := {
	"none": NoneProvider.new(),
	"openai": OpenAICompatProvider.new(),
	"anthropic": AnthropicProvider.new(),
	"command": CommandProvider.new(),
}


func _ready() -> void:
	memory.load_memory()


func _process(_delta: float) -> void:
	# Zaman aşımına uğramış komut thread'lerini bitince temizle.
	for t in _orphan_threads.duplicate():
		if not t.is_alive():
			t.wait_to_finish()
			_orphan_threads.erase(t)


func set_pack(new_pack: Dictionary) -> void:
	pack = new_pack


func preset() -> Dictionary:
	return ProviderPresets.get_preset(str(Settings.ai("preset")))


func is_enabled() -> bool:
	return preset().kind != "none"


func is_cloud() -> bool:
	return bool(preset().get("cloud", false))


func describe() -> String:
	var p := preset()
	if p.kind == "none":
		return "Yapay zekâ kapalı"
	var model := str(build_opts().get("model", ""))
	return "%s%s" % [p.name, (" · " + model) if not model.is_empty() else ""]


func build_opts() -> Dictionary:
	var p := preset()
	var url := str(Settings.ai("base_url")).strip_edges()
	if url.is_empty():
		url = str(p.get("url", ""))
	var model := str(Settings.ai("model")).strip_edges()
	if model.is_empty():
		model = str(p.get("default_model", ""))
	return {
		"preset_id": p.id,
		"base_url": url,
		"api_key": Secrets.get_api_key(p.id) if ProviderPresets.uses_key(p) else "",
		"model": model,
		"max_tokens": int(Settings.ai("max_tokens")),
		"timeout": float(Settings.ai("timeout")),
		"command": str(Settings.ai("command")),
		"structured": bool(p.get("structured", false)),
	}


func _provider() -> BaseProvider:
	return _providers.get(preset().kind, _providers.none)


## Kullanıcının mesajına cevap üretir. Sonuç reply_ready ya da failed sinyaliyle gelir.
func ask(user_text: String) -> void:
	user_text = user_text.strip_edges()
	if user_text.is_empty():
		return
	if busy:
		failed.emit("Hâlâ düşünüyorum, biraz bekle!")
		return
	memory.remember_facts(user_text)
	if not is_enabled():
		failed.emit(_canned("no_brain", "Şu an düşünemiyorum. Ayarlardan bir model bağla."))
		return
	var result := await _complete(user_text)
	if result.is_empty():
		return
	memory.add("user", user_text)
	memory.add("assistant", result.reply)
	memory.save()
	reply_ready.emit(result.reply, result.action, result.mood)


## Bir olaya kendiliğinden yorum. Yalnızca ayarlarda açıksa ve uzun süredir
## yorum yapılmadıysa çalışır. Çalıştıysa true döner.
func react_to_event(event_type: String) -> bool:
	if not is_enabled() or busy or not bool(Settings.ai("spontaneous")):
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_spontaneous < SPONTANEOUS_COOLDOWN_SECONDS:
		return false
	_last_spontaneous = now
	var result := await _complete(Personality.event_message(event_type))
	if not result.is_empty():
		reply_ready.emit(result.reply, result.action, result.mood)
	return true


## Ayarlar ekranındaki "Bağlantıyı test et" butonu için.
func test_connection() -> Dictionary:
	if not is_enabled():
		return {"ok": false, "message": "Yapay zekâ kapalı."}
	if busy:
		return {"ok": false, "message": "Şu an başka bir istek çalışıyor."}
	busy = true
	var opts := build_opts()
	var started := Time.get_ticks_msec()
	var res: Dictionary = await _provider().chat(self, "Kısa cevap ver.", [{"role": "user", "content": "Merhaba! Tek kelimeyle selam ver."}], opts)
	busy = false
	var ms := Time.get_ticks_msec() - started
	if not res.ok:
		return {"ok": false, "message": friendly_error(res, opts)}
	var reply: String = ResponseParser.parse(res.text).reply
	return {"ok": true, "message": "Bağlandı (%.1f sn): %s" % [ms / 1000.0, reply.left(60)]}


func list_models() -> Dictionary:
	var opts := build_opts()
	var res: Dictionary = await _provider().list_models(self, opts)
	if not res.ok:
		res.error = Secrets.redact(str(res.error), str(opts.api_key))
	return res


func clear_memory() -> void:
	memory.clear()


func _complete(user_text: String) -> Dictionary:
	busy = true
	thinking_started.emit()
	var opts := build_opts()
	var system := Personality.build_system_prompt(pack, SaveManager.stats, memory.facts)
	var messages: Array = memory.history_for_prompt()
	messages.append({"role": "user", "content": user_text})
	var res: Dictionary = await _provider().chat(self, system, messages, opts)
	busy = false
	if not res.ok:
		failed.emit(friendly_error(res, opts))
		return {}
	var parsed := ResponseParser.parse(res.text)
	if parsed.reply.is_empty():
		# Model anlamlı bir cümle kuramadıysa, seçtiği ruh hâline uyan hazır bir cümle söyle.
		var canned := _canned(canned_category(parsed.action, parsed.mood), "")
		if canned.is_empty():
			failed.emit("Model anlaşılır bir cevap vermedi.")
			return {}
		parsed.reply = canned
	return parsed


## Hata kodlarını kullanıcı dostu Türkçe mesajlara çevirir. Anahtar asla görünmez.
func friendly_error(res: Dictionary, opts: Dictionary) -> String:
	var code := int(res.get("code", 0))
	var detail := Secrets.redact(str(res.get("error", "")), str(opts.get("api_key", "")))
	var msg: String
	match code:
		401, 403:
			msg = "API anahtarı hatalı ya da eksik."
		404:
			msg = "Adres ya da model bulunamadı."
		429:
			msg = "Çok fazla istek ya da kota doldu, biraz sonra dene."
		0:
			if preset().kind == "openai" and not is_cloud():
				msg = "Modele ulaşılamadı. Yerel sunucu (ör. LM Studio) açık mı?"
			else:
				msg = detail
		_:
			msg = "Sunucu hatası (%d)." % code if code >= 500 else detail
	if code != 0 and not detail.is_empty() and detail != msg:
		msg += " (" + detail.left(120) + ")"
	return msg


static func canned_category(action: String, mood: int) -> String:
	if action == "sleep":
		return "sleepy"
	if mood < 0 or action == "sad":
		return "sad"
	if mood > 0 or action in ["happy", "dance", "jump"]:
		return "happy"
	return "poke"


func _canned(category: String, fallback: String) -> String:
	var list: Array = pack.get("phrases", {}).get(category, [])
	return str(list.pick_random()) if not list.is_empty() else fallback


func keep_thread(t: Thread) -> void:
	_orphan_threads.append(t)


## HTTP isteği yapar ve JSON cevabı döndürür:
## { ok, code, data (çözülmüş JSON ya da null), text, error }
func request_json(method: int, url: String, headers: PackedStringArray, body: Variant, timeout: float) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = timeout
	http.use_threads = true
	add_child(http)
	var payload := "" if body == null else JSON.stringify(body)
	var err := http.request(url, headers, method, payload)
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": 0, "data": null, "text": "", "error": "İstek başlatılamadı (%s). Adresi kontrol et." % error_string(err)}
	var out: Array = await http.request_completed
	http.queue_free()
	var result: int = out[0]
	var code: int = out[1]
	var raw: PackedByteArray = out[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": 0, "data": null, "text": "", "error": _result_text(result)}
	var text := raw.get_string_from_utf8()
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return {"ok": code >= 200 and code < 300, "code": code, "data": data, "text": text, "error": ""}


static func _result_text(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Sunucuya bağlanılamadı."
		HTTPRequest.RESULT_TIMEOUT:
			return "Zaman aşımı: model çok uzun düşündü."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Güvenli bağlantı (TLS) kurulamadı."
		_:
			return "Bağlantı hatası (%d)." % result

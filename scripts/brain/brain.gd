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
signal reminder_due(message: String)
signal tool_used(name: String, summary: String)
signal email_draft(to: String, subject: String, body: String)
signal email_new(from: String, subject: String)
signal task_due(task: Dictionary)
signal calendar_soon(text: String)
## Ajan bilgisayarda bir şeyi değiştirmeden önce kullanıcıya sorar (ör. dosya taşıma).
## Arayüz pencereyi gösterir, cevabı confirm_answer() ile verir.
signal confirm_requested(question: String, details: PackedStringArray)
signal _confirm_done(ok: bool)

const SPONTANEOUS_COOLDOWN_SECONDS := 15.0 * 60.0

var busy := false
## Ekranda ne yapıldığının kısa açıklaması (ActivityReactor yazar): "Kullanıcı şu an müzik dinliyor."
## Pencere başlığı ya da uygulama adı içermez.
var activity_hint := ""
var memory := PetMemory.new()
var reminders := Reminders.new()
var tasks := TaskScheduler.new()
var pack: Dictionary = {}
## Testler için: -1 = kullanıcıya sor, 0 = hep "hayır", 1 = hep "evet".
var auto_confirm := -1
const CONFIRM_TIMEOUT := 180.0
var _confirm_waiting := false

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
	reminders.load_file()
	tasks.load_file()


var _reminder_tick := 0.0
var _mail_tick := 30.0          # ilk kontrol açılıştan 30 sn sonra
var _mail_seen := {}            # haber verilmiş postalar (uid)
var _mail_baseline := false
var _mail_checking := false
var _cal_tick := 20.0
var _cal_occ: Array = []
var _cal_told := {}
var _screen_image := ""        # bir sonraki istekte modele gösterilecek ekran görüntüsü


func _process(delta: float) -> void:
	_reminder_tick += delta
	if _reminder_tick >= 1.0:
		_reminder_tick = 0.0
		for r in reminders.pop_due():
			reminder_due.emit(str(r.message))
		for t in tasks.pop_due():
			task_due.emit(t)
	_cal_tick -= delta
	if _cal_tick <= 0.0:
		_cal_tick = 60.0
		_check_calendar()
	if bool(Settings.get_value("email", "notify")):
		_mail_tick -= delta
		if _mail_tick <= 0.0:
			_mail_tick = 600.0
			_check_new_mail()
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
		return Lang.t("Yapay zekâ kapalı")
	var model := str(build_opts().get("model", ""))
	return "%s%s" % [Lang.t(str(p.name)), (" · " + model) if not model.is_empty() else ""]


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
func ask(user_text: String, from_task := false) -> void:
	user_text = user_text.strip_edges()
	if user_text.is_empty():
		return
	if busy:
		failed.emit(Lang.t("Hâlâ düşünüyorum, biraz bekle!"))
		return
	if from_task:
		# Zamanlanmış görev ("her sabah günün sözünü söyle"): kullanıcı söylemiş gibi hafızaya yazılmaz.
		var r := await _complete(user_text)
		if not r.is_empty():
			reply_ready.emit(r.reply, r.action, r.mood)
		return
	memory.remember_facts(user_text)
	var feel := Emotion.detect(user_text)
	if wants_screen_look(user_text) and bool(Settings.ai("screen_look")):
		if not is_enabled() or _provider().image_content("", "") == null:
			var why := Lang.t("Ekranına bakabilmem için görüntü anlayabilen bir yapay zekâ modeli bağlamalısın.")
			if not activity_hint.is_empty():
				var doing := activity_hint.trim_prefix("Kullanıcı şu an ").trim_suffix(".")  # i18n-skip
				why += Lang.t(" Ama galiba %s!") % Lang.t(doing)
			_remember(user_text, why, feel)
			reply_ready.emit(why, "surprised", 0)
			return
		_screen_image = capture_screen_jpeg()
	# Ajan istekleri (program aç, not yaz, klasör düzenle…): yerel küçük modeller araç çağıramadığı
	# için önce Pati kendisi dener; anlayamazsa model devreye girer. Bulut modelleri araçları kendisi çağırır.
	if AgentTools.enabled() and AgentTools.is_agent_request(user_text) and _screen_image.is_empty() \
			and (not is_enabled() or not is_cloud()):
		busy = true
		thinking_started.emit()
		var done: String = await AgentTools.quick_agent(self, user_text)
		busy = false
		if not done.is_empty():
			_remember(user_text, done, feel)
			reply_ready.emit(done, "happy", 0)
			return
	# Model araç kullanamıyorsa (kapalı ya da terminal modu) basit istekleri Pati kendisi yapar:
	# saat, "10 dakika sonra ... hatırlat", hesap.
	if tools_enabled() and (not is_enabled() or not _provider().supports_tools()):
		var quick := _task_fallback(user_text)
		if quick.is_empty():
			quick = PetTools.quick_answer(self, user_text)
		if quick.is_empty():
			busy = true
			quick = await _net_fallback(user_text)
			if quick.is_empty():
				quick = await _email_fallback(user_text)
			busy = false
		if quick.is_empty() and not is_enabled() and WebSearch.local_enabled() and WebSearch.is_explicit(user_text):
			busy = true
			thinking_started.emit()
			var found: Dictionary = await WebSearch.search(self, WebSearch.clean_query(user_text))
			busy = false
			tool_used.emit("web_search", WebSearch.summary(found))
			quick = _search_reply(found)
		if not quick.is_empty():
			_remember(user_text, quick, feel)
			reply_ready.emit(quick, "happy", 0)
			return
	if not is_enabled():
		# Model yokken bile mesajın duygusuna uygun tepki ver.
		if feel.emotion != Emotion.NEUTRAL:
			var line := Emotion.line(feel.emotion)
			_remember(user_text, line, feel)
			reply_ready.emit(line, feel.action, feel.mood)
		else:
			failed.emit(_canned("no_brain", Lang.t("Şu an düşünemiyorum. Ayarlardan bir model bağla.")))
		return
	var result := await _complete(user_text, feel)
	if result.is_empty():
		return
	_remember(user_text, result.reply, feel)
	reply_ready.emit(result.reply, result.action, result.mood)


const LOOK_PATTERN := "(?i)(ekran\\p{L}*\\s+(bir\\s+)?(bak|g[öo]r|incele|oku)|ekranda\\s+ne|ne\\s+g[öo]r[üu]yorsun|[şŞsS]una\\s+bak|buna\\s+bak|look at (my )?screen|what'?s on (my )?screen)"
const MAX_IMAGE_WIDTH := 1280
const DESCRIBE_SCREEN := "Bu bir bilgisayar ekranının görüntüsü. Hangi programlar, siteler ya da pencereler açık, başlıklarda ne yazıyor, ekranda genel olarak ne var? 2-3 cümleyle Türkçe, somut olarak anlat."


## "Ekranıma bak" gibi bir istek mi?
static func wants_screen_look(text: String) -> bool:
	return RegEx.create_from_string(LOOK_PATTERN).search(text) != null


## Ekranın görüntüsünü alır, küçültür ve JPEG (base64) olarak verir. Alınamazsa "".
static func capture_screen_jpeg() -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	var img := DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
	if img == null or img.is_empty():
		return ""
	if img.get_width() > MAX_IMAGE_WIDTH:
		var h := int(round(float(img.get_height()) * MAX_IMAGE_WIDTH / img.get_width()))
		img.resize(MAX_IMAGE_WIDTH, h, Image.INTERPOLATE_BILINEAR)
	img.convert(Image.FORMAT_RGB8)
	return Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.72))


## Kullanıcıya bir şeyi onaylatır (ajan dosya taşımadan önce vb.). Cevap gelmezse (3 dk) "hayır".
func request_confirm(question: String, details: PackedStringArray) -> bool:
	if auto_confirm >= 0:
		return auto_confirm == 1
	if _confirm_waiting:
		return false
	_confirm_waiting = true
	var timer := get_tree().create_timer(CONFIRM_TIMEOUT)
	timer.timeout.connect(func() -> void: if _confirm_waiting: confirm_answer(false))
	confirm_requested.emit(question, details)
	var ok: bool = await _confirm_done
	return ok


func confirm_answer(ok: bool) -> void:
	if not _confirm_waiting:
		return
	_confirm_waiting = false
	_confirm_done.emit(ok)


## Bekletici (ağ gibi) bir işi ayrı thread'de çalıştırır; Pati donmaz. Sonucu döndürür.
func run_blocking(job: Callable) -> Variant:
	var t := Thread.new()
	t.start(job)
	while t.is_alive():
		await get_tree().process_frame
	return t.wait_to_finish()


## Yeni e-posta var mı? İlk kontrolde mevcut postalar yalnızca not edilir; sonra gelen her yeni
## posta için bir kez email_new yayılır.
func _check_new_mail() -> void:
	var client := EmailClient.from_settings()
	if _mail_checking or not client.is_configured():
		return
	_mail_checking = true
	var r: Dictionary = await run_blocking(client.check_unread.bind(5))
	_mail_checking = false
	if not r.ok:
		return
	for m in r.mails:
		var uid := int(m.uid)
		if _mail_seen.has(uid):
			continue
		_mail_seen[uid] = true
		if _mail_baseline:
			email_new.emit(str(m.from), str(m.subject))
	_mail_baseline = true


## Takvim: 15 dakikada bir yaklaşan etkinlikleri alır; başlamasına 10 dakika kala bir kez söyler.
var _cal_fetched := 0


func _check_calendar() -> void:
	var url := Secrets.get_api_key("calendar")
	if url.is_empty() or not bool(Settings.g("calendar_notify")):
		return
	var now := int(Time.get_unix_time_from_system())
	if now - _cal_fetched >= 15 * 60:
		_cal_fetched = now
		var r: Dictionary = await CalendarIcs.get_upcoming(self, url, 2)
		if r.ok:
			_cal_occ = r.occurrences
	for o in _cal_occ:
		var start := int(o.start)
		if bool(o.get("all_day", false)) or start - now > 10 * 60 or start - now < -60:
			continue
		var key := "%s@%d" % [o.summary, start]
		if _cal_told.has(key):
			continue
		_cal_told[key] = true
		var mins := maxi(0, (start - now + 30) / 60)
		var where := " (%s)" % o.location if not str(o.get("location", "")).is_empty() else ""
		calendar_soon.emit((Lang.t("%d dakika sonra: %s%s!") % [mins, o.summary, where]) if mins > 0 else Lang.t("Şimdi: %s%s!") % [o.summary, where])


## Hava durumu ve takvim istekleri modelsiz yapılır (model kapalıysa ya da aracı çağırmadıysa).
func _net_fallback(user_text: String) -> String:
	if PetTools.is_weather_request(user_text) and not TaskParser.is_task_request(user_text):
		var w: Dictionary = await PetTools.weather(self, PetTools.city_for(self, user_text))
		tool_used.emit("get_weather", str(w.summary))
		return str(w.summary)
	if PetTools.is_calendar_request(user_text) and not TaskParser.is_task_request(user_text):
		var days := 1 if RegEx.create_from_string("(?i)bug[üu]n").search(user_text) and not "yar" in user_text.to_lower() else 2
		var c: Dictionary = await PetTools.calendar(self, days)
		tool_used.emit("get_calendar", str(c.summary))
		return str(c.summary)
	return ""


## E-posta isteği modelsiz yapılır (model kapalıysa ya da aracı çağırmadıysa).
## Dönüş: söylenecek cevap ("" = e-posta isteği değil).
## "Her gün 9'da maillerimi kontrol et" gibi tekrar eden görev isteğini modelsiz kurar.
## Dönüş: söylenecek cevap ("" = görev isteği değil).
func _task_fallback(user_text: String) -> String:
	var p := TaskParser.parse(user_text)
	if p.is_empty():
		return ""
	var out := PetTools.task_result(tasks.add(p.action, p.params, p.schedule))
	tool_used.emit("create_task", str(out._summary))
	return str(out._summary)


## Kullanıcının isteğine göre e-posta metni yazdırır: {subject, body}. Model yoksa boş.
func compose_email(request: String) -> Dictionary:
	if not is_enabled():
		return {"subject": "", "body": ""}
	var o := build_opts()
	o["structured"] = false
	o["max_tokens"] = maxi(int(o.get("max_tokens", 120)), 400)
	var prompt := "Kullanıcının isteğine göre kısa, kibar bir e-posta yazarsın. İlk satır 'Konu: ...' olsun, sonra boş bir satır, sonra e-postanın metni. Yalnızca e-postayı yaz, başka açıklama ekleme."  # i18n-skip
	if Lang.is_en():
		prompt = "You write a short, polite email based on the user's request. The first line is 'Subject: ...', then an empty line, then the body of the email. Write only the email in English, with no other explanation."
	var r: Dictionary = await _provider().chat(self, prompt, [{"role": "user", "content": request}], o)
	if not r.ok:
		return {"subject": "", "body": ""}
	var text := ResponseParser.clean(str(r.text))
	var subject := ""
	var m := RegEx.create_from_string("(?im)^\\s*\\**(?:konu|subject)\\**\\s*:\\s*(.+)$").search(text)
	if m:
		subject = m.get_string(1).strip_edges()
		text = text.substr(m.get_end())
	return {"subject": subject, "body": text.strip_edges()}


func _email_fallback(user_text: String) -> String:
	if not PetTools.is_email_request(user_text):
		return ""
	if RegEx.create_from_string(PetTools.EMAIL_SEND_PATTERN).search(user_text):
		var addr := RegEx.create_from_string("[^@\\s<>,;\"]+@[^@\\s<>,;\"]+\\.[A-Za-z]{2,}").search(user_text)
		# Model aracı çağırmadı: metni ayrıca, sade bir istekle yazdır.
		var mail: Dictionary = await compose_email(user_text)
		var subject := str(mail.subject)
		var body := str(mail.body)
		email_draft.emit(addr.get_string() if addr else "", subject, body)
		return Lang.t("Taslağı hazırladım! Kontrol et, beğenirsen Gönder'e bas.") if not body.is_empty() else Lang.t("Taslak penceresini açtım. Yazıp kontrol et, sonra Gönder'e bas!")
	if RegEx.create_from_string(PetTools.EMAIL_CHECK_PATTERN).search(user_text):
		var c: Dictionary = await PetTools.check_email(self)
		tool_used.emit("check_email", str(c.summary))
		return str(c.summary)
	return ""


func tools_enabled() -> bool:
	return bool(Settings.ai("tools"))


## Model yokken arama sonucundan kısa bir cevap: ilk sonucun ilk cümlesi.
static func _search_reply(found: Dictionary) -> String:
	if not found.get("ok", false):
		return str(found.get("error", Lang.t("Arama yapılamadı.")))
	var items: Array = found.get("sonuclar", [])
	if items.is_empty():
		return Lang.t("İnternette bununla ilgili bir şey bulamadım.")
	var first: Dictionary = items[0]
	var text := str(first.ozet)
	var m := RegEx.create_from_string("^(.{40,220}?[.!?])\\s").search(text + " ")
	if m:
		text = m.get_string(1)
	return Lang.t("Buldum! %s: %s") % [first.baslik, text]


## Konuşmayı hafızaya yazar; mesaj hatırlamaya değerse not olarak da saklar.
func _remember(user_text: String, reply: String, feel: Dictionary) -> void:
	memory.add("user", user_text)
	memory.add("assistant", reply)
	memory.remember_note(user_text, feel)
	memory.save()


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
		return {"ok": false, "message": Lang.t("Yapay zekâ kapalı.")}
	if busy:
		return {"ok": false, "message": Lang.t("Şu an başka bir istek çalışıyor.")}
	busy = true
	var opts := build_opts()
	var started := Time.get_ticks_msec()
	var hello: Array = ["Kısa cevap ver.", "Merhaba! Tek kelimeyle selam ver."]  # i18n-skip
	if Lang.is_en():
		hello = ["Answer briefly.", "Hello! Say hi in one word."]
	var res: Dictionary = await _provider().chat(self, str(hello[0]), [{"role": "user", "content": str(hello[1])}], opts)
	busy = false
	var ms := Time.get_ticks_msec() - started
	if not res.ok:
		return {"ok": false, "message": friendly_error(res, opts)}
	var reply: String = ResponseParser.parse(res.text).reply
	return {"ok": true, "message": Lang.t("Bağlandı (%.1f sn): %s") % [ms / 1000.0, reply.left(60)]}


func list_models() -> Dictionary:
	var opts := build_opts()
	var res: Dictionary = await _provider().list_models(self, opts)
	if not res.ok:
		res.error = Secrets.redact(str(res.error), str(opts.api_key))
	return res


func clear_memory() -> void:
	memory.clear()


func _complete(user_text: String, feel := Emotion.make(Emotion.NEUTRAL, 0)) -> Dictionary:
	busy = true
	thinking_started.emit()
	var opts := build_opts()
	var system := Personality.build_system_prompt(pack, SaveManager.stats, memory.facts) + Emotion.prompt_hint(feel)
	if not activity_hint.is_empty():
		system += "\n" + activity_hint
	# Hafıza, son mesajın hemen önüne konur: küçük modeller uzun sistem prompt'unun sonunu
	# kolayca "unutuyor", kullanıcının mesajının yanındaki bilgiye ise dikkat ediyor.
	var context := memory.build_context(user_text)
	var follow := memory.follow_up()
	var messages: Array = memory.history_for_prompt()
	var content := user_text if context.is_empty() else "%s\n\nKullanıcının yeni mesajı: %s" % [context.strip_edges(), user_text]  # i18n-skip
	var image := _screen_image
	_screen_image = ""
	if not image.is_empty():
		# İki adım: 1) model görüntüyü kişiliksiz, sade bir dille tarif eder (kişilik istemi
		# açıkken küçük modeller ayrıntıyı bırakıp "top oynayalım" diyor); 2) Pati bu tarifi
		# kendi tarzıyla yorumlar. Tarif yalnızca bu istekte kullanılır, hafızaya yazılmaz.
		var look_opts := opts.duplicate()
		look_opts["max_tokens"] = maxi(int(opts.get("max_tokens", 120)), 220)
		look_opts["structured"] = false
		var ask_look := DESCRIBE_SCREEN + "\nKullanıcının isteği: \"%s\". Bu istekle ilgili yazıları (hata mesajı, soru, başlık, kod) ekranda gördüğün gibi aynen yaz." % user_text  # i18n-skip
		var described: Dictionary = await _provider().chat(self, "Ekran görüntülerini kısa ve doğru tarif edersin.",  # i18n-skip
			[{"role": "user", "content": _provider().image_content(ask_look, image)}], look_opts)
		if not described.ok:
			return await _after_reply(described, opts, user_text, feel, follow, true)
		content += "\n\n(Kullanıcının ekranında şunlar var: %s)\nKullanıcının isteğine göre cevap ver: bir şey soruyorsa ya da bir hatayı çözmek istiyorsa ekrandakine bakarak somut olarak yardım et (gerekirse araçları kullan); yalnızca bakmanı istiyorsa ne gördüğünü 1-2 cümleyle sevimli bir dille söyle. Tarifte olmayanı uydurma. Ekrana tıklayamazsın." % str(described.text).strip_edges().left(1200)  # i18n-skip
		messages.append({"role": "user", "content": content})
		var seen: Dictionary = await _chat_with_tools(system, messages, opts, user_text)
		return await _after_reply(seen, opts, user_text, feel, follow, false)
	messages.append({"role": "user", "content": content})
	var res := await _chat_with_tools(system, messages, opts, user_text)
	return await _after_reply(res, opts, user_text, feel, follow, false)


func _after_reply(res: Dictionary, opts: Dictionary, user_text: String, feel: Dictionary, follow: String, with_image: bool) -> Dictionary:
	busy = false
	if not res.ok:
		var code := int(res.get("code", 0))
		if with_image and code >= 400 and code < 500:
			failed.emit(Lang.t("Bu model ekran görüntüsünü göremiyor. Görüntü anlayabilen bir model seç (ör. LM Studio'da Qwen2.5-VL ya da Gemma 3, bulutta Claude veya GPT)."))
		else:
			failed.emit(friendly_error(res, opts))
		return {}
	var parsed := Emotion.blend(ResponseParser.parse(res.text), feel)
	if parsed.reply.is_empty() and not str(res.get("tool_summary", "")).is_empty():
		parsed.reply = str(res.tool_summary)   # model araçtan sonra susarsa aracın özetini söyle
	# İnternette arandı ama model bulunanı kullanmadıysa, bulunan bilgiyi Pati kendisi söyler.
	var found: Dictionary = res.get("search_found", {})
	if found.get("ok", false) and not WebSearch.reply_uses(found, parsed.reply, WebSearch.clean_query(user_text)):
		parsed.reply = _search_reply(found)
		parsed.action = "happy"
	if found.get("ok", false) and not WebSearch.has_results(found) and not WebSearch.is_hedged(parsed.reply):
		parsed.reply = (Lang.t("İnternette bununla ilgili bir şey bulamadım.") + " " + Lang.t("Tahminim:") + " " + parsed.reply).strip_edges() \
			if not parsed.reply.is_empty() else Lang.t("İnternette bununla ilgili bir şey bulamadım.")
	# Model araç gerektiren bir isteği aracı çağırmadan cevapladıysa (küçük modeller saati ya da
	# hesabı uydurabiliyor) Pati işi kendisi yapar; modelin cevabı yanlışsa onunkini söyler.
	var task_done := ""
	if bool(res.get("tools_offered", false)) and not bool(res.get("tools_used", false)):
		task_done = _task_fallback(user_text)
		if not task_done.is_empty():
			parsed.reply = task_done
	if task_done.is_empty() and bool(res.get("tools_offered", false)) and not bool(res.get("tools_used", false)):
		var opened: String = await AgentTools.quick_agent(self, user_text)
		if not opened.is_empty():
			parsed.reply = opened
			parsed.action = "happy"
			task_done = opened
	if task_done.is_empty() and bool(res.get("tools_offered", false)) and not bool(res.get("tools_used", false)):
		var q := PetTools.quick(self, user_text)
		if not str(q.text).is_empty() and not PetTools.reply_has(parsed.reply, str(q.key)):
			parsed.reply = str(q.text)
			tool_used.emit("pati", str(q.text))
		elif str(q.text).is_empty():
			var net: String = await _net_fallback(user_text)
			if net.is_empty():
				net = await _email_fallback(user_text)
			if not net.is_empty():
				parsed.reply = net
	# Model bir ajan işini araç kullanmadan "yaptım/yapıyorum" dediyse (küçük modeller uyduruyor) dürüst ol.
	if task_done.is_empty() and not bool(res.get("tools_used", false)) and AgentTools.enabled() \
			and AgentTools.is_agent_request(user_text) and AgentTools.claims_action(parsed.reply):
		parsed.reply = Lang.t("Bunu yapamadım, biraz daha açık söyler misin? Ör: \"Spotify'ı aç\", \"Masaüstümü düzenle\", \"Alışveriş notuma süt ekle\".")
		parsed.action = "think"
	# Hatırlama sorusunda model hafızayı kullanmadıysa notlardan cevap ver.
	if PetMemory.is_recall(user_text) and not memory.mentions_memory(parsed.reply, user_text):
		var recalled := memory.recall_answer(user_text)
		if not recalled.is_empty():
			parsed.reply = recalled
			parsed.action = "happy"
	if not follow.is_empty() and not parsed.reply.is_empty():
		parsed.reply = "%s %s" % [parsed.reply, follow]
	if parsed.reply.is_empty() and feel.emotion != Emotion.NEUTRAL:
		parsed.reply = Emotion.line(feel.emotion)
	if parsed.reply.is_empty():
		# Model anlamlı bir cümle kuramadıysa, seçtiği ruh hâline uyan hazır bir cümle söyle.
		var canned := _canned(canned_category(parsed.action, parsed.mood), "")
		if canned.is_empty():
			failed.emit(Lang.t("Model anlaşılır bir cevap vermedi."))
			return {}
		parsed.reply = canned
	return parsed


const AGENT_HINT := "Araçlarla kullanıcının bilgisayarında gerçekten iş yapabilirsin: program ve site açmak, dosya bulup açmak, not yazmak, klasör düzenlemek, web sayfası okumak. Kullanıcı bir iş isteyince ilgili aracı çağır. İş birkaç adımlıysa araçları sırayla kullan (ör. web_search, sonra read_web_page, sonra write_note, sonra set_reminder). Araç sonucunda yazmayan bir şeyi yaptım deme; izin verilmediyse bunu söyle."  # i18n-skip


## Modelle konuşur; model araç çağırırsa aracı çalıştırıp sonucu geri verir (en fazla
## PetTools.MAX_ROUNDS tur). Yerel modellerde araçlar yalnızca mesaj gerektiriyorsa sunulur ve
## araç turunda JSON şeması kapatılır (şema açıkken küçük modeller hiç araç çağırmıyor);
## araç sonuçları geldikten sonraki son cevap yine şemayla istenir.
func _chat_with_tools(system: String, messages: Array, opts: Dictionary, user_text: String) -> Dictionary:
	var provider := _provider()
	# "İnternette ara" açıkça istendiyse modeli beklemeden ara; sonuçları mesajın yanına koy.
	# (Küçük modeller aracı çağırmayı sık unutuyor.)
	# Yerel (küçük) modellerde "nedir / kimdir" sorularında da önceden aranır.
	var searched := false
	var found := {}
	var wants: bool = WebSearch.is_explicit(user_text) or (not is_cloud() and WebSearch.is_hint(user_text))
	if tools_enabled() and WebSearch.local_enabled() and wants:
		found = await WebSearch.search(self, WebSearch.clean_query(user_text))
		tool_used.emit("web_search", WebSearch.summary(found))
		var last: Dictionary = messages.back()
		if WebSearch.has_results(found):
			last["content"] = "%s\n\nSoru: %s\nYukarıdaki internet bilgisini kullanarak bu soruya 1-2 cümleyle, kendi sözlerinle cevap ver. Bilgide olmayanı uydurma." % [  # i18n-skip
				WebSearch.as_context(found, 1 if not is_cloud() else WebSearch.MAX_RESULTS), user_text]
		else:
			last["content"] = "(İnternette bu soruyla ilgili bir şey bulunamadı.)\nSoru: %s\nKesin bilgin yoksa bulamadığını söyle. Bir tahminde bulunacaksan bunun tahmin olduğunu açıkça belirt; uydurma bilgiyi kesinmiş gibi söyleme." % user_text  # i18n-skip
		searched = true
	var native_search: bool = WebSearch.backend() == "claude" and preset().kind == "anthropic" and tools_enabled()
	var offer := tools_enabled() and provider.supports_tools() and (is_cloud() or PetTools.needs_tools(user_text))
	if not offer:
		var plain: Dictionary = await provider.chat(self, system, messages, opts)
		if searched:
			plain["search_found"] = found
		return plain
	var structured := bool(opts.get("structured", false))
	var round_opts := opts.duplicate()
	round_opts["tools"] = PetTools.definitions(not searched, "" if is_cloud() else user_text)
	var agent := PetTools.has_agent_tools(round_opts.tools)
	var max_rounds := PetTools.AGENT_ROUNDS if agent else PetTools.MAX_ROUNDS
	if agent:
		system += "\n" + AGENT_HINT
	round_opts["web_search_native"] = native_search
	if not is_cloud():
		round_opts["structured"] = false
	var summaries: Array[String] = []
	var used := false
	var res := {}
	for round in max_rounds + 1:
		res = await provider.chat(self, system, messages, round_opts)
		var calls: Array = res.get("tool_calls", [])
		if not res.ok or calls.is_empty():
			break
		if round == max_rounds:
			break   # model durmadan araç çağırıyor: elimizdekiyle yetin
		messages.append(res.assistant_message)
		used = true
		var results: Array = []
		var offered: Array = (round_opts.tools as Array).map(func(d: Dictionary) -> String: return d.name)
		for call in calls:
			if not str(call.name) in offered:   # modele sunulmamış bir araç: çalıştırma
				results.append("Bu araç şu an kullanılamıyor.")  # i18n-skip
				continue
			var out: Dictionary = await PetTools.execute_async(self, str(call.name), call.args)
			results.append(out.content)
			if not str(out.summary).is_empty():
				summaries.append(str(out.summary))
			tool_used.emit(str(call.name), str(out.summary))
		messages.append_array(provider.tool_result_messages(calls, results))
		round_opts["structured"] = structured   # son cevap JSON olsun
	if res.ok:
		res["tool_summary"] = " ".join(summaries)
		res["tools_offered"] = true
		res["tools_used"] = used or searched
		if searched:
			res["search_found"] = found
	elif not summaries.is_empty() and int(res.get("code", 0)) != 0:
		# Araç çalıştı ama son cevap alınamadı: yine de sonucu söyle.
		res = BaseProvider.success("")
		res["tool_summary"] = " ".join(summaries)
	return res


## Hata kodlarını kullanıcı dostu Türkçe mesajlara çevirir. Anahtar asla görünmez.
func friendly_error(res: Dictionary, opts: Dictionary) -> String:
	var code := int(res.get("code", 0))
	var detail := Secrets.redact(str(res.get("error", "")), str(opts.get("api_key", "")))
	var msg: String
	match code:
		401, 403:
			msg = Lang.t("API anahtarı hatalı ya da eksik.")
		404:
			msg = Lang.t("Adres ya da model bulunamadı.")
		429:
			msg = Lang.t("Çok fazla istek ya da kota doldu, biraz sonra dene.")
		0:
			# "Ulaşılamadı" yalnızca gerçekten bağlanılamadıysa; diğer durumlarda asıl sebebi göster.
			var unreachable := detail.is_empty() or "bağlanılamadı" in detail or detail.begins_with("Could not connect")  # i18n-skip
			if unreachable and preset().kind == "openai" and not is_cloud():
				msg = Lang.t("Modele ulaşılamadı. Yerel sunucu (ör. LM Studio) açık mı?")
			else:
				msg = detail
		_:
			msg = Lang.t("Sunucu hatası (%d).") % code if code >= 500 else detail
	if code != 0 and not detail.is_empty() and detail != msg:
		msg += " (" + detail.left(120) + ")"
	return msg


static func canned_category(action: String, mood: int) -> String:
	if action in ["sleep", "sleepy"]:
		return "sleepy"
	if mood < 0 or action == "sad":
		return "sad"
	if mood > 0 or action in ["happy", "dance", "jump", "love"]:
		return "happy"
	return "poke"


func _canned(category: String, fallback: String) -> String:
	var phrases: Dictionary = Lang.pack_value(pack, "phrases", {})
	var list: Array = phrases.get(category, [])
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
		return {"ok": false, "code": 0, "data": null, "text": "", "error": Lang.t("İstek başlatılamadı (%s). Adresi kontrol et.") % error_string(err)}
	var out: Array = await http.request_completed
	http.queue_free()
	var result: int = out[0]
	var code: int = out[1]
	var raw: PackedByteArray = out[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": 0, "data": null, "text": "", "error": _result_text(result)}
	var text := raw.get_string_from_utf8()
	var head := text.strip_edges().left(1)
	var data: Variant = JSON.parse_string(text) if head == "{" or head == "[" else null
	return {"ok": code >= 200 and code < 300, "code": code, "data": data, "text": text, "error": ""}


static func _result_text(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CONNECTION_ERROR:
			return Lang.t("Sunucuya bağlanılamadı.")
		HTTPRequest.RESULT_TIMEOUT:
			return Lang.t("Zaman aşımı: model çok uzun düşündü.")
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return Lang.t("Güvenli bağlantı (TLS) kurulamadı.")
		_:
			return Lang.t("Bağlantı hatası (%d).") % result

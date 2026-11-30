class_name PetTools
extends RefCounted
## Yapay zekânın çağırabildiği araçlar (tool calling).
##
## Güvenlik: araçlar Pati'nin kendi içinde çalışır. Dosya okuma/yazma ya da komut çalıştırma YOK.
## Tek istisna web_search: açıksa yalnızca arama sorgusunu seçilen arama servisine gönderir
## (WebSearch). Hesap makinesi yalnızca sayı ve işlem işaretlerini kabul eder.
##
## Bilgisayarı yormamak için araçlar her mesajda değil, yalnızca mesaj bir araca ihtiyaç
## duyuyor gibi görünürse modele sunulur (needs_tools). Bulut modellerine her zaman sunulur.

const MAX_ROUNDS := 3

## Sağlayıcıdan bağımsız araç tanımları (JSON Schema). Sağlayıcılar kendi biçimine çevirir.
const DEFINITIONS := [
	{
		"name": "get_time",
		"description": "Şu anki yerel saati, tarihi ve haftanın gününü verir. Saat ya da tarih sorulunca kullan.",
		"parameters": {"type": "object", "properties": {}, "required": []},
	},
	{
		"name": "set_reminder",
		"description": "Kullanıcıya ileride bir şeyi hatırlatmak için hatırlatıcı kurar. 'minutes' (kaç dakika sonra) ya da 'at' (saat, ör. 17:30) ver.",
		"parameters": {
			"type": "object",
			"properties": {
				"message": {"type": "string", "description": "Hatırlatılacak şey, kısa. Ör: Su iç"},
				"minutes": {"type": "number", "description": "Kaç dakika sonra (ör. 10). 1 saat = 60."},
				"at": {"type": "string", "description": "Yerel saat, SS:DD biçiminde (ör. 17:30)"},
			},
			"required": ["message"],
		},
	},
	{
		"name": "list_reminders",
		"description": "Kurulu hatırlatıcıları listeler.",
		"parameters": {"type": "object", "properties": {}, "required": []},
	},
	{
		"name": "cancel_reminder",
		"description": "Bir hatırlatıcıyı numarasıyla iptal eder (numaralar list_reminders ile görülür).",
		"parameters": {
			"type": "object",
			"properties": {"id": {"type": "integer", "description": "Hatırlatıcı numarası"}},
			"required": ["id"],
		},
	},
	{
		"name": "calculate",
		"description": "Matematik işlemi yapar. Yalnızca sayılar ve + - * / ( ) ^ kullan. Ör: (12+8)*3",
		"parameters": {
			"type": "object",
			"properties": {"expression": {"type": "string"}},
			"required": ["expression"],
		},
	},
	{
		"name": "search_memory",
		"description": "Kullanıcının geçmişte anlattıklarında arama yapar (adı, sevdikleri, olaylar).",
		"parameters": {
			"type": "object",
			"properties": {"query": {"type": "string", "description": "Aranacak kelimeler"}},
			"required": ["query"],
		},
	},
]

const WEB_SEARCH_DEFINITION := {
	"name": "web_search",
	"description": "İnternette arama yapar. Bilmediğin, emin olmadığın ya da güncel olabilecek bilgiler (tanımlar, kişiler, yerler, haberler) için kullan. Sorguyu kısa yaz.",
	"parameters": {
		"type": "object",
		"properties": {"query": {"type": "string", "description": "Kısa arama sorgusu, ör. kara delik"}},
		"required": ["query"],
	},
}


const CHECK_EMAIL_DEFINITION := {
	"name": "check_email",
	"description": "Kullanıcının gelen kutusundaki okunmamış e-postaları (gönderen, konu, tarih) listeler. Postaları okundu yapmaz.",
	"parameters": {"type": "object", "properties": {"count": {"type": "integer", "description": "Kaç tane (en fazla 10)"}}, "required": []},
}
const DRAFT_EMAIL_DEFINITION := {
	"name": "draft_email",
	"description": "E-posta taslağı hazırlar ve kullanıcıya onay penceresinde gösterir. E-postayı KENDİN GÖNDEREMEZSİN; kullanıcı kontrol edip Gönder'e basar.",
	"parameters": {
		"type": "object",
		"properties": {
			"to": {"type": "string", "description": "Alıcı e-posta adresi (bilinmiyorsa boş bırak)"},
			"subject": {"type": "string", "description": "Konu"},
			"body": {"type": "string", "description": "E-postanın metni"},
		},
		"required": ["subject", "body"],
	},
}
const EMAIL_PATTERN := "(?i)(e-?posta|\\bmail|gelen kutu|inbox|\\bileti)"
const EMAIL_CHECK_PATTERN := "(?i)(kontrol|var m[ıi]|bak|oku|gel|listele|okunmam[ıi][şs]|check|any new)"
const EMAIL_SEND_PATTERN := "(?i)(\\bat\\b|atar m[ıi]s[ıi]n|g[öo]nder|yaz|haz[ıi]rla|send|write|taslak)"


const CREATE_TASK_DEFINITION := {
	"name": "create_task",
	"description": "Tekrar eden bir görev kurar: her gün, hafta içi, haftanın belirli günleri ya da belirli aralıklarla. Hatırlatma, e-posta kontrolü, e-posta taslağı ya da yapay zekâya bir soru olabilir.",
	"parameters": {
		"type": "object",
		"properties": {
			"action": {"type": "string", "enum": ["remind", "check_email", "draft_email", "ask"],
				"description": "remind: hatırlat, check_email: e-postaları kontrol et, draft_email: e-posta taslağı hazırla, ask: soruyu sor ve cevabı söyle"},
			"repeat": {"type": "string", "enum": ["daily", "weekdays", "weekly", "interval"]},
			"time": {"type": "string", "description": "SS:DD, ör. 09:00 (interval için gerekmez)"},
			"days": {"type": "array", "items": {"type": "string"}, "description": "weekly için günler, ör. [\"pazartesi\", \"perşembe\"]"},
			"every_minutes": {"type": "integer", "description": "interval için kaç dakikada bir (1 saat = 60)"},
			"text": {"type": "string", "description": "remind için hatırlatılacak şey; ask ve draft_email için ne istendiği"},
			"to": {"type": "string", "description": "draft_email için alıcı adresi"},
		},
		"required": ["action", "repeat"],
	},
}
const LIST_TASKS_DEFINITION := {
	"name": "list_tasks",
	"description": "Kurulu tekrar eden görevleri listeler.",
	"parameters": {"type": "object", "properties": {}, "required": []},
}
const DELETE_TASK_DEFINITION := {
	"name": "delete_task",
	"description": "Tekrar eden bir görevi numarasıyla siler (numaralar list_tasks ile görülür).",
	"parameters": {"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"]},
}
const TASK_WORDS := "(?i)(g[öo]rev|rutin|routine|task)"
const REMINDER_WORDS := "(?i)(hat[ıi]rlat|alarm|zamanlay[ıi]c[ıi]|sonra|remind|timer)"
const TIME_WORDS := "(?i)(saat|ka[çc]ta|tarih|g[üu]n|what time|date)"
const CALC_WORDS := "(?i)(hesapla|ka[çc] eder|ka[çc] yapar|art[ıi]|eksi|[çc]arp[ıi]|b[öo]l[üu]|karek[öo]k|calculate|\\d\\s*[-+*/x×÷^]\\s*\\d)"


## Modele sunulacak araçlar. text verilirse yalnızca mesajla ilgili araç grupları sunulur
## (küçük modeller çok araç görünce şaşırıyor); boşsa hepsi (bulut modelleri).
static func definitions(include_web := true, text := "") -> Array:
	var all_tools := text.strip_edges().is_empty()
	var has := func(pattern: String) -> bool: return all_tools or RegEx.create_from_string(pattern).search(text) != null
	var task: bool = all_tools or TaskParser.is_task_request(text) or has.call(TASK_WORDS)
	var out: Array = []
	for d: Dictionary in DEFINITIONS:
		var name := str(d.name)
		var keep := all_tools
		match name:
			"get_time":
				keep = keep or has.call(TIME_WORDS)
			"set_reminder", "list_reminders", "cancel_reminder":
				keep = keep or (has.call(REMINDER_WORDS) and not task)
			"calculate":
				keep = keep or has.call(CALC_WORDS)
			"search_memory":
				keep = keep or PetMemory.is_recall(text)
		if keep:
			out.append(d)
	if include_web and WebSearch.local_enabled() and (all_tools or WebSearch.is_explicit(text) or WebSearch.is_hint(text)):
		out.append(WEB_SEARCH_DEFINITION)
	if all_tools or (is_email_request(text) and not task):
		if EmailClient.from_settings().is_configured():
			out.append(CHECK_EMAIL_DEFINITION)
		out.append(DRAFT_EMAIL_DEFINITION)
	if task:
		out.append_array([CREATE_TASK_DEFINITION, LIST_TASKS_DEFINITION, DELETE_TASK_DEFINITION])
	return out


static func is_email_request(text: String) -> bool:
	return RegEx.create_from_string(EMAIL_PATTERN).search(text) != null


## Postaları kontrol eder; modele verilecek metin ve kısa özet döndürür.
static func check_email(brain: Node, count := 5) -> Dictionary:
	var client := EmailClient.from_settings()
	if not client.is_configured():
		return {"content": "E-posta ayarlanmamış. Kullanıcı Ayarlar → E-posta bölümünden adresini ve uygulama şifresini girmeli.",
			"summary": "E-posta ayarlanmamış (Ayarlar → E-posta).", "mails": [], "total": 0}
	var r: Dictionary = await brain.run_blocking(client.check_unread.bind(clampi(count, 1, 10)))
	if not r.ok:
		var e := Secrets.redact(str(r.error), client.password)
		return {"content": "E-postalar alınamadı: " + e, "summary": e, "mails": [], "total": 0}
	var mails: Array = r.mails
	if mails.is_empty():
		return {"content": "Okunmamış e-posta yok.", "summary": "Okunmamış e-postan yok.", "mails": [], "total": 0}
	var lines: Array[String] = ["Okunmamış %d e-posta var. En yenileri:" % int(r.total)]
	var short: Array[String] = []
	for i in mails.size():
		lines.append("%d) Kimden: %s — Konu: %s" % [i + 1, mails[i].from, mails[i].subject])
		short.append("%s (%s)" % [mails[i].subject, mails[i].from])
	return {"content": "\n".join(lines), "summary": "%d okunmamış e-posta: %s" % [int(r.total), "; ".join(short)],
		"mails": mails, "total": int(r.total)}


const INTENT_PATTERN := "(?i)(saat ?ka[çc]|ka[çc]ta|tarih|hangi g[üu]n|g[üu]nlerden|ay[ıi]n ka[çc]|hat[ıi]rlat|alarm|zamanlay[ıi]c[ıi]|dakika sonra|dk sonra|saat sonra|saniye sonra|hesapla|ka[çc] eder|ka[çc] yapar|art[ıi] |eksi |[çc]arp[ıi]|b[öo]l[üu]|karek[öo]k|what time|remind|timer|calculate|\\d\\s*[-+*/x×÷^]\\s*\\d)"


## Mesaj bir araca ihtiyaç duyuyor mu? (saat, hatırlatıcı, hesap, hafıza)
static func needs_tools(text: String) -> bool:
	if RegEx.create_from_string(INTENT_PATTERN).search(text) != null or PetMemory.is_recall(text):
		return true
	if is_email_request(text) or TaskParser.is_task_request(text) or RegEx.create_from_string(TASK_WORDS).search(text) != null:
		return true
	return WebSearch.local_enabled() and (WebSearch.is_explicit(text) or WebSearch.is_hint(text))


## execute()'un beklemeli (await) hâli: internette arama gibi ağ gerektiren araçlar için.
static func execute_async(brain: Node, name: String, args: Dictionary) -> Dictionary:
	if name == "web_search":
		if not WebSearch.local_enabled():
			return {"content": "İnternette arama kapalı.", "summary": ""}
		var r: Dictionary = await WebSearch.search(brain, str(args.get("query", "")))
		return {"content": WebSearch.as_context(r), "summary": WebSearch.summary(r)}
	if name == "check_email":
		var c: Dictionary = await check_email(brain, int(args.get("count", 5)))
		return {"content": c.content, "summary": c.summary}
	if name == "draft_email":
		brain.email_draft.emit(str(args.get("to", "")), str(args.get("subject", "")), str(args.get("body", "")))
		return {"content": "Taslak kullanıcıya onay penceresinde gösterildi. Kullanıcı kontrol edip Gönder'e basarsa gidecek. 'Gönderdim' deme, 'taslağı hazırladım, kontrol et' de.",
			"summary": "E-posta taslağı hazırlandı."}
	return execute(brain, name, args)


## Aracı çalıştırır. Dönüş: {content: String (modele giden JSON), summary: String (insan için)}
static func execute(brain: Node, name: String, args: Dictionary) -> Dictionary:
	var out: Dictionary
	match name:
		"get_time":
			var t := TimeInfo.now_local()
			out = {"saat": t.saat, "tarih": t.tarih, "gun": t.gun, "_summary": t.ozet}
		"set_reminder":
			out = _set_reminder(brain.reminders, args)
		"list_reminders":
			var list: Array = []
			for r in brain.reminders.items:
				list.append({"id": r.id, "zaman": Reminders.format_local(int(r.due)), "mesaj": r.message})
			out = {"hatirlaticilar": list, "_summary": "%d hatırlatıcı var." % list.size() if not list.is_empty() else "Kurulu hatırlatıcı yok."}
		"cancel_reminder":
			var ok: bool = brain.reminders.cancel(int(args.get("id", -1)))
			out = {"ok": ok, "_summary": "Hatırlatıcı iptal edildi." if ok else "Bu numarada hatırlatıcı yok."}
		"calculate":
			out = calculate(str(args.get("expression", "")))
		"search_memory":
			out = _search_memory(brain.memory, str(args.get("query", "")))
		"create_task":
			out = _create_task(brain.tasks, args)
		"list_tasks":
			var list: Array = []
			for t in brain.tasks.items:
				list.append({"id": t.id, "gorev": TaskScheduler.describe(t), "acik": t.enabled})
			out = {"gorevler": list, "_summary": "%d görev var." % list.size() if not list.is_empty() else "Kurulu görev yok."}
		"delete_task":
			var ok: bool = brain.tasks.remove(int(args.get("id", -1)))
			out = {"ok": ok, "_summary": "Görev silindi." if ok else "Bu numarada görev yok."}
		_:
			out = {"error": "Böyle bir araç yok: " + name, "_summary": ""}
	var summary := str(out.get("_summary", ""))
	out.erase("_summary")
	return {"content": JSON.stringify(out), "summary": summary}


static func _set_reminder(reminders: Reminders, args: Dictionary) -> Dictionary:
	var message := str(args.get("message", "")).strip_edges()
	var due := -1
	if args.has("at") and not str(args.at).strip_edges().is_empty():
		due = Reminders.next_local_time(str(args.at))
	elif args.has("minutes"):
		var minutes := float(args.minutes)
		if minutes > 0.0:
			due = Reminders.now() + int(round(minutes * 60.0))
	if due < 0:
		return {"ok": false, "error": "Zamanı anlayamadım: 'minutes' ya da 'at' (SS:DD) ver.", "_summary": ""}
	var res: Dictionary = reminders.add(message, due)
	if not res.ok:
		return {"ok": false, "error": res.error, "_summary": str(res.error)}
	var when := Reminders.format_local(due)
	return {"ok": true, "id": res.id, "zaman": when, "mesaj": message,
		"_summary": "Tamam, hatırlatıcı kurdum: \"%s\" (%s)." % [message, when]}


## Modelin create_task çağrısını görev olarak kaydeder.
static func _create_task(tasks: TaskScheduler, args: Dictionary) -> Dictionary:
	var action := str(args.get("action", "remind"))
	var repeat := str(args.get("repeat", "daily"))
	var schedule := {"kind": repeat}
	if repeat == "interval":
		schedule.every_minutes = maxi(int(args.get("every_minutes", 60)), TaskScheduler.MIN_INTERVAL)
	else:
		var hm := TaskScheduler.parse_time(str(args.get("time", "09:00")))
		schedule.time = "%02d:%02d" % [maxi(hm.x, 0), maxi(hm.y, 0)] if hm.x >= 0 else "09:00"
	if repeat == "weekly":
		var days: Array[int] = []
		for d in args.get("days", []):
			var key := TaskParser._norm(str(d)).strip_edges()
			if TaskParser.DAY_WORDS.has(key) and not TaskParser.DAY_WORDS[key] in days:
				days.append(TaskParser.DAY_WORDS[key])
			elif str(d).is_valid_int():
				days.append(int(d) % 7)
		schedule.days = days
	var text := str(args.get("text", "")).strip_edges()
	var params := {}
	match action:
		"remind":
			params.message = text
		"draft_email":
			params.to = str(args.get("to", ""))
			params.prompt = text
		"ask":
			params.prompt = text
	return task_result(tasks.add(action, params, schedule))


## Görev ekleme sonucunu araç çıktısına çevirir.
static func task_result(res: Dictionary) -> Dictionary:
	if not res.ok:
		return {"ok": false, "error": res.error, "_summary": str(res.error)}
	var t: Dictionary = res.task
	var first := Reminders.format_local(int(t.next_run))
	return {"ok": true, "id": t.id, "gorev": TaskScheduler.describe(t), "ilk_calisma": first,
		"_summary": "Görev kurdum: %s (ilk: %s)." % [TaskScheduler.describe(t), first]}


static func _search_memory(memory: PetMemory, query: String) -> Dictionary:
	var at := PetMemory.now()
	var found: Array = []
	for n in memory.pick_notes(query, 5):
		found.append({"ne_zaman": PetMemory.relative_time(int(n.t), at), "kullanici_dedi": n.text})
	for h in memory.search_history(query, 3):
		found.append({"ne_zaman": PetMemory.relative_time(int(h.t), at), "kullanici_dedi": h.user, "sen_dedin": h.reply})
	var facts := memory.facts.duplicate()
	return {"bilgiler": facts, "bulunanlar": found,
		"_summary": "" if not found.is_empty() or not facts.is_empty() else "Bununla ilgili bir şey hatırlamıyorum."}


## Güvenli hesap makinesi: yalnızca sayılar, + - * / ^ ( ) ve ondalık.
static func calculate(expression: String) -> Dictionary:
	var e := expression.strip_edges().replace("×", "*").replace("x", "*").replace("X", "*").replace("÷", "/").replace(",", ".")
	if e.is_empty() or e.length() > 80 or RegEx.create_from_string("^[0-9.+\\-*/^() ]+$").search(e) == null:
		return {"error": "Yalnızca sayılar ve + - * / ^ ( ) kullanılabilir.", "_summary": ""}
	e = e.replace("^", "**")
	# Tam sayı bölmesi olmasın diye sayıları ondalığa çevir: 7/2 = 3.5
	e = RegEx.create_from_string("(?<![\\d.])(\\d+)(?![\\d.])").sub(e, "$1.0", true)
	var ex := Expression.new()
	if ex.parse(e) != OK:
		return {"error": "İşlem anlaşılamadı.", "_summary": ""}
	var v: Variant = ex.execute([], null, false)
	if ex.has_execute_failed() or typeof(v) not in [TYPE_FLOAT, TYPE_INT] or is_nan(float(v)) or is_inf(float(v)):
		return {"error": "Hesaplanamadı (ör. sıfıra bölme).", "_summary": ""}
	var text := format_number(float(v))
	return {"sonuc": text, "_summary": "%s = %s" % [expression.strip_edges(), text]}


static func format_number(v: float) -> String:
	if absf(v - roundf(v)) < 1e-9 and absf(v) < 1e15:
		return str(int(roundf(v)))
	var s := "%.6f" % v
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", ",")


# ------------------------------------------- Modelsiz (yapay zekâ kapalıyken)

## Yapay zekâ kapalıyken ya da sağlayıcı araç desteklemiyorken basit istekleri doğrudan yapar:
## "saat kaç", "10 dakika sonra su içmeyi hatırlat", "12*7". Yapamazsa "" döner.
static func quick_answer(brain: Node, text: String) -> String:
	return str(quick(brain, text).text)


## quick_answer'ın ayrıntılı hâli: {text, key}. key, doğru bir cevapta mutlaka geçmesi gereken
## değerdir (saat ya da işlem sonucu); boşsa cevap her zaman Pati'nin cevabıyla değiştirilir.
## Küçük model aracı çağırmayı unutursa Brain bunu kullanır.
static func quick(brain: Node, text: String) -> Dictionary:
	var t := text.strip_edges()
	var lower := Emotion.normalize(t)
	if RegEx.create_from_string("(saat ?ka[çc]|hangi g[üu]n|g[üu]nlerden|tarih|ay[ıi]n ka[çc])").search(lower):
		var now := TimeInfo.now_local()
		return {"text": now.ozet, "key": now.saat}
	if RegEx.create_from_string("hat[ıi]rlat[ıi]c[ıi]\\p{L}* ?(g[öo]ster|listele|neler|nedir|var m[ıi]|say)").search(lower):
		var items: Array[String] = []
		for r in brain.reminders.items:
			items.append("\"%s\" (%s)" % [r.message, Reminders.format_local(int(r.due))])
		var list := "Kurulu hatırlatıcın yok." if items.is_empty() else "Hatırlatıcıların: " + ", ".join(items) + "."
		return {"text": list, "key": ""}
	if RegEx.create_from_string("(g[öo]rev|rutin)\\p{L}* ?(g[öo]ster|listele|neler|nedir|var m[ıi]|say)").search(lower):
		var tasks: Array[String] = []
		for task in brain.tasks.items:
			if bool(task.get("enabled", true)):
				tasks.append(TaskScheduler.describe(task))
		var task_list := "Kurulu görevin yok." if tasks.is_empty() else "Görevlerin: " + "; ".join(tasks) + "."
		return {"text": task_list, "key": ""}
	var rem := RegEx.create_from_string(
		"(?i)(\\d+)\\s*(dakika|dk|saat|saniye|sn)\\s*sonra\\s+(?:bana\\s+)?(.+?)\\s*(?:hat[ıi]rlat\\S*|haber ver\\S*)").search(t)
	if rem:
		var n := float(rem.get_string(1))
		var unit := rem.get_string(2).to_lower()
		var minutes := n * 60.0 if unit == "saat" else (n / 60.0 if unit in ["saniye", "sn"] else n)
		var what := rem.get_string(3).strip_edges()
		what = RegEx.create_from_string("(?i)(mem[ıi]|mam[ıi]|men[ıi]|man[ıi]|mey[ıi]|may[ıi]|y[ıi]|[ıi])$").sub(what, "", false) if what.length() > 4 else what
		var res := _set_reminder(brain.reminders, {"message": _capitalize(what), "minutes": minutes})
		return {"text": str(res.get("_summary", "")), "key": ""}
	# "1234 çarpı 56" → "1234 * 56"
	var math := " %s " % t.to_lower()
	for pair in [["artı", "+"], ["eksi", "-"], ["çarpı", "*"], ["bölü", "/"], ["üzeri", "^"]]:
		math = math.replace(" %s " % pair[0], " %s " % pair[1])
	var calc := RegEx.create_from_string("([0-9][0-9.,+\\-*/x×÷^() ]*[0-9)])").search(math)
	if calc and RegEx.create_from_string("[-+*/x×÷^]").search(calc.get_string(1)):
		var r := calculate(calc.get_string(1))
		if r.has("sonuc"):
			return {"text": "Hesapladım: %s" % r._summary, "key": str(r.sonuc)}
	return {"text": "", "key": ""}


## Cevap, doğru değeri (key) içeriyor mu? Sayılar biçimden bağımsız karşılaştırılır:
## "69104", "69.104" ve "69,104" aynıdır; "19:13" ile "19.13" de.
static func reply_has(reply: String, key: String) -> bool:
	if key.is_empty():
		return false
	var non_digit := RegEx.create_from_string("[^0-9]")
	var k := non_digit.sub(key, "", true)
	for m in RegEx.create_from_string("[0-9][0-9.,: ]*[0-9]|[0-9]").search_all(reply):
		if non_digit.sub(m.get_string(), "", true) == k:
			return true
	return false


static func _capitalize(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)

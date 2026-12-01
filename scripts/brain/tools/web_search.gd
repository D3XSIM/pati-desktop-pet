class_name WebSearch
extends RefCounted
## İnternette arama (web_search aracı).
##
## Servisler (Ayarlar → Yapay Zekâ → İnternette arama):
##   wikipedia  Anahtar gerekmez, ücretsiz. Tanımlar, kişiler, yerler, olaylar için iyi.
##   brave      Brave Search API (kullanıcının kendi anahtarı; ücretsiz kota var). Güncel web sonuçları.
##   searxng    Kullanıcının kendi SearXNG sunucusu (açık kaynak, kendin kurarsın). JSON çıktısı açık olmalı.
##   claude     Claude seçiliyse Anthropic'in kendi web araması (API hesabından ücretlendirilir).
##   off        Kapalı.
##
## Gizlilik: servise yalnızca arama sorgusu gider; sohbetin kendisi gönderilmez.
## Sonuçlar küçük modellerin bağlamına sığsın diye kısa tutulur.

const BACKENDS := ["wikipedia", "brave", "searxng", "claude", "off"]
const BACKEND_NAMES := [
	"Wikipedia (anahtarsız, ücretsiz)",
	"Brave Search (kendi API anahtarın)",
	"SearXNG (kendi sunucun)",
	"Claude'un kendi araması (yalnızca Claude ile)",
	"Kapalı",
]
const MAX_RESULTS := 3
const MAX_SNIPPET := 380
const USER_AGENT := "PatiDesktopPet/0.4 (open-source desktop pet; Godot)"
const TIMEOUT := 12.0
## Wikipedia API adresi (%s yerine dil kodu gelir). Testlerde sahte sunucuya çevrilir.
static var WIKI_URL := "https://%s.wikipedia.org/w/api.php"

## Kullanıcı açıkça "internette ara" dediyse: modeli beklemeden aranır.
const EXPLICIT_PATTERN := "(?i)(internette|webde|web'de|google'?da|google'?la|ara[sş]t[ıi]r|\\bara\\b(?!\\s+s[ıi]ra)|aray[ıi]p|search for|look up)"
## Model için ipucu: bu sorular internet araması gerektirebilir.
const HINT_PATTERN := "(?i)(nedir|kimdir|ne demek|nerede|ne zaman|haber|son dakika|g[üu]ncel|kim kazand|wikipedia|vikipedi|who is|what is)"


static func is_explicit(text: String) -> bool:
	return RegEx.create_from_string(EXPLICIT_PATTERN).search(text) != null


static func is_hint(text: String) -> bool:
	return RegEx.create_from_string(HINT_PATTERN).search(text) != null


## "Kuki internette kara delik nedir ara" → "kara delik"; "Mars'ın kaç uydusu var" → "Mars uydusu"
static func clean_query(text: String) -> String:
	var q := " " + text.strip_edges() + " "
	q = RegEx.create_from_string("(\\p{L})['’]\\p{L}+").sub(q, "$1", true)      # Mars'ın → Mars
	var drop := RegEx.create_from_string(
		"(?i)\\s([iİ]nternette|webde|web'de|google'?da|google'?la|ara[sş]t[ıi]r\\p{L}*|ara|aray[ıi]p|bul|bana|benim i[çc]in|l[üu]tfen|hakk[ıi]nda|bilgi|ver|s[öo]yle|kuki|nane|pati|nedir|kimdir|ne demek|nerede|nereden|ne zaman|nas[ıi]l|ka[çc]|var m[ıi]|var|m[ıi]|mu|m[üu]|ne|olacak|olacakt[ıi]r|oldu|olur|olan|olmu[şs]|yap[ıi]lacak|yap[ıi]ld[ıi]|yap[ıi]l[ıi]r|da|de|ta|te|i[çc]in|ile|acaba|peki|hangi|neresi|nereye|anlat|a[çc][ıi]kla|s[öo]yler misin|bulur musun|bakar m[ıi]s[ıi]n|search for|look up|please|what is|who is)(?=[\\s,.!?])")
	for i in 3:
		q = drop.sub(q, " ", true)
	q = RegEx.create_from_string("[?!.,]+").sub(q, " ", true)
	return " ".join(q.split(" ", false)).left(120)


static func backend() -> String:
	var b := str(Settings.ai("web_search"))
	return b if b in BACKENDS else "wikipedia"


## Bizim web_search aracımız mı kullanılacak? (Claude'un kendi araması ve "kapalı" hariç)
static func local_enabled() -> bool:
	return backend() in ["wikipedia", "brave", "searxng"]


## Arama yapar. Dönüş: {ok, kaynak, sonuclar: [{baslik, ozet, adres}], error}
static func search(brain: Node, query: String) -> Dictionary:
	var q := query.strip_edges()
	if q.is_empty():
		return {"ok": false, "error": Lang.t("Arama sorgusu boş.")}
	match backend():
		"wikipedia":
			return await wikipedia_smart(brain, q)
		"brave":
			return await brave(brain, q)
		"searxng":
			return await searxng(brain, q, str(Settings.ai("searxng_url")))
	return {"ok": false, "error": Lang.t("İnternette arama kapalı.")}


## Wikipedia'da sırayla dener: önce sorgunun tamamı, sonra sayısız hâli, sonra yalnızca ilk anahtar
## kelime; her biri önce arayüz dilinde, sonra öteki dilde. Soruyla ilgisiz sonuçlar elenir
## ("oscar töreni" → futbol listeleri gibi). İlgili sonuç bulunca durur.
static func wikipedia_smart(brain: Node, q: String) -> Dictionary:
	var langs := ["en", "tr"] if Lang.is_en() else ["tr", "en"]
	for variant in query_variants(q):
		for lang in langs:
			var r := await wikipedia(brain, variant, lang)
			if not r.ok:
				return r
			var keep := relevant(r.sonuclar, variant)
			if not keep.is_empty():
				r.sonuclar = keep
				return r
	return {"ok": true, "kaynak": "Wikipedia", "sonuclar": []}


## "oscar odul toreni 2029" → ["oscar odul toreni 2029", "oscar odul toreni", "oscar"]
static func query_variants(q: String) -> Array[String]:
	var out: Array[String] = [q.strip_edges()]
	var words: Array[String] = []
	for w in q.split(" ", false):
		if not w.is_valid_int() and w.length() >= 2:
			words.append(w)
	var no_numbers := " ".join(words)
	if not no_numbers.is_empty() and not no_numbers in out:
		out.append(no_numbers)
	if words.size() > 1 and not words[0] in out:
		out.append(words[0])
	return out


## Türkçe harfleri sadeleştirir (ö→o, ş→s…): "odul" ile "Ödülleri" eşleşsin.
static func fold(s: String) -> String:
	var t := s.replace("İ", "i").replace("I", "ı").to_lower()
	for pair in [["ı", "i"], ["ö", "o"], ["ü", "u"], ["ş", "s"], ["ç", "c"], ["ğ", "g"], ["â", "a"], ["î", "i"], ["û", "u"]]:
		t = t.replace(pair[0], pair[1])
	return t


## Sonuçlardan soruyla ilgili olanlar: sorgunun kelimelerinin (sayılar hariç) en az yarısı başlıkta
## ya da özette geçmeli. Kelimelerin ilk 5 harfi yeter ("toreni" ↔ "töreninde", "oscars" ↔ "Oscar").
static func relevant(items: Array, query: String) -> Array:
	var words: Array[String] = []
	for w in fold(query).split(" ", false):
		if w.length() >= 3 and not w.is_valid_int():
			words.append(w.left(5) if w.length() > 5 else w)
	if words.is_empty():
		return items
	var need := maxi(1, int(ceil(words.size() / 2.0)))
	var out: Array = []
	for it: Dictionary in items:
		var text := fold(str(it.get("baslik", "")) + " " + str(it.get("ozet", "")))
		var hits := 0
		for w in words:
			if text.contains(w):
				hits += 1
		if hits >= need:
			out.append(it)
	return out


static func wikipedia(brain: Node, q: String, lang: String) -> Dictionary:
	var out: Array = []
	# Kısa sorgularda önce tam o başlıklı sayfaya bak ("fotosentez" → Fotosentez maddesi).
	if q.split(" ", false).size() <= 3:
		var exact := await _wikipedia_query(brain, lang, "titles=%s" % q.uri_encode())
		if exact.ok:
			out.append_array(exact.items)
	var found := await _wikipedia_query(brain, lang, "generator=search&gsrlimit=%d&gsrsearch=%s" % [MAX_RESULTS, q.uri_encode()])
	if not found.ok and out.is_empty():
		return found.fail
	for it in found.get("items", []):
		if out.size() >= MAX_RESULTS:
			break
		if not out.any(func(o: Dictionary) -> bool: return o.baslik == it.baslik):
			out.append(it)
	return {"ok": true, "kaynak": "Wikipedia (%s)" % lang, "sonuclar": out}


static func _wikipedia_query(brain: Node, lang: String, selector: String) -> Dictionary:
	var url := (WIKI_URL % lang) + ("?action=query&format=json&formatversion=2&redirects=1&prop=extracts|info|pageprops&inprop=url&exintro=1&explaintext=1&exchars=%d&%s" % [
		MAX_SNIPPET, selector])
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, url, _headers(), null, TIMEOUT)
	if not res.ok:
		return {"ok": false, "fail": _fail("Wikipedia", res)}
	var pages: Array = []
	var data: Variant = res.data
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("query")) == TYPE_DICTIONARY:
		pages = data.query.get("pages", [])
	pages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("index", 0)) < int(b.get("index", 0)))
	var items: Array = []
	for p in pages:
		if p.get("missing", false) or str(p.get("extract", "")).strip_edges().is_empty():
			continue
		if typeof(p.get("pageprops")) == TYPE_DICTIONARY and p.pageprops.has("disambiguation"):
			continue   # anlam ayrımı sayfaları işe yaramaz
		items.append({"baslik": str(p.get("title", "")), "ozet": _short(str(p.get("extract", ""))),
			"adres": str(p.get("fullurl", ""))})
	return {"ok": true, "items": items}


static func brave(brain: Node, q: String) -> Dictionary:
	var key := Secrets.get_api_key("brave")
	if key.is_empty():
		return {"ok": false, "error": Lang.t("Brave Search için API anahtarı girilmemiş (Ayarlar → Yapay Zekâ).")}
	var url := "https://api.search.brave.com/res/v1/web/search?count=%d&q=%s" % [MAX_RESULTS + 2, q.uri_encode()]
	var headers := _headers()
	headers.append("X-Subscription-Token: " + key)
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, url, headers, null, TIMEOUT)
	if not res.ok:
		var f := _fail("Brave", res)
		f.error = Secrets.redact(str(f.error), key)
		return f
	var out: Array = []
	var data: Variant = res.data
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("web")) == TYPE_DICTIONARY:
		for r in data.web.get("results", []):
			if out.size() >= MAX_RESULTS:
				break
			out.append({"baslik": str(r.get("title", "")), "ozet": _short(_strip_tags(str(r.get("description", "")))),
				"adres": str(r.get("url", ""))})
	return {"ok": true, "kaynak": "Brave Search", "sonuclar": out}


static func searxng(brain: Node, q: String, base: String) -> Dictionary:
	if base.strip_edges().is_empty():
		return {"ok": false, "error": Lang.t("SearXNG sunucu adresi girilmemiş (Ayarlar → Yapay Zekâ).")}
	var url := BaseProvider.join_url(base, "search") + "?format=json&q=" + q.uri_encode()
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, url, _headers(), null, TIMEOUT)
	if not res.ok:
		return _fail("SearXNG", res)
	var out: Array = []
	var data: Variant = res.data
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "error": Lang.t("SearXNG JSON döndürmedi. Sunucu ayarlarında 'json' biçimini aç.")}
	for r in data.get("results", []):
		if out.size() >= MAX_RESULTS:
			break
		out.append({"baslik": str(r.get("title", "")), "ozet": _short(str(r.get("content", ""))), "adres": str(r.get("url", ""))})
	return {"ok": true, "kaynak": "SearXNG", "sonuclar": out}


static func has_results(result: Dictionary) -> bool:
	return result.get("ok", false) and not (result.get("sonuclar", []) as Array).is_empty()


## Cevap emin olmadığını ya da bulamadığını söylüyor mu? ("bulamadım", "sanırım", "tahminim"…)
static func is_hedged(reply: String) -> bool:
	return RegEx.create_from_string("(?i)(bulamad|bulunamad|yokmu[şs]|emin de[ğg]il|san[ıi]r[ıi]m|galiba|tahmin|muhtemelen|bilmiyorum|bilemiyorum|not sure|couldn'?t find|i think|probably|maybe)").search(reply) != null  # i18n-skip


## Sonuçları modele verilecek kısa metne çevirir.
static func as_context(result: Dictionary, max_items := MAX_RESULTS) -> String:
	if not result.get("ok", false):
		return "İnternet araması yapılamadı: %s" % str(result.get("error", ""))  # i18n-skip
	var items: Array = result.get("sonuclar", [])
	if items.is_empty():
		return "İnternette sonuç bulunamadı."  # i18n-skip
	var lines: Array[String] = ["İnternet arama sonuçları (%s):" % str(result.get("kaynak", ""))]  # i18n-skip
	for i in mini(items.size(), max_items):
		lines.append("%d) %s: %s" % [i + 1, items[i].baslik, items[i].ozet])
	return "\n".join(lines)


## Cevap arama sonucundaki bilgiyi kullanıyor mu? Sonucun sorguda geçmeyen kelimelerinden
## en az ikisi cevapta geçmeli (küçük modeller sonuçları görmezden gelip uydurabiliyor).
static func reply_uses(result: Dictionary, reply: String, query: String) -> bool:
	var items: Array = result.get("sonuclar", [])
	if items.is_empty():
		return true
	var known := PetMemory.keywords(query)
	var reply_words := PetMemory.keywords(reply)
	var hits := 0
	for w in PetMemory.keywords(str(items[0].baslik) + " " + str(items[0].ozet)):
		if not w in known and w in reply_words:
			hits += 1
	return hits >= 2


## Aracın kısa özeti (sohbet geçmişi penceresinde görünür).
static func summary(result: Dictionary) -> String:
	if not result.get("ok", false):
		return str(result.get("error", Lang.t("Arama yapılamadı.")))
	var items: Array = result.get("sonuclar", [])
	if items.is_empty():
		return Lang.t("Sonuç bulunamadı.")
	var titles: Array[String] = []
	for it in items:
		titles.append(str(it.baslik))
	return "%s: %s" % [result.get("kaynak", ""), ", ".join(titles)]


static func _headers() -> PackedStringArray:
	return PackedStringArray(["Accept: application/json", "User-Agent: " + USER_AGENT])


static func _fail(name: String, res: Dictionary) -> Dictionary:
	var code := int(res.get("code", 0))
	var why := str(res.get("error", ""))
	if code == 401 or code == 403:
		why = Lang.t("anahtar geçersiz")
	elif code == 429:
		why = Lang.t("çok fazla istek, biraz sonra dene")
	elif code != 0:
		why = "HTTP %d" % code
	return {"ok": false, "error": Lang.t("%s araması başarısız (%s).") % [name, why]}


static func _strip_tags(s: String) -> String:
	return RegEx.create_from_string("<[^>]+>").sub(s, "", true).replace("&quot;", "\"").replace("&amp;", "&").replace("&#39;", "'")


static func _short(s: String) -> String:
	var t := " ".join(s.strip_edges().split("\n", false))
	return t if t.length() <= MAX_SNIPPET else t.left(MAX_SNIPPET - 1).strip_edges() + "…"

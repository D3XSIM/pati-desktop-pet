extends TestCase
## Ajan araçları: gerçek klasörler, programlar ve tarayıcı yerine geçici klasörler ve sahte liste
## kullanılır; hiçbir şey gerçekten açılmaz (AgentTools.dry_open).

const MOCK := "http://127.0.0.1:8765/v1"
const BASE := "user://agent_test"


func _setup() -> Dictionary:
	_cleanup()
	var base := ProjectSettings.globalize_path(BASE)
	var desk := base + "/Desktop"
	var down := base + "/Downloads"
	for d in [desk, down, base + "/Notes", base + "/Outside"]:
		DirAccess.make_dir_recursive_absolute(d)
	for f in ["odev.pdf", "tatil.jpg", "sarki.mp3", "kurulum.exe", "notlar.txt", "Kisayol.lnk", "proje.zip"]:
		_touch(desk + "/" + f)
	_touch(down + "/fatura_ekim.pdf")
	_touch(down + "/fatura_kasim.pdf")
	_touch(base + "/Outside/gizli.txt")
	AgentTools.roots_override = {"Masaüstü": desk, "İndirilenler": down}
	AgentTools.notes_dir_override = base + "/Notes"
	AgentTools.apps_override = [{"name": "Spotify", "id": "SpotifyAB.SpotifyMusic!Spotify"},
		{"name": "Discord", "id": "com.squirrel.Discord.Discord"}, {"name": "Google Chrome", "id": "Chrome"},
		{"name": "Uninstall Spotify", "id": "x"}]
	AgentTools.dry_open = true
	AgentTools.open_log.clear()
	return {"base": base, "desk": desk, "down": down}


func _touch(path: String, text := "x") -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _cleanup() -> void:
	_remove_tree(ProjectSettings.globalize_path(BASE))
	if FileAccess.file_exists(AgentTools.UNDO_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AgentTools.UNDO_PATH))
	AgentTools.roots_override = {}
	AgentTools.notes_dir_override = ""
	AgentTools.apps_override = []
	AgentTools.dry_open = false


func _remove_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(path + "/" + f)
	for sub in d.get_directories():
		_remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(path)


func test_request_detection() -> void:
	assert_true(AgentTools.is_open_request("Spotify'ı aç"))
	assert_true(AgentTools.is_open_request("youtube'da lofi açar mısın?"))
	assert_true(AgentTools.is_open_request("Discord'u başlat"))
	assert_false(AgentTools.is_open_request("Bunu bana açıkla"), "açıkla ≠ aç")
	assert_false(AgentTools.is_open_request("Hava açık mı?"))
	assert_true(AgentTools.is_agent_request("Masaüstümü düzenle"))
	assert_true(AgentTools.is_agent_request("Bunu notlarıma kaydet"))
	assert_true(AgentTools.is_agent_request("İndirilenler'deki son pdf'i bul"))
	assert_false(AgentTools.is_agent_request("Bugün çok mutluyum"))
	var defs := PetTools.definitions(true, "Spotify'ı aç")
	assert_true(PetTools.has_agent_tools(defs))
	assert_false(PetTools.has_agent_tools(PetTools.definitions(true, "Merhaba nasılsın")))
	assert_true(PetTools.needs_tools("Masaüstümü düzenler misin"))


func test_roots_and_safety() -> void:
	var p := _setup()
	assert_eq(AgentTools.root_label("indirilenler klasörü"), "İndirilenler")
	assert_eq(AgentTools.root_label("Masaüstümü"), "Masaüstü")
	assert_eq(AgentTools.root_label("desktop"), "Masaüstü")
	assert_eq(AgentTools.resolve("İndirilenler/fatura_ekim.pdf"), str(p.down) + "/fatura_ekim.pdf")
	assert_eq(AgentTools.resolve(str(p.desk) + "/odev.pdf"), str(p.desk) + "/odev.pdf")
	assert_eq(AgentTools.resolve(str(p.base) + "/Outside/gizli.txt"), "", "kullanıcı klasörü dışı")
	assert_eq(AgentTools.resolve("Masaüstü/../Outside/gizli.txt"), "", "../ ile dışarı çıkılamaz")
	assert_eq(AgentTools.resolve("C:/Windows/System32/cmd.exe"), "")
	assert_true(AgentTools.is_blocked_file("kurulum.exe"))
	assert_true(AgentTools.is_blocked_file("x.PS1"))
	assert_false(AgentTools.is_blocked_file("odev.pdf"))
	assert_true(AgentTools.is_public_url("https://tr.wikipedia.org/wiki/Fotosentez"))
	assert_false(AgentTools.is_public_url("http://127.0.0.1:1234/v1/models"), "yerel adres")
	assert_false(AgentTools.is_public_url("http://localhost/"))
	assert_false(AgentTools.is_public_url("http://192.168.1.1/"))
	assert_false(AgentTools.is_public_url("http://172.20.0.5/"))
	assert_false(AgentTools.is_public_url("file:///C:/x.txt"))
	_cleanup()


func test_find_and_open_files() -> void:
	var p := _setup()
	var r := AgentTools.find_files("fatura", "")
	assert_true("fatura_ekim.pdf" in r.content and "fatura_kasim.pdf" in r.content, r.content)
	assert_true("2 dosya" in r.summary, r.summary)
	var none := AgentTools.find_files("olmayan-bir-ad", "Masaüstü")
	assert_true("bulunamadı" in none.content)
	var newest := AgentTools.find_files("", "İndirilenler")
	assert_true("fatura" in newest.content, "boş sorgu: klasörün en yenileri")
	var o := AgentTools.open_file("İndirilenler/fatura_ekim.pdf")
	assert_true("Açıldı" in o.content, o.content)
	assert_eq(AgentTools.open_log.back(), str(p.down) + "/fatura_ekim.pdf")
	var exe := AgentTools.open_file("Masaüstü/kurulum.exe")
	assert_true("açılmaz" in exe.content, "program dosyası açılmamalı")
	var outside := AgentTools.open_file(str(p.base) + "/Outside/gizli.txt")
	assert_true("dışında" in outside.content)
	var folder := AgentTools.open_file("İndirilenler")
	assert_true("Açıldı" in folder.content, folder.content)
	assert_eq(AgentTools.open_log.size(), 2, "yalnızca izinli iki açma")
	_cleanup()


func test_organize_and_undo() -> void:
	var p := _setup()
	var desk := str(p.desk)
	Brain.auto_confirm = 0
	var no: Dictionary = await AgentTools.organize_folder(Brain, "Masaüstü")
	assert_true("izin vermedi" in no.content)
	assert_true(FileAccess.file_exists(desk + "/odev.pdf"), "izin yoksa hiçbir şey taşınmaz")
	Brain.auto_confirm = 1
	var yes: Dictionary = await AgentTools.organize_folder(Brain, "Masaüstü")
	assert_true("taşındı" in yes.content, yes.content)
	assert_true(FileAccess.file_exists(desk + "/Belgeler/odev.pdf"))
	assert_true(FileAccess.file_exists(desk + "/Belgeler/notlar.txt"))
	assert_true(FileAccess.file_exists(desk + "/Resimler/tatil.jpg"))
	assert_true(FileAccess.file_exists(desk + "/Müzik/sarki.mp3"))
	assert_true(FileAccess.file_exists(desk + "/Arşivler/proje.zip"))
	assert_true(FileAccess.file_exists(desk + "/Kurulum dosyaları/kurulum.exe"))
	assert_true(FileAccess.file_exists(desk + "/Kisayol.lnk"), "kısayollar yerinde kalır")
	var again: Dictionary = await AgentTools.organize_folder(Brain, "Masaüstü")
	assert_true("düzenlenecek dosya yok" in again.content, "ikinci kez: zaten düzenli")
	var undo: Dictionary = await AgentTools.undo_organize(Brain)
	assert_true("6 dosya" in undo.content, undo.content)
	assert_true(FileAccess.file_exists(desk + "/odev.pdf"))
	assert_false(DirAccess.dir_exists_absolute(desk + "/Belgeler"), "boş kalan alt klasör kaldırılır")
	var none: Dictionary = await AgentTools.undo_organize(Brain)
	assert_true("yok" in none.content)
	var outside: Dictionary = await AgentTools.organize_folder(Brain, str(p.base) + "/Outside")
	assert_true("dışında" in outside.content, "kullanıcı klasörü dışı düzenlenmez")
	Brain.auto_confirm = -1
	_cleanup()


func test_notes() -> void:
	_setup()
	Brain.auto_confirm = 1
	var w: Dictionary = await AgentTools.write_note(Brain, "Alışveriş listesi", "süt\nekmek", false)
	assert_true("kaydettim" in w.summary, w.summary)
	var a: Dictionary = await AgentTools.write_note(Brain, "Alışveriş listesi", "yumurta", true)
	assert_true("ekledim" in a.summary, a.summary)
	var r := AgentTools.read_note("alışveriş")
	assert_true("süt" in r.content and "yumurta" in r.content, r.content)
	Brain.auto_confirm = 0   # üzerine yazma izni yok → sonuna eklenir
	await AgentTools.write_note(Brain, "Alışveriş listesi", "peynir", false)
	assert_true("süt" in AgentTools.read_note("Alışveriş listesi").content, "izin yoksa eskisi silinmez")
	Brain.auto_confirm = 1
	await AgentTools.write_note(Brain, "Alışveriş listesi", "sadece bu", false)
	assert_false("süt" in AgentTools.read_note("Alışveriş listesi").content, "izinle üzerine yazılır")
	await AgentTools.write_note(Brain, "a/b:c*?", "x", false)
	assert_true(FileAccess.file_exists(AgentTools.notes_dir() + "/a-b-c--.txt"), "dosya adı temizlenir")
	var l := AgentTools.list_notes()
	assert_true("Alışveriş listesi" in l.content, l.content)
	assert_true("bulamadım" in AgentTools.read_note("olmayan").summary)
	Brain.auto_confirm = -1
	_cleanup()


func test_open_apps_and_sites() -> void:
	_setup()
	assert_eq(AgentTools.match_app(AgentTools.apps_override, "spotify").name, "Spotify", "kaldırıcı değil program")
	assert_eq(AgentTools.match_app(AgentTools.apps_override, "chrome").name, "Google Chrome")
	assert_true(AgentTools.match_app(AgentTools.apps_override, "photoshop").is_empty())
	var s := AgentTools.open_website("youtube", "lofi müzik", "")
	assert_eq(AgentTools.open_log.back(), "https://www.youtube.com/results?search_query=lofi%20m%C3%BCzik")
	assert_true("YouTube: \"lofi müzik\" araması" in s.summary, s.summary)
	AgentTools.open_website("", "", "github.com")
	assert_eq(AgentTools.open_log.back(), "https://github.com")
	var bad := AgentTools.open_website("", "", "javascript:alert(1)")
	assert_true("anlaşılamadı" in bad.content, "yalnızca http/https")
	var app: Dictionary = await AgentTools.open_app(Brain, "Discord")
	assert_eq(AgentTools.open_log.back(), "explorer.exe shell:AppsFolder\\com.squirrel.Discord.Discord")
	assert_true("Discord" in app.summary)
	var calc: Dictionary = await AgentTools.open_app(Brain, "hesap makinesi")
	assert_eq(AgentTools.open_log.back(), "calc.exe")
	var missing: Dictionary = await AgentTools.open_app(Brain, "Photoshop")
	assert_true("bulamadım" in missing.summary, missing.summary)
	_cleanup()


func test_quick_open_without_model() -> void:
	var p := _setup()
	var cases := {
		"Spotify'ı aç": "explorer.exe shell:AppsFolder\\SpotifyAB.SpotifyMusic!Spotify",
		"Kuki YouTube'da lofi aç": "https://www.youtube.com/results?search_query=lofi",
		"indirilenler klasörünü açar mısın?": str(p.down),
		"hesap makinesini aç": "calc.exe",
		"google.com'u aç": "https://www.google.com",
		"wikipedia.org'u aç": "https://wikipedia.org",
		"Discord'u başlat": "explorer.exe shell:AppsFolder\\com.squirrel.Discord.Discord",
	}
	for text: String in cases:
		AgentTools.open_log.clear()
		var said: String = await AgentTools.quick_open(Brain, text)
		assert_false(said.is_empty(), text)
		assert_eq(AgentTools.open_log.back() if not AgentTools.open_log.is_empty() else "", cases[text], text)
	AgentTools.open_log.clear()
	assert_eq(await AgentTools.quick_open(Brain, "Bunu bana açıkla"), "")
	assert_eq(await AgentTools.quick_open(Brain, "Merhaba"), "")
	assert_true(AgentTools.open_log.is_empty())
	_cleanup()


func test_html_to_text() -> void:
	var html := "<html><head><title>x</title><style>.a{}</style></head><body><nav>menü</nav><h1>Fotosentez</h1><p>Bitkiler &amp; ışık.</p><script>alert(1)</script></body></html>"
	var t := AgentTools.html_to_text(html)
	assert_true("Fotosentez" in t and "Bitkiler & ışık." in t, t)
	assert_false("alert" in t or "menü" in t or ".a{}" in t, t)


func test_confirm_flow() -> void:
	Brain.auto_confirm = -1
	var asked := []
	var on_ask := func(q: String, _d: PackedStringArray) -> void:
		asked.append(q)
		Brain.confirm_answer.call_deferred(true)
	Brain.confirm_requested.connect(on_ask)
	var ok: bool = await Brain.request_confirm("Taşıyayım mı?", PackedStringArray(["a"]))
	assert_true(ok)
	assert_eq(asked, ["Taşıyayım mı?"])
	var on_no := func(_q: String, _d: PackedStringArray) -> void: Brain.confirm_answer.call_deferred(false)
	Brain.confirm_requested.disconnect(on_ask)
	Brain.confirm_requested.connect(on_no)
	assert_false(await Brain.request_confirm("Silmeyeyim mi?", PackedStringArray()))
	Brain.confirm_requested.disconnect(on_no)
	Brain.confirm_answer(true)   # bekleyen soru yokken cevap bir şey yapmaz
	assert_false(Brain._confirm_waiting)


func _server_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, MOCK + "/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		print("    (sahte LLM sunucusu kapalı, ajan HTTP testleri atlandı)")
		assert_true(true)
	return res.ok


## Sahte model iki adımlı bir görev yapar: önce not yazar, sonra hatırlatıcı kurar.
func test_brain_multi_step_agent() -> void:
	if not await _server_up():
		return
	_setup()
	var old := {"preset": Settings.ai("preset"), "base_url": Settings.ai("base_url"), "tools": Settings.ai("tools"), "agent": Settings.ai("agent")}
	Settings.set_value("ai", "preset", "custom", false)
	Settings.set_value("ai", "base_url", MOCK, false)
	Settings.set_value("ai", "tools", true, false)
	Settings.set_value("ai", "agent", true, false)
	var old_mem: PetMemory = Brain.memory
	var old_rem: Reminders = Brain.reminders
	Brain.memory = PetMemory.new(temp_path("agent_memory.json"))
	Brain.reminders = Reminders.new(temp_path("agent_reminders.json"))
	var used: Array[String] = []
	var got := {}
	var on_tool := func(name: String, _s: String) -> void: used.append(name)
	var on_reply := func(reply: String, _a: String, _m: int) -> void: got["reply"] = reply
	Brain.tool_used.connect(on_tool)
	Brain.reply_ready.connect(on_reply)
	await Brain.ask("Alışveriş listemi nota yaz ve yarım saat sonra bana hatırlat")
	assert_eq(used, ["write_note", "set_reminder"] as Array[String], "iki adım sırayla")
	assert_true(FileAccess.file_exists(AgentTools.note_path("Sahte not")), "not yazıldı")
	assert_eq(Brain.reminders.items.size(), 1, "hatırlatıcı kuruldu")
	used.clear()
	AgentTools.open_log.clear()
	await Brain.ask("Spotify'ı açar mısın")
	assert_eq(used, ["open"] as Array[String], "yerel modelde Pati kendisi açar")
	assert_eq(AgentTools.open_log, ["explorer.exe shell:AppsFolder\\SpotifyAB.SpotifyMusic!Spotify"])
	Brain.tool_used.disconnect(on_tool)
	Brain.reply_ready.disconnect(on_reply)
	Brain.memory = old_mem
	Brain.reminders = old_rem
	for f in ["agent_memory.json", "agent_reminders.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path(f)))
	for k in old:
		Settings.set_value("ai", k, old[k], false)
	_cleanup()


func test_split_claims_and_suffix() -> void:
	assert_eq(AgentTools.split_steps("Not yaz: süt. Sonra 30 dakika sonra hatırlat"),
		PackedStringArray(["Not yaz: süt", "30 dakika sonra hatırlat"]))
	assert_eq(AgentTools.split_steps("Spotify'ı aç ve sonra masaüstümü düzenle").size(), 2)
	assert_eq(AgentTools.split_steps("10 dakika sonra su içmeyi hatırlat").size(), 1, "dakika sonra bölünmez")
	assert_true(AgentTools.claims_action("Hav! Masaüstünü düzenliyorum..."))
	assert_true(AgentTools.claims_action("Spotify'ı açtım!"))
	assert_false(AgentTools.claims_action("Merhaba, nasılsın?"))
	assert_eq(AgentTools.strip_object_suffix("Fotosentezi"), "Fotosentez")
	assert_eq(AgentTools.strip_object_suffix("Ankara'yı"), "Ankara")
	assert_eq(AgentTools.strip_object_suffix("kediyi"), "kedi")
	assert_eq(AgentTools.strip_object_suffix("Mars"), "Mars")
	assert_eq(AgentTools.tr_lower("İNDİRİLENLER"), "indirilenler")
	assert_true(AgentTools.is_agent_request("Alışveriş notunu oku"))


func test_quick_agent_without_model() -> void:
	var p := _setup()
	Brain.auto_confirm = 1
	var r: String = await AgentTools.quick_agent(Brain, "Alışveriş listesi diye bir not yaz: süt, ekmek")
	assert_true("kaydettim" in r, r)
	assert_true("süt, ekmek" in AgentTools.read_note("Alışveriş listesi").content)
	r = await AgentTools.quick_agent(Brain, "Alışveriş listesi notuma yumurta ekle")
	assert_true("ekledim" in r, r)
	r = await AgentTools.quick_agent(Brain, "Notlarımda ne var?")
	assert_true("Alışveriş listesi" in r, r)
	r = await AgentTools.quick_agent(Brain, "Alışveriş listesi notunu oku")
	assert_true("yumurta" in r, r)
	r = await AgentTools.quick_agent(Brain, "Masaüstümü düzenler misin")
	assert_true("düzenlendi" in r, r)
	assert_true(FileAccess.file_exists(str(p.desk) + "/Belgeler/odev.pdf"))
	r = await AgentTools.quick_agent(Brain, "Masaüstündeki düzenlemeyi geri al")
	assert_true("Geri aldım" in r, r)
	assert_true(FileAccess.file_exists(str(p.desk) + "/odev.pdf"))
	AgentTools.open_log.clear()
	r = await AgentTools.quick_agent(Brain, "İndirilenler'deki fatura dosyasını bul ve aç")
	assert_true("buldum ve açtım" in r, r)
	assert_true(str(AgentTools.open_log.back()).contains("fatura_"), str(AgentTools.open_log))
	r = await AgentTools.quick_agent(Brain, "fatura dosyalarını bul")
	assert_true("2 dosya buldum" in r, r)
	r = await AgentTools.quick_agent(Brain, "Spotify'ı aç ve sonra masaüstümü düzenle")
	assert_true("Spotify" in r and "düzenlendi" in r, "iki adım: " + r)
	assert_eq(await AgentTools.quick_agent(Brain, "Bugün çok mutluyum"), "")
	assert_eq(await AgentTools.quick_agent(Brain, "Kara delik nedir?"), "", "sohbet sorusu ajana gitmez")
	Brain.auto_confirm = -1
	_cleanup()


func test_agent_phrasings() -> void:
	var p := _setup()
	_touch(str(p.down) + "/Ders Notları.pdf")
	_touch(str(p.down) + "/oyun.exe")
	Brain.auto_confirm = 1
	assert_eq(AgentTools.site_search("Google'da hava durumu ara"), {"site": "google", "query": "hava durumu"})
	assert_eq(AgentTools.site_search("youtube da kedi videoları arar mısın"), {"site": "youtube", "query": "kedi videoları"})
	assert_true(AgentTools.site_search("Ankara'da ev ara").is_empty(), "bilinmeyen site")
	assert_true(AgentTools.is_agent_request("google'da hava durumu ara"))
	AgentTools.open_log.clear()
	var r: String = await AgentTools.quick_agent(Brain, "google'da hava durumu ara")
	assert_eq(AgentTools.open_log.back(), "https://www.google.com/search?q=hava%20durumu", r)
	r = await AgentTools.quick_agent(Brain, "chrome u aç")
	assert_eq(AgentTools.open_log.back(), "explorer.exe shell:AppsFolder\\Chrome", r)
	r = await AgentTools.quick_agent(Brain, "indirilenlerdeki ders notları dosyasını aç")
	assert_true(str(AgentTools.open_log.back()).ends_with("/Ders Notları.pdf"), "klasör değil dosya açılır: %s" % str(AgentTools.open_log.back()))
	var before := AgentTools.open_log.size()
	r = await AgentTools.quick_agent(Brain, "oyun.exe dosyasını aç")
	assert_eq(AgentTools.open_log.size(), before, "program dosyası açılmaz")
	assert_true("program dosyalarını açmıyorum" in r, r)
	# Tek başına "geri al"
	await AgentTools.quick_agent(Brain, "masaüstünü toparla")
	assert_true(FileAccess.file_exists(str(p.desk) + "/Belgeler/odev.pdf"))
	r = await AgentTools.quick_agent(Brain, "geri al")
	assert_true("Geri aldım" in r, r)
	assert_true(FileAccess.file_exists(str(p.desk) + "/odev.pdf"), "tek başına 'geri al' da geri alır")
	assert_true(AgentTools.claims_action("Geri alındı!"))
	assert_true(AgentTools.claims_action("Tüm dosyaları sildim."))
	Brain.auto_confirm = -1
	_cleanup()

class_name AgentTools
extends RefCounted
## Ajan araçları: Pati'nin bilgisayarda gerçekten iş yapabilmesi.
##
## - open_app: Başlat menüsündeki bir programı açar (yalnızca Başlat menüsündeki programlar).
## - open_website: bir siteyi ya da sitede aramayı tarayıcıda açar (yalnızca http/https).
## - find_files / open_file: kullanıcı klasörlerinde (Masaüstü, Belgeler, İndirilenler, Resimler,
##   Müzik, Videolar) dosya bulur ve açar. Program dosyaları (.exe, .bat, .ps1…) AÇILMAZ.
## - organize_folder / undo_organize: bir klasördeki dosyaları türlerine göre alt klasörlere taşır.
##   Önce kullanıcıya liste gösterilir, "İzin ver" denmeden hiçbir dosya taşınmaz. Hiçbir şey SİLİNMEZ.
## - write_note / read_note / list_notes: Belgeler\Pati Notları klasörüne not yazar ve okur.
## - read_web_page: bir web sayfasının yazısını okur (araştırma görevleri için).
##
## Güvenlik: yalnızca kullanıcı klasörlerine dokunulur; komut çalıştırılmaz, dosya silinmez.
## Bilgisayarda bir şeyi değiştiren adımlar (dosya taşıma, notun üzerine yazma) onay ister.

## Testlerde gerçek klasörler/uygulamalar yerine bunlar kullanılır.
static var roots_override := {}
static var notes_dir_override := ""
static var apps_override: Array = []
## Testlerde açma işlemi yapılmaz, buraya yazılır.
static var open_log: Array = []
static var dry_open := false

const NOTES_FOLDER := "Pati Notları"  # i18n-skip
const UNDO_PATH := "user://agent_undo.json"
const MAX_FIND := 10
const MAX_SCAN := 6000
const PAGE_CHARS := 2500

## Asla açılmayan dosya türleri (program, betik, kısayol).
const BLOCKED_EXT := ["exe", "bat", "cmd", "com", "ps1", "psm1", "vbs", "vbe", "js", "jse", "wsf", "wsh", "msi",
	"msix", "msp", "scr", "lnk", "url", "reg", "hta", "cpl", "jar", "pif", "appx", "appref-ms", "sh", "scf", "inf"]

## Klasör düzenlerken dosya türleri (alt klasör adı → uzantılar).
const CATEGORIES := {
	"Resimler": ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "heic", "ico", "tif", "tiff"],
	"Belgeler": ["pdf", "doc", "docx", "txt", "md", "rtf", "odt", "xls", "xlsx", "csv", "ppt", "pptx", "odp", "ods", "epub"],
	"Videolar": ["mp4", "mkv", "mov", "avi", "webm", "wmv", "m4v"],
	"Müzik": ["mp3", "wav", "flac", "ogg", "m4a", "aac", "wma"],
	"Arşivler": ["zip", "rar", "7z", "tar", "gz", "bz2", "xz"],
	"Kurulum dosyaları": ["exe", "msi", "msix", "appx"],
	"Kod": ["py", "gd", "cs", "cpp", "c", "h", "java", "html", "css", "json", "xml", "yml", "yaml", "ts", "tscn"],
}

## Sitede arama adresleri (site adı → arama adresi, %s yerine sorgu gelir).
const SITES := {
	"youtube": "https://www.youtube.com/results?search_query=%s",
	"google": "https://www.google.com/search?q=%s",
	"spotify": "https://open.spotify.com/search/%s",
	"wikipedia": "https://tr.wikipedia.org/w/index.php?search=%s",
	"vikipedi": "https://tr.wikipedia.org/w/index.php?search=%s",
	"github": "https://github.com/search?q=%s",
	"haritalar": "https://www.google.com/maps/search/%s",
	"maps": "https://www.google.com/maps/search/%s",
	"twitch": "https://www.twitch.tv/search?term=%s",
}
const SITE_NAMES := {
	"youtube": "YouTube", "google": "Google", "spotify": "Spotify", "wikipedia": "Vikipedi", "vikipedi": "Vikipedi",
	"github": "GitHub", "haritalar": "Haritalar", "maps": "Haritalar", "twitch": "Twitch",
}
const SITE_HOMES := {
	"youtube": "https://www.youtube.com", "google": "https://www.google.com", "spotify": "https://open.spotify.com",
	"wikipedia": "https://tr.wikipedia.org", "vikipedi": "https://tr.wikipedia.org", "github": "https://github.com",
	"gmail": "https://mail.google.com", "twitch": "https://www.twitch.tv", "netflix": "https://www.netflix.com",
	"instagram": "https://www.instagram.com", "twitter": "https://x.com", "x": "https://x.com",
	"whatsapp": "https://web.whatsapp.com", "chatgpt": "https://chatgpt.com", "claude": "https://claude.ai",
	"haritalar": "https://www.google.com/maps", "maps": "https://www.google.com/maps",
}
## Windows'un kendi küçük programları (Başlat menüsünde kısayolu olmayabilir).
# i18n-skip-begin
const BUILTIN_APPS := {
	"hesap makinesi": "calc.exe", "calculator": "calc.exe", "not defteri": "notepad.exe", "notepad": "notepad.exe",
	"paint": "mspaint.exe", "dosya gezgini": "explorer.exe", "file explorer": "explorer.exe",
	"ayarlar": "ms-settings:", "settings": "ms-settings:", "ekran alıntısı": "ms-screenclip:",
}
# i18n-skip-end

const DEFINITIONS := [
	{
		"name": "open_app",
		"description": "Bilgisayarda yüklü bir programı açar (ör. Spotify, Discord, Chrome, hesap makinesi, not defteri). Program adını ver.",
		"parameters": {"type": "object", "properties": {"name": {"type": "string", "description": "Program adı, ör. Spotify"}}, "required": ["name"]},
	},
	{
		"name": "open_website",
		"description": "Tarayıcıda bir site açar ya da bir sitede arama yapar. Ör: site=youtube, search=lofi müzik. Ya da doğrudan url ver.",
		"parameters": {"type": "object", "properties": {
			"site": {"type": "string", "description": "youtube, google, spotify, wikipedia, github, haritalar…"},
			"search": {"type": "string", "description": "Sitede aranacak şey (isteğe bağlı)"},
			"url": {"type": "string", "description": "Doğrudan açılacak adres, https://…"}}, "required": []},
	},
	{
		"name": "find_files",
		"description": "Kullanıcının klasörlerinde (Masaüstü, Belgeler, İndirilenler, Resimler, Müzik, Videolar) adına göre dosya arar; en yeniler önce gelir. query boşsa klasördeki en yeni dosyaları verir.",
		"parameters": {"type": "object", "properties": {
			"query": {"type": "string", "description": "Dosya adında geçen kelimeler, ör. fatura ya da pdf"},
			"folder": {"type": "string", "description": "Masaüstü, Belgeler, İndirilenler, Resimler, Müzik, Videolar (boşsa hepsi)"}}, "required": []},
	},
	{
		"name": "open_file",
		"description": "find_files ile bulunan bir dosyayı ya da bir klasörü (ör. İndirilenler) varsayılan programıyla açar. Program dosyaları açılmaz.",
		"parameters": {"type": "object", "properties": {"path": {"type": "string", "description": "find_files'ın verdiği yol, ör. İndirilenler/odev.pdf, ya da klasör adı"}}, "required": ["path"]},
	},
	{
		"name": "organize_folder",
		"description": "Bir klasördeki dosyaları türlerine göre alt klasörlere (Resimler, Belgeler, Videolar…) taşır. Kullanıcıya önce liste gösterilir, onaylarsa taşınır. Hiçbir şey silinmez.",
		"parameters": {"type": "object", "properties": {"folder": {"type": "string", "description": "Masaüstü, İndirilenler, Belgeler…"}}, "required": ["folder"]},
	},
	{
		"name": "undo_organize",
		"description": "Son klasör düzenlemesini geri alır: taşınan dosyaları eski yerlerine koyar.",
		"parameters": {"type": "object", "properties": {}, "required": []},
	},
	{
		"name": "write_note",
		"description": "Belgeler\\Pati Notları klasörüne bir not (metin dosyası) yazar: alışveriş listesi, özet, fikirler. append=true ise mevcut notun sonuna ekler.",
		"parameters": {"type": "object", "properties": {
			"title": {"type": "string", "description": "Notun adı, ör. Alışveriş listesi"},
			"content": {"type": "string", "description": "Notun metni"},
			"append": {"type": "boolean", "description": "Var olan notun sonuna ekle"}}, "required": ["title", "content"]},
	},
	{
		"name": "read_note",
		"description": "Pati Notları klasöründeki bir notu okur.",
		"parameters": {"type": "object", "properties": {"title": {"type": "string"}}, "required": ["title"]},
	},
	{
		"name": "list_notes",
		"description": "Pati Notları klasöründeki notları listeler.",
		"parameters": {"type": "object", "properties": {}, "required": []},
	},
	{
		"name": "read_web_page",
		"description": "Bir web sayfasının yazısını okur (araştırma için; web_search'ün bulduğu bir adresi ver).",
		"parameters": {"type": "object", "properties": {"url": {"type": "string", "description": "https://…"}}, "required": ["url"]},
	},
]

# i18n-skip-begin
const OPEN_WORDS := ["aç", "ac", "açar", "açsana", "açabilir", "açın", "açıver", "başlat", "çalıştır", "oynat", "open", "launch", "play"]
# i18n-skip-end
const AGENT_PATTERN := "(?i)(dosya|klas[öo]r|indirilen|masa[üu]st|belgeler|resimler|foto[ğg]raf|videolar|\\bpdf\\b|\\bnot(lar|um|umu|uma|lara|u|a|unu|una)?\\b|notlar[ıi]m|kaydet|listeye|liste yap|d[üu]zenle|toparla|topla|araştır|ara[şs]t[ıi]r|[öo]zetle|sayfay[ıi] oku|siteyi oku|file|folder|download|desktop|note|organi[sz]e|research|summari[sz]e|geri al)"


# ------------------------------------------------------------------ Hangi istek

static func _words(text: String) -> PackedStringArray:
	var t := text.to_lower().replace("'", " ").replace("’", " ")
	for p in [",", ".", "!", "?", ";", ":"]:
		t = t.replace(p, " ")
	return t.split(" ", false)


## "Spotify'ı aç", "YouTube'da lofi aç" gibi bir açma isteği mi?
static func is_open_request(text: String) -> bool:
	for w in _words(text):
		if w in OPEN_WORDS or w.begins_with("açar") or w.begins_with("açabil") or w.begins_with("başlat") or w.begins_with("çalıştır"):  # i18n-skip
			return true
	return false


## Mesaj ajan araçlarından birine ihtiyaç duyuyor mu?
static func is_agent_request(text: String) -> bool:
	return is_open_request(text) or not site_search(text).is_empty() or RegEx.create_from_string(AGENT_PATTERN).search(text) != null


static func enabled() -> bool:
	return bool(Settings.ai("agent")) and bool(Settings.ai("tools"))


# ------------------------------------------------------------------ Klasörler

## Kullanıcı klasörleri: etiket → mutlak yol. (Yalnızca bunların içine dokunulur.)
static func roots() -> Dictionary:
	if not roots_override.is_empty():
		return roots_override
	var out := {}
	var dirs := {
		"Masaüstü": OS.SYSTEM_DIR_DESKTOP, "Belgeler": OS.SYSTEM_DIR_DOCUMENTS, "İndirilenler": OS.SYSTEM_DIR_DOWNLOADS,
		"Resimler": OS.SYSTEM_DIR_PICTURES, "Müzik": OS.SYSTEM_DIR_MUSIC, "Videolar": OS.SYSTEM_DIR_MOVIES,
	}
	for label: String in dirs:
		var p := OS.get_system_dir(dirs[label])
		if not p.is_empty() and DirAccess.dir_exists_absolute(p):
			out[label] = p.replace("\\", "/").trim_suffix("/")
	return out


# i18n-skip-begin
const ROOT_ALIASES := {
	"Masaüstü": ["masaüstü", "masaustu", "masa üstü", "desktop"],
	"Belgeler": ["belgeler", "belgelerim", "dokümanlar", "documents"],
	"İndirilenler": ["indirilenler", "indirmeler", "indirdiklerim", "downloads", "download"],
	"Resimler": ["resimler", "resimlerim", "fotoğraflar", "fotograflar", "pictures", "photos"],
	"Müzik": ["müzik", "müzikler", "muzik", "music"],
	"Videolar": ["videolar", "videolarım", "videos", "video"],
}
# i18n-skip-end


## "indirilenler klasörü", "İndirilenler" → etiket ("" = bulunamadı)
static func root_label(name: String) -> String:
	var n := name.to_lower().strip_edges()
	for suffix in [" klasörünü", " klasörü", " klasörüm", " klasörümü", " klasörü", "ni", "nı", "yi", "yı", "i", "ı", " folder"]:  # i18n-skip
		if n.ends_with(suffix) and n.length() > suffix.length() + 3:
			n = n.trim_suffix(suffix).strip_edges()
	for label: String in ROOT_ALIASES:
		for a: String in ROOT_ALIASES[label]:
			if n == a or n.begins_with(a):
				return label
	return ""


## Yolu çözer: "İndirilenler/odev.pdf" ya da mutlak yol → mutlak yol. Kullanıcı klasörü dışındaysa "".
static func resolve(path: String) -> String:
	var p := path.strip_edges().replace("\\", "/")
	if p.is_empty():
		return ""
	var r := roots()
	var first := p.split("/")[0]
	var label := root_label(first)
	var abs_path := ""
	if not label.is_empty() and r.has(label):
		abs_path = (str(r[label]) + "/" + p.substr(first.length())).simplify_path()
	elif p.is_absolute_path():
		abs_path = p.simplify_path()
	else:
		return ""
	for root: String in r.values():
		var rl := root.to_lower()
		var al := abs_path.to_lower()
		if al == rl or al.begins_with(rl + "/"):
			return abs_path
	return ""


## Mutlak yolu insanın okuyacağı hâle çevirir: "İndirilenler/odev.pdf"
static func pretty(abs_path: String) -> String:
	var r := roots()
	for label: String in r:
		var root := str(r[label])
		if abs_path.to_lower().begins_with(root.to_lower()):
			return Lang.t(label) + abs_path.substr(root.length())
	return abs_path


static func is_blocked_file(path: String) -> bool:
	return path.get_extension().to_lower() in BLOCKED_EXT


# ------------------------------------------------------------------ Araçlar

static func definitions() -> Array:
	return DEFINITIONS.duplicate(true)


static func names() -> Array:
	return DEFINITIONS.map(func(d: Dictionary) -> String: return str(d.name))


## Aracı çalıştırır. Dönüş: {content (modele), summary (insana)}
static func execute(brain: Node, name: String, args: Dictionary) -> Dictionary:
	match name:
		"open_app":
			return await open_app(brain, str(args.get("name", "")))
		"open_website":
			return open_website(str(args.get("site", "")), str(args.get("search", "")), str(args.get("url", "")))
		"find_files":
			return find_files(str(args.get("query", "")), str(args.get("folder", "")))
		"open_file":
			return open_file(str(args.get("path", "")))
		"organize_folder":
			return await organize_folder(brain, str(args.get("folder", "")))
		"undo_organize":
			return await undo_organize(brain)
		"write_note":
			return await write_note(brain, str(args.get("title", "")), str(args.get("content", "")), bool(args.get("append", false)))
		"read_note":
			return read_note(str(args.get("title", "")))
		"list_notes":
			return list_notes()
		"read_web_page":
			return await read_web_page(brain, str(args.get("url", "")))
	return _out("Böyle bir araç yok: " + name, "")  # i18n-skip


static func _out(content: String, summary: String) -> Dictionary:
	return {"content": content, "summary": summary}


## Dosyayı, klasörü ya da adresi varsayılan programıyla açar.
static func _open(target: String) -> bool:
	open_log.append(target)
	if dry_open or DisplayServer.get_name() == "headless":
		return true
	return OS.shell_open(target) == OK


## Bir programı başlatır (yalnızca Windows'un kendi programları ve Başlat menüsü kimlikleri).
static func _launch(exe: String, args := PackedStringArray()) -> bool:
	open_log.append(exe if args.is_empty() else "%s %s" % [exe, " ".join(args)])
	if dry_open or DisplayServer.get_name() == "headless":
		return true
	return OS.create_process(exe, args) > 0


# --- Programlar

static var _apps_cache: Array = []


## Başlat menüsündeki programlar: [{name, id}]. Windows'ta Get-StartApps ile (Mağaza uygulamaları dahil).
static func installed_apps(brain: Node) -> Array:
	if not apps_override.is_empty():
		return apps_override
	if not _apps_cache.is_empty() or OS.get_name() != "Windows":
		return _apps_cache
	var job := func() -> Array:
		var out: Array = []
		var cmd := "[Console]::OutputEncoding=[Text.Encoding]::UTF8; Get-StartApps | Select-Object Name,AppID | ConvertTo-Json -Compress"
		var code := OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", cmd], out)
		if code != 0 or out.is_empty():
			return []
		var data: Variant = JSON.parse_string(str(out[0]))
		if typeof(data) == TYPE_DICTIONARY:
			data = [data]
		var apps: Array = []
		if typeof(data) == TYPE_ARRAY:
			for a: Variant in data:
				if typeof(a) == TYPE_DICTIONARY and not str(a.get("Name", "")).is_empty():
					apps.append({"name": str(a.Name), "id": str(a.AppID)})
		return apps
	_apps_cache = await brain.run_blocking(job)
	return _apps_cache


## Ada en uyan program (puan: tam eşleşme > baştan > içinde). Bulunamazsa {}.
static func match_app(apps: Array, name: String) -> Dictionary:
	var n := name.to_lower().strip_edges()
	if n.is_empty():
		return {}
	var best := {}
	var best_score := 0
	for a: Dictionary in apps:
		var an := str(a.name).to_lower()
		if "uninstall" in an or "kaldır" in an:  # i18n-skip
			continue
		var score := 0
		if an == n:
			score = 100
		elif an.begins_with(n):
			score = 80 - an.length() / 4
		elif (" " + an).contains(" " + n):
			score = 60 - an.length() / 4
		elif n.length() >= 4 and an.contains(n):
			score = 40
		if score > best_score:
			best_score = score
			best = a
	return best


static func open_app(brain: Node, name: String) -> Dictionary:
	var n := name.strip_edges()
	if n.is_empty():
		return _out("Program adı verilmedi.", "")  # i18n-skip
	var lower := n.to_lower()
	if BUILTIN_APPS.has(lower):
		var target: String = BUILTIN_APPS[lower]
		var ok := _open(target) if target.ends_with(":") else _launch(target)
		return _out("Açıldı: " + n if ok else "Açılamadı: " + n, Lang.t("%s açıldı.") % n if ok else Lang.t("%s açılamadı.") % n)  # i18n-skip
	var app := match_app(await installed_apps(brain), n)
	if app.is_empty():
		var home := str(SITE_HOMES.get(lower, ""))
		if not home.is_empty():
			return open_website(lower, "", "")
		return _out("'%s' adında yüklü bir program bulunamadı." % n, Lang.t("%s adında bir program bulamadım.") % n)  # i18n-skip
	var ok2 := _launch("explorer.exe", PackedStringArray(["shell:AppsFolder\\" + str(app.id)]))
	return _out(("Açıldı: %s" if ok2 else "Açılamadı: %s") % str(app.name), (Lang.t("%s açıldı.") if ok2 else Lang.t("%s açılamadı.")) % str(app.name))  # i18n-skip


# --- Siteler

static func open_website(site: String, search: String, url: String) -> Dictionary:
	var u := url.strip_edges()
	var s := site.to_lower().strip_edges().trim_suffix(".com")
	var q := search.strip_edges()
	if u.is_empty():
		if SITES.has(s) and not q.is_empty():
			u = str(SITES[s]) % q.uri_encode()
		elif SITE_HOMES.has(s):
			u = str(SITE_HOMES[s])
		elif not q.is_empty():
			u = str(SITES.google) % q.uri_encode()
		elif "." in s:
			u = "https://" + s
	if not u.begins_with("http://") and not u.begins_with("https://"):
		if "." in u and not " " in u:
			u = "https://" + u
		else:
			return _out("Açılacak site anlaşılamadı.", Lang.t("Hangi siteyi açayım?"))  # i18n-skip
	var ok := _open(u)
	var host := u.split("/")[2] if u.split("/").size() > 2 else u
	var said := (Lang.t("%s açıldı.") if ok else Lang.t("%s açılamadı.")) % host
	if ok and not q.is_empty() and SITE_NAMES.has(s):
		said = Lang.t("%s: \"%s\" araması açıldı.") % [SITE_NAMES[s], q]
	return _out(("Tarayıcıda açıldı: %s" if ok else "Açılamadı: %s") % u, said)  # i18n-skip


# --- Dosyalar

## Dosya arar: [{path, time, size}], en yeni önce.
static func search_files(query: String, folder: String) -> Array:
	var r := roots()
	var search_roots: Array = []
	var label := root_label(folder)
	if not label.is_empty() and r.has(label):
		search_roots.append(str(r[label]))
	else:
		search_roots = r.values()
	var words := tr_lower(query).split(" ", false)
	var found: Array = []
	var scanned := [0]
	for root: String in search_roots:
		_scan(root, words, found, scanned, 0)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.time) > int(b.time))
	found = found.slice(0, MAX_FIND)
	for f: Dictionary in found:   # boyut yalnızca gösterilecek dosyalar için okunur
		f.size = _size(str(f.path))
	return found


static func find_files(query: String, folder: String) -> Dictionary:
	var found := search_files(query, folder)
	if found.is_empty():
		return _out("Dosya bulunamadı.", Lang.t("Bu adla bir dosya bulamadım."))  # i18n-skip
	var lines: Array[String] = []
	var short: Array[String] = []
	for f: Dictionary in found:
		var p := pretty(str(f.path))
		lines.append("%s (%d KB, %s)" % [p, int(f.size) / 1024, Time.get_date_string_from_unix_time(int(f.time))])
		short.append(p.get_file())
	return _out("Bulunan dosyalar (en yeni önce):\n" + "\n".join(lines), Lang.t("%d dosya buldum: %s") % [found.size(), ", ".join(short.slice(0, 3))])  # i18n-skip


static func _scan(dir_path: String, words: PackedStringArray, found: Array, scanned: Array, depth: int) -> void:
	# Sorgu boşsa ("en yeni dosyalar") yalnızca klasörün kendisine ve bir alt seviyeye bakılır:
	# her dosyanın tarihini okumak yavaştır, içinde proje olan bir masaüstünde 30 saniye sürüyordu.
	if depth > (1 if words.is_empty() else 3) or scanned[0] > MAX_SCAN:
		return
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.include_hidden = false
	for f in d.get_files():
		scanned[0] += 1
		var lf := tr_lower(f)
		if lf == "desktop.ini" or lf.begins_with("~$"):
			continue
		var ok := true
		for w in words:
			if not lf.contains(w):
				ok = false
				break
		if ok:
			var full := dir_path + "/" + f
			found.append({"path": full, "time": FileAccess.get_modified_time(full), "size": 0})
	for sub in d.get_directories():
		if sub.begins_with(".") or sub in ["node_modules", "AppData", "$RECYCLE.BIN", "__pycache__", "venv", "build", "dist"]:
			continue
		_scan(dir_path + "/" + sub, words, found, scanned, depth + 1)


static func _size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


static func open_file(path: String) -> Dictionary:
	var abs_path := resolve(path)
	if abs_path.is_empty():
		var label := root_label(path)
		if not label.is_empty() and roots().has(label):
			abs_path = str(roots()[label])
	if abs_path.is_empty():
		return _out("Bu yol kullanıcı klasörlerinin dışında ya da bulunamadı.", Lang.t("Bu dosyaya ulaşamıyorum."))  # i18n-skip
	var is_dir := DirAccess.dir_exists_absolute(abs_path)
	if not is_dir and not FileAccess.file_exists(abs_path):
		return _out("Dosya yok: " + pretty(abs_path), Lang.t("Bu dosya yok."))  # i18n-skip
	if not is_dir and is_blocked_file(abs_path):
		return _out("Güvenlik için program ve betik dosyaları açılmaz.", Lang.t("Güvenlik için program dosyalarını açmıyorum; kendin açabilirsin."))  # i18n-skip
	var ok := _open(abs_path)
	return _out(("Açıldı: %s" if ok else "Açılamadı: %s") % pretty(abs_path), (Lang.t("%s açıldı.") if ok else Lang.t("%s açılamadı.")) % pretty(abs_path).get_file())  # i18n-skip


static func category_of(file_name: String) -> String:
	var ext := file_name.get_extension().to_lower()
	for c: String in CATEGORIES:
		if ext in CATEGORIES[c]:
			return c
	return "Diğer"


## Klasör düzenleme planı: [{from, to}] (yalnızca en üst seviyedeki dosyalar; kısayollar dokunulmaz)
static func organize_plan(folder_abs: String) -> Array:
	var plan: Array = []
	var d := DirAccess.open(folder_abs)
	if d == null:
		return plan
	d.include_hidden = false
	for f in d.get_files():
		var lf := f.to_lower()
		if lf == "desktop.ini" or lf.begins_with("~$") or lf.get_extension() in ["lnk", "url", "tmp", "crdownload", "part"]:
			continue
		var cat := category_of(f)
		var target_dir := folder_abs + "/" + Lang.t(cat)
		var target := target_dir + "/" + f
		var n := 2
		while FileAccess.file_exists(target):
			target = "%s/%s (%d).%s" % [target_dir, f.get_basename(), n, f.get_extension()]
			n += 1
		plan.append({"from": folder_abs + "/" + f, "to": target, "category": cat})
	return plan


static func organize_folder(brain: Node, folder: String) -> Dictionary:
	var abs_path := resolve(folder)
	if abs_path.is_empty():
		var label := root_label(folder)
		if not label.is_empty() and roots().has(label):
			abs_path = str(roots()[label])
	if abs_path.is_empty() or not DirAccess.dir_exists_absolute(abs_path):
		return _out("Klasör bulunamadı ya da kullanıcı klasörlerinin dışında.", Lang.t("Bu klasörü bulamadım."))  # i18n-skip
	var plan := organize_plan(abs_path)
	if plan.is_empty():
		return _out("Klasörde düzenlenecek dosya yok.", Lang.t("%s zaten düzenli.") % pretty(abs_path))  # i18n-skip
	var counts := {}
	for m: Dictionary in plan:
		counts[m.category] = int(counts.get(m.category, 0)) + 1
	var lines := PackedStringArray()
	for c: String in counts:
		lines.append(Lang.t("%s → %d dosya") % [Lang.t(c), int(counts[c])])
	for m: Dictionary in plan.slice(0, 12):
		lines.append("   %s → %s/" % [str(m.from).get_file(), Lang.t(str(m.category))])
	if plan.size() > 12:
		lines.append(Lang.t("   … ve %d dosya daha") % (plan.size() - 12))
	var title := Lang.t("%s klasöründeki %d dosyayı türlerine göre alt klasörlere taşıyayım mı? Hiçbir dosya silinmez; istersen geri alabilirim.") % [pretty(abs_path), plan.size()]
	var ok: bool = await brain.request_confirm(title, lines)
	if not ok:
		return _out("Kullanıcı izin vermedi; hiçbir dosya taşınmadı.", Lang.t("Peki, hiçbir şeye dokunmadım."))  # i18n-skip
	var done: Array = []
	for m: Dictionary in plan:
		var to_dir := str(m.to).get_base_dir()
		DirAccess.make_dir_recursive_absolute(to_dir)
		if DirAccess.rename_absolute(str(m.from), str(m.to)) == OK:
			done.append({"from": m.from, "to": m.to})
	var f := FileAccess.open(UNDO_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"folder": abs_path, "moves": done}))
		f.close()
	return _out("%d dosya taşındı (%s)." % [done.size(), ", ".join(counts.keys())],  # i18n-skip
		Lang.t("%s düzenlendi: %d dosya alt klasörlere taşındı.") % [pretty(abs_path), done.size()])


static func undo_organize(brain: Node) -> Dictionary:
	if not FileAccess.file_exists(UNDO_PATH):
		return _out("Geri alınacak düzenleme yok.", Lang.t("Geri alınacak bir düzenleme yok."))  # i18n-skip
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNDO_PATH))
	if typeof(data) != TYPE_DICTIONARY or (data.get("moves", []) as Array).is_empty():
		return _out("Geri alınacak düzenleme yok.", Lang.t("Geri alınacak bir düzenleme yok."))  # i18n-skip
	var moves: Array = data.moves
	var ok: bool = await brain.request_confirm(Lang.t("%s klasöründe taşıdığım %d dosyayı eski yerlerine geri koyayım mı?") % [pretty(str(data.folder)), moves.size()], PackedStringArray())
	if not ok:
		return _out("Kullanıcı izin vermedi.", Lang.t("Peki, olduğu gibi bıraktım."))  # i18n-skip
	var back := 0
	var dirs := {}
	for m: Dictionary in moves:
		if FileAccess.file_exists(str(m.to)) and not FileAccess.file_exists(str(m.from)):
			if DirAccess.rename_absolute(str(m.to), str(m.from)) == OK:
				back += 1
				dirs[str(m.to).get_base_dir()] = true
	for d: String in dirs:   # boş kalan alt klasörler kaldırılır (içinde başka dosya varsa kalır)
		var da := DirAccess.open(d)
		if da and da.get_files().is_empty() and da.get_directories().is_empty():
			DirAccess.remove_absolute(d)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UNDO_PATH))
	return _out("%d dosya eski yerine kondu." % back, Lang.t("Geri aldım: %d dosya eski yerinde.") % back)  # i18n-skip


# --- Notlar

static func notes_dir() -> String:
	if not notes_dir_override.is_empty():
		return notes_dir_override
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs.is_empty():
		docs = ProjectSettings.globalize_path("user://")
	return docs.replace("\\", "/").trim_suffix("/") + "/" + NOTES_FOLDER


static func note_path(title: String) -> String:
	var t := title.strip_edges().trim_suffix(".txt").trim_suffix(".md")
	var clean := ""
	for ch in t:
		clean += ch if not ch in "\\/:*?\"<>|" else "-"
	clean = clean.strip_edges().left(60)
	if clean.is_empty():
		clean = "Not"
	return notes_dir() + "/" + clean + ".txt"


static func write_note(brain: Node, title: String, content: String, append: bool) -> Dictionary:
	if content.strip_edges().is_empty():
		return _out("Not metni boş.", "")  # i18n-skip
	var path := note_path(title)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var exists := FileAccess.file_exists(path)
	if exists and not append:
		var ok: bool = await brain.request_confirm(Lang.t("\"%s\" adında bir not zaten var. Üzerine yazayım mı? (Hayır dersen sonuna eklerim.)") % path.get_file().get_basename(), PackedStringArray())
		append = not ok
	var text := content.strip_edges()
	if exists and append:
		text = FileAccess.get_file_as_string(path).strip_edges() + "\n" + text
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return _out("Not yazılamadı.", Lang.t("Notu yazamadım."))  # i18n-skip
	f.store_string(text + "\n")
	f.close()
	var name := path.get_file().get_basename()
	return _out("Not kaydedildi: %s (Belgeler/%s)" % [name, NOTES_FOLDER],  # i18n-skip
		(Lang.t("\"%s\" notuna ekledim.") if exists and append else Lang.t("\"%s\" notunu kaydettim.")) % name)


static func read_note(title: String) -> Dictionary:
	var path := note_path(title)
	if not FileAccess.file_exists(path):
		# Ada benzeyen bir not var mı?
		var d := DirAccess.open(notes_dir())
		if d:
			for f in d.get_files():
				if f.to_lower().contains(title.to_lower().strip_edges()) and not title.strip_edges().is_empty():
					path = notes_dir() + "/" + f
					break
	if not FileAccess.file_exists(path):
		return _out("Böyle bir not yok.", Lang.t("Bu adla bir not bulamadım."))  # i18n-skip
	var text := FileAccess.get_file_as_string(path).strip_edges()
	return _out("Not '%s':\n%s" % [path.get_file().get_basename(), text.left(3000)], Lang.t("\"%s\" notunu okudum.") % path.get_file().get_basename())  # i18n-skip


static func list_notes() -> Dictionary:
	var d := DirAccess.open(notes_dir())
	var names: Array[String] = []
	if d:
		for f in d.get_files():
			if f.get_extension().to_lower() in ["txt", "md"]:
				names.append(f.get_basename())
	if names.is_empty():
		return _out("Hiç not yok.", Lang.t("Henüz hiç notun yok."))  # i18n-skip
	return _out("Notlar: " + ", ".join(names), Lang.t("%d not var: %s") % [names.size(), ", ".join(names.slice(0, 5))])  # i18n-skip


# --- Web sayfası

## Yerel ağ ve bu bilgisayarın adresleri okunmaz (yalnızca internetteki sayfalar).
static func is_public_url(url: String) -> bool:
	if not (url.begins_with("http://") or url.begins_with("https://")):
		return false
	var host := url.split("/")[2].to_lower() if url.split("/").size() > 2 else ""
	host = host.split("@")[-1].split(":")[0]
	if host.is_empty() or host == "localhost" or host.ends_with(".local") or host.begins_with("[") or not "." in host:
		return false
	if host.begins_with("127.") or host.begins_with("10.") or host.begins_with("192.168.") or host.begins_with("169.254.") or host.begins_with("0."):
		return false
	if host.begins_with("172."):
		var second := host.split(".")[1].to_int() if host.split(".").size() > 1 else 0
		if second >= 16 and second <= 31:
			return false
	return true


static func html_to_text(html: String) -> String:
	var t := html
	for tag in ["script", "style", "noscript", "svg", "head", "nav", "footer"]:
		t = RegEx.create_from_string("(?is)<%s\\b.*?</%s>" % [tag, tag]).sub(t, " ", true)
	t = RegEx.create_from_string("(?i)<(br|/p|/div|/li|/h[1-6])[^>]*>").sub(t, "\n", true)
	t = RegEx.create_from_string("(?s)<[^>]+>").sub(t, " ", true)
	for pair in [["&nbsp;", " "], ["&amp;", "&"], ["&quot;", "\""], ["&#39;", "'"], ["&lt;", "<"], ["&gt;", ">"]]:
		t = t.replace(pair[0], pair[1])
	t = RegEx.create_from_string("[ \\t\\r]+").sub(t, " ", true)
	t = RegEx.create_from_string("\\n\\s*\\n+").sub(t, "\n", true)
	return t.strip_edges()


static func read_web_page(brain: Node, url: String) -> Dictionary:
	var u := url.strip_edges()
	if not is_public_url(u):
		return _out("Yalnızca internetteki (http/https) sayfalar okunabilir.", Lang.t("Bu adresi okuyamam."))  # i18n-skip
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, u,
		PackedStringArray(["User-Agent: PatiDesktopPet", "Accept: text/html,text/plain"]), null, 15.0)
	if not res.ok:
		return _out("Sayfa okunamadı (%s)." % str(res.get("code", res.get("error", ""))), Lang.t("Sayfayı açamadım."))  # i18n-skip
	var text := html_to_text(str(res.text)).left(PAGE_CHARS)
	var host := u.split("/")[2]
	return _out("Sayfanın yazısı (%s):\n%s" % [host, text], Lang.t("%s sayfasını okudum.") % host)  # i18n-skip


# ------------------------------------------------------------------ Model kullanmadan

## Model araç çağırmasa da (ya da yapay zekâ kapalıyken) açık bir "aç" isteğini Pati kendisi yapar:
## "Spotify'ı aç", "YouTube'da lofi aç", "İndirilenler klasörünü aç", "google.com'u aç".
## Dönüş: söylenecek cümle ("" = anlaşılamadı).
static func quick_open(brain: Node, text: String) -> String:
	if not enabled() or not is_open_request(text):
		return ""
	var t := text.strip_edges().trim_suffix("?").trim_suffix(".").trim_suffix("!").strip_edges()
	# Fiil ve sonrasını at: "spotify'ı açar mısın" → "spotify'ı"
	var m := RegEx.create_from_string("(?i)^(.*?)\\s+(a[çc]\\S*|ba[şs]lat\\S*|[çc]al[ıi][şs]t[ıi]r\\S*|oynat\\S*)(\\s.*)?$").search(t)
	var target := ""
	if m != null:
		target = m.get_string(1)
	else:
		var m2 := RegEx.create_from_string("(?i)^(?:open|launch|play)\\s+(.+)$").search(t)
		if m2 == null:
			return ""
		target = m2.get_string(1)
	target = target.strip_edges()
	for lead in ["kuki", "nane", "pati", "lütfen", "hadi", "bana"]:  # i18n-skip
		if target.to_lower().begins_with(lead + " "):
			target = target.substr(lead.length() + 1).strip_edges()
	if target.is_empty():
		return ""
	# "YouTube'da lofi" → sitede arama
	var ms := RegEx.create_from_string("(?i)^([\\p{L}\\d.]+?)['’]?(?:da|de|ta|te|dan|den)\\s+(.+)$").search(target)
	if ms != null and SITES.has(ms.get_string(1).to_lower().trim_suffix(".com")):
		var q := _strip_object(ms.get_string(2))
		var r := open_website(ms.get_string(1), q, "")
		return str(r.summary)
	var obj := _strip_object(target)
	var label := root_label(obj)
	if not label.is_empty() and roots().has(label):
		return str(open_file(label).summary)
	var low := obj.to_lower()
	if SITE_HOMES.has(low.trim_suffix(".com")) and not BUILTIN_APPS.has(low):
		# Bilgisayarda aynı adlı program varsa (Spotify, Discord…) program açılır; yoksa site.
		var app := match_app(await installed_apps(brain), obj)
		if app.is_empty():
			return str(open_website(low, "", "").summary)
	if "." in low and not " " in low:
		return str(open_website("", "", low).summary)
	var r2: Dictionary = await open_app(brain, obj)
	return str(r2.summary)


## "spotify'ı", "hesap makinesini", "indirilenler klasörünü" → "spotify", "hesap makinesi", "indirilenler"
static func _strip_object(s: String) -> String:
	var t := s.strip_edges()
	for w in [" uygulamasını", " uygulamasini", " programını", " programini", " sitesini", " klasörünü", " klasörümü", " videosunu", " şarkısını"]:  # i18n-skip
		if t.to_lower().ends_with(w):
			t = t.substr(0, t.length() - w.length())
	t = RegEx.create_from_string("\\s+(?:[ıiuü]|y[ıiuü]|n[ıiuü])$").sub(t, "")   # "chrome u" → "chrome"
	var m := RegEx.create_from_string("^(.+?)['’](?:[ıiuü]|y[ıiuü]|n[ıiuü]|[ıiuü]n[ıiuü])$").search(t)
	if m != null:
		return m.get_string(1).strip_edges()
	# Ekin kesmesiz yazıldığı bilinen adlar: "hesap makinesini" → "hesap makinesi"
	var low := t.to_lower()
	for known: String in BUILTIN_APPS:
		if low == known + "ni" or low == known + "nı" or low == known + "yi" or low == known + "yı" or low == known + "i" or low == known + "ı":  # i18n-skip
			return known
	for label: String in ROOT_ALIASES:
		for a: String in ROOT_ALIASES[label]:
			if low.begins_with(a):
				return a
	return t


# ------------------------------------------------------------------ Modelsiz ajan

## Model bir iş yaptığını söylüyor mu? ("açtım", "düzenliyorum", "kaydettim"…)
static func claims_action(reply: String) -> bool:
	return RegEx.create_from_string("(?i)(a[çc]t[ıi]m|a[çc][ıi]ld[ıi]|a[çc][ıi]yorum|d[üu]zenl(edim|iyorum|endi)|kaydettim|kaydediyorum|yazd[ıi]m|yaz[ıi]yorum|ta[şs][ıi]d[ıi]m|ta[şs][ıi]yorum|buldum|ekledim|hallettim|tamamd[ıi]r|geri al[ıi]nd[ıi]|geri ald[ıi]m|sildim|kapatt[ıi]m|kapat[ıi]yorum)").search(tr_lower(reply)) != null  # i18n-skip


## Türkçe küçük harf: İ→i, I→ı (uzunluk değişmez; eşleşme yerleri asıl metinle aynı kalır).
static func tr_lower(s: String) -> String:
	return s.replace("İ", "i").replace("I", "ı").to_lower()


## "Not yaz: … Sonra 30 dakika sonra hatırlat" → iki adım. Yalnızca cümle başındaki ya da "ve"den
## sonraki "sonra" böler ("30 dakika sonra" bölünmez).
static func split_steps(text: String) -> PackedStringArray:
	var parts := RegEx.create_from_string("(?i)(?:[.,!;]\\s*(?:ve\\s+)?|\\s+ve\\s+)(?:sonra|ardından|ardindan)(?:\\s+(?:da|de))?\\s+").sub(text, "\u0001", true)
	var out := PackedStringArray()
	for p in parts.split("\u0001", false):
		if not p.strip_edges().is_empty():
			out.append(p.strip_edges())
	return out


## Yerel küçük modeller araç çağıramıyor (ör. Gemma 3): ajan isteklerini Pati kendisi anlar ve yapar.
## Bulut modellerinde de model aracı çağırmazsa yedek olarak kullanılır.
## Dönüş: söylenecek cümle ("" = hiçbir ajan adımı anlaşılamadı; normal sohbete devam edilir).
static func quick_agent(brain: Node, text: String) -> String:
	if not enabled():
		return ""
	var said: Array[String] = []
	var acted := false
	for step in split_steps(text):
		var r: String = await _quick_step(brain, step)
		if not r.is_empty():
			acted = true
		elif brain.has_method("_task_fallback"):
			r = brain._task_fallback(step)
			if r.is_empty():
				r = PetTools.quick_answer(brain, step)
		if not r.is_empty():
			said.append(r)
	return " ".join(said) if acted else ""


static func _emit(brain: Node, tool: String, summary: String) -> void:
	if brain.has_signal("tool_used"):
		brain.tool_used.emit(tool, summary)


static func _quick_step(brain: Node, step: String) -> String:
	var low := tr_lower(step)
	# Araştır ve nota yaz
	if ("araştır" in low or "arastir" in low) and RegEx.create_from_string("\\bnot").search(low) != null:  # i18n-skip
		return await _research_to_note(brain, step)
	# Notlar
	var note := await _note_step(brain, step, low)
	if not note.is_empty():
		return note
	# Klasör düzenle / geri al
	if "geri al" in low and ("düzen" in low or "taşı" in low or "dosya" in low or "klasör" in low or FileAccess.file_exists(UNDO_PATH)):  # i18n-skip
		var u: Dictionary = await undo_organize(brain)
		_emit(brain, "undo_organize", str(u.summary))
		return str(u.summary)
	var org := RegEx.create_from_string("(\\S+)\\s+(?:d[üu]zenle|toparla|topla)").search(low)
	if org != null:
		var label := root_label(org.get_string(1).split("'")[0])
		if label.is_empty():
			label = _label_in(low)
		if not label.is_empty():
			var o: Dictionary = await organize_folder(brain, label)
			_emit(brain, "organize_folder", str(o.summary))
			return str(o.summary)
	# Sitede arama: "Google'da hava durumu ara", "YouTube'da kedi videosu ara"
	var ss := site_search(step)
	if not ss.is_empty():
		var w: Dictionary = open_website(str(ss.site), str(ss.query), "")
		_emit(brain, "open_website", str(w.summary))
		return str(w.summary)
	# "İndirilenlerdeki ders notları dosyasını aç": klasörü değil dosyayı bul ve aç
	if is_open_request(step) and RegEx.create_from_string("(dosya|belge|\\.[a-z0-9]{2,4}(?![a-z0-9]))").search(low) != null \
			and RegEx.create_from_string("(^|\\s)(https?://|www\\.)|\\.(com|org|net|io|tr)(?![a-z])").search(low) == null:
		return _find_step(brain, step, low)
	# Dosya bul (ve aç)
	if RegEx.create_from_string("\\bbul").search(low) != null and RegEx.create_from_string("(dosya|belge|pdf|resim|foto|video|şarkı|müzik|\\.\\w{2,4}\\b)").search(low) != null:
		return _find_step(brain, step, low)
	# Program / site / klasör aç
	if is_open_request(step):
		var opened: String = await quick_open(brain, step)
		if not opened.is_empty():
			_emit(brain, "open", opened)
		return opened
	return ""


## "Google'da hava durumu ara" → {site: "google", query: "hava durumu"} (site bilinmiyorsa {})
static func site_search(text: String) -> Dictionary:
	var t := text.strip_edges().trim_suffix("?").trim_suffix(".").trim_suffix("!")
	for lead in ["kuki ", "nane ", "pati ", "lütfen "]:  # i18n-skip
		if tr_lower(t).begins_with(lead):
			t = t.substr(lead.length())
	var m := RegEx.create_from_string("(?i)^([\\p{L}\\d.]+?)(?:['’]|\\s)?(?:da|de|ta|te)\\s+(.+?)\\s+(?:ara\\S*|arat\\S*|bak\\S*)(?:\\s+m[ıi]s[ıi]n)?$").search(t)
	if m == null:
		return {}
	var site := tr_lower(m.get_string(1)).trim_suffix(".com")
	if not SITES.has(site):
		return {}
	return {"site": site, "query": m.get_string(2).strip_edges()}


## Metinde geçen kullanıcı klasörü ("indirilenler'deki" → İndirilenler)
static func _label_in(low: String) -> String:
	for w in low.replace("'", " ").replace("’", " ").split(" ", false):
		var l := root_label(w)
		if not l.is_empty():
			return l
	return ""


const FIND_STOP := ["bul", "bulur", "bulsana", "bulabilir", "musun", "misin", "mısın", "ve", "aç", "açar", "açsana", "son", "en",  # i18n-skip
	"bana", "benim", "kuki", "nane", "pati", "dosya", "dosyası", "dosyasını", "dosyayı", "dosyaları", "dosyalarını", "belgesini",  # i18n-skip
	"belgeyi", "klasöründeki", "klasörü", "klasörünü", "açar", "açsana", "mısın", "mısınız", "lütfen", "bir", "şu", "o", "indirdiğim", "deki", "daki", "teki", "taki"]  # i18n-skip


static func _find_step(brain: Node, step: String, low: String) -> String:
	var folder := _label_in(low)
	var words: Array[String] = []
	for w in low.replace("’", "'").split(" ", false):
		var base := w.split("'")[0].strip_edges(true, true).trim_suffix("?").trim_suffix(".").trim_suffix(",")
		if base.length() < 3 or base in FIND_STOP or not root_label(base).is_empty():
			continue
		for suf in ["ımı", "imi", "umu", "ümü", "mı", "mi", "yı", "yi", "nı", "ni"]:  # i18n-skip
			if base.ends_with(suf) and base.length() > suf.length() + 3:
				base = base.trim_suffix(suf)
				break
		words.append(base)
	var found := search_files(" ".join(words), folder)
	if found.is_empty() and words.size() > 1:
		found = search_files(words[0], folder)
	if found.is_empty():
		_emit(brain, "find_files", Lang.t("Bu adla bir dosya bulamadım."))
		return Lang.t("Bu adla bir dosya bulamadım.")
	var first := str(found[0].path)
	if is_open_request(step) or " aç" in low:  # i18n-skip
		var o := open_file(first)
		_emit(brain, "open_file", str(o.summary))
		if str(o.content).begins_with("Açıldı"):  # i18n-skip
			return Lang.t("%s dosyasını buldum ve açtım.") % first.get_file()
		return str(o.summary)
	var names: Array[String] = []
	for f: Dictionary in found.slice(0, 3):
		names.append(pretty(str(f.path)))
	var said := Lang.t("%d dosya buldum: %s") % [found.size(), ", ".join(names)]
	_emit(brain, "find_files", said)
	return said


## Notlar: "X diye bir not yaz: …", "X notuma … ekle", "notlarımda ne var", "X notunu oku"
static func _note_step(brain: Node, step: String, low: String) -> String:
	if "notlar" in low and RegEx.create_from_string("(ne var|neler|göster|listele|say)").search(low) != null:
		var l := list_notes()
		_emit(brain, "list_notes", str(l.summary))
		return str(l.summary)
	var rd := RegEx.create_from_string("^(.+?)\\s+notunu\\s+(?:oku|göster|aç)").search(low)
	if rd != null:
		var title := step.substr(rd.get_start(1), rd.get_end(1) - rd.get_start(1))
		var n := read_note(title)
		_emit(brain, "read_note", str(n.summary))
		if str(n.content).begins_with("Not '"):
			var body := str(n.content).split("\n", true, 1)
			return "%s %s" % [str(n.summary), body[1].replace("\n", ", ").left(240) if body.size() > 1 else ""]
		return str(n.summary)
	var title2 := ""
	var content := ""
	var append := false
	var wr := RegEx.create_from_string("^(.+?)\\s+(?:diye|adında|adlı|isimli)\\s+(?:bir\\s+)?not\\s+(?:yaz|al|oluştur|kaydet|tut)\\S*\\s*[:\\-–]?\\s*(.*)$").search(low)
	if wr != null:
		title2 = step.substr(wr.get_start(1), wr.get_end(1) - wr.get_start(1))
		content = step.substr(wr.get_start(2))
	else:
		var ap := RegEx.create_from_string("^(.+?)\\s+not(?:um)?(?:un)?a\\s+(.+?)\\s+(?:ekle|yaz)\\S*$").search(low)
		if ap != null:
			title2 = step.substr(ap.get_start(1), ap.get_end(1) - ap.get_start(1))
			content = step.substr(ap.get_start(2), ap.get_end(2) - ap.get_start(2))
			append = true
		else:
			var plain := RegEx.create_from_string("^(?:bir\\s+)?not\\s+(?:yaz|al|tut)\\S*\\s*[:\\-–]\\s*(.+)$").search(low)
			if plain != null:
				title2 = Lang.t("Hızlı notlar")
				content = step.substr(plain.get_start(1))
				append = true
	content = content.strip_edges()
	if title2.strip_edges().is_empty() or content.is_empty():
		return ""
	for lead in ["kuki ", "nane ", "pati ", "lütfen "]:  # i18n-skip
		if tr_lower(title2).begins_with(lead):
			title2 = title2.substr(lead.length())
	title2 = title2.strip_edges()
	title2 = title2.left(1).to_upper() + title2.substr(1)
	var w: Dictionary = await write_note(brain, title2, content, append)
	_emit(brain, "write_note", str(w.summary))
	return str(w.summary)


## "Fotosentezi internette araştır ve kısa bir özetini Fotosentez adlı nota yaz"
static func _research_to_note(brain: Node, step: String) -> String:
	var low := tr_lower(step)
	var cut := low.find("araştır")  # i18n-skip
	if cut < 0:
		cut = low.find("arastir")
	var topic_words: Array[String] = []
	for w in step.substr(0, cut).split(" ", false):
		var lw := tr_lower(w)
		if lw in ["internette", "webde", "kuki", "nane", "pati", "lütfen", "bana", "bir", "biraz"]:  # i18n-skip
			continue
		topic_words.append(w)
	if topic_words.is_empty():
		return ""
	topic_words[-1] = strip_object_suffix(topic_words[-1])
	var topic := " ".join(topic_words).strip_edges()
	var title := ""
	var nm := RegEx.create_from_string("(\\S+)\\s+(?:adl[ıi]|isimli|ad[ıi]nda)\\s+not").search(low)
	if nm != null:
		title = step.substr(nm.get_start(1), nm.get_end(1) - nm.get_start(1))
	else:
		var nm2 := RegEx.create_from_string("(\\S+)\\s+notuna").search(low)
		if nm2 != null:
			title = step.substr(nm2.get_start(1), nm2.get_end(1) - nm2.get_start(1))
	if title.is_empty():
		title = topic
	title = title.left(1).to_upper() + title.substr(1)
	if not WebSearch.local_enabled():
		return Lang.t("İnternette arama kapalı (Ayarlar → Yapay zekâ).")
	var r: Dictionary = await WebSearch.search(brain, topic)
	_emit(brain, "web_search", WebSearch.summary(r))
	if not r.get("ok", false) or (r.get("sonuclar", []) as Array).is_empty():
		return Lang.t("%s hakkında bir şey bulamadım.") % topic
	var first: Dictionary = r.sonuclar[0]
	var text := "%s\n%s\n%s: %s" % [str(first.baslik), str(first.ozet), Lang.t("Kaynak"), str(first.adres)]
	var w: Dictionary = await write_note(brain, title, text, false)
	_emit(brain, "write_note", str(w.summary))
	if str(w.content).begins_with("Not kaydedildi"):
		return Lang.t("%s hakkında araştırdım ve \"%s\" notuna yazdım.") % [str(first.baslik), title]
	return str(w.summary)


## "Fotosentezi" → "Fotosentez", "Ankara'yı" → "Ankara" (belirtme hâli eki).
static func strip_object_suffix(word: String) -> String:
	var w := word.strip_edges()
	if "'" in w or "’" in w:
		return w.replace("’", "'").split("'")[0]
	var low := tr_lower(w)
	const VOWELS := "aeıioöuü"  # i18n-skip
	for suf in ["yı", "yi", "yu", "yü"]:  # i18n-skip
		if low.ends_with(suf) and low.length() > 4 and VOWELS.contains(low[low.length() - 3]):
			return w.left(w.length() - 2)
	for suf in ["ı", "i", "u", "ü"]:  # i18n-skip
		if low.ends_with(suf) and low.length() > 4 and not VOWELS.contains(low[low.length() - 2]):
			return w.left(w.length() - 1)
	return w

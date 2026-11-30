class_name Updater
extends RefCounted
## Kurulum programıyla kurulmuş Pati'yi kendi kendine günceller (yalnızca Windows).
##
## Akış: kullanıcı menüden "Güncelle"ye basar → yeni sürümün kurulum dosyası GitHub'dan indirilir →
## SHA-256 özeti GitHub'ın verdiği özetle karşılaştırılır (uymazsa dosya silinir, hiçbir şey çalışmaz) →
## kurulum sessizce başlatılır, Pati kapanır, kurulum bitince Pati yeniden açılır.
## Zip ile kurulmuş Pati'de bu yapılmaz; sürüm sayfası açılır.

## Kurulum dosyası yalnızca bu adresle başlıyorsa indirilir. Testlerde sahte sunucuya çevrilir.
static var DOWNLOAD_PREFIX := "https://github.com/D3XSIM/pati-desktop-pet/releases/download/"

const DOWNLOAD_DIR := "user://update"
const MAX_SIZE := 300 * 1024 * 1024
const TIMEOUT := 600.0
## Inno Setup seçenekleri: sessiz kurulum, soru sorma, yeniden başlatma; /relaunch=1 bitince Pati'yi açar.
const SETUP_ARGS := ["/SILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/relaunch=1"]


## Pati kurulum programıyla mı kuruldu? (exe'nin yanında Inno Setup kaldırıcısı var mı)
static func is_installed() -> bool:
	if OS.get_name() != "Windows" or OS.has_feature("editor"):
		return false
	return FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join("unins000.exe"))


## Bu sürüm bilgisiyle kendi kendine güncelleme yapılabilir mi?
static func can_self_update(info: Dictionary) -> bool:
	return is_installed() and allowed_url(str(info.get("setup_url", ""))) \
		and _is_sha256(str(info.get("setup_sha256", "")))


static func allowed_url(url: String) -> bool:
	return url.begins_with(DOWNLOAD_PREFIX) and not ".." in url and url.to_lower().ends_with(".exe")


## Kurulum dosyasını indirir ve doğrular. Dönüş: {ok, path (mutlak yol)} ya da {ok: false, error}
static func download(parent: Node, info: Dictionary) -> Dictionary:
	var url := str(info.get("setup_url", ""))
	var sha := str(info.get("setup_sha256", "")).to_lower()
	if not allowed_url(url):
		return {"ok": false, "error": Lang.t("Güncelleme adresi beklenen yerde değil, indirmedim.")}
	if not _is_sha256(sha):
		return {"ok": false, "error": Lang.t("GitHub dosyanın özetini vermedi, güvenli olmadığı için indirmedim.")}
	DirAccess.make_dir_recursive_absolute(DOWNLOAD_DIR)
	var path := ProjectSettings.globalize_path(DOWNLOAD_DIR.path_join(url.get_file()))
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	http.use_threads = true
	http.download_file = path
	http.body_size_limit = MAX_SIZE
	parent.add_child(http)
	var err := http.request(url, PackedStringArray(["User-Agent: " + UpdateCheck.USER_AGENT]))
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": Lang.t("İndirme başlatılamadı (%s).") % error_string(err)}
	var out: Array = await http.request_completed
	http.queue_free()
	var result: int = out[0]
	var code: int = out[1]
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		_remove(path)
		var why := "HTTP %d" % code if result == HTTPRequest.RESULT_SUCCESS else str(result)
		return {"ok": false, "error": Lang.t("Yeni sürüm indirilemedi (%s).") % why}
	if FileAccess.get_sha256(path).to_lower() != sha:
		_remove(path)
		return {"ok": false, "error": Lang.t("İndirilen dosya doğrulanamadı (özet tutmuyor), sildim.")}
	return {"ok": true, "path": path}


## Doğrulanmış kurulum dosyasını başlatır. Dönüş: süreç numarası (-1 = başlatılamadı).
static func launch(path: String) -> int:
	return OS.create_process(path, PackedStringArray(SETUP_ARGS))


## Önceki güncellemeden kalan kurulum dosyalarını siler (açılışta çağrılır).
static func cleanup() -> void:
	var dir := DirAccess.open(DOWNLOAD_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		if f.to_lower().ends_with(".exe"):
			dir.remove(f)


static func _is_sha256(s: String) -> bool:
	return s.length() == 64 and s.is_valid_hex_number()


static func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

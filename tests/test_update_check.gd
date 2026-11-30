extends TestCase
## Güncelleme denetimi (GitHub Releases). Gerçek internete çıkılmaz: GitHub sahte sunucudan taklit edilir.

const MOCK_ROOT := "http://127.0.0.1:8765"


func test_is_newer() -> void:
	assert_true(UpdateCheck.is_newer("v1.1.0", "1.0.0"))
	assert_true(UpdateCheck.is_newer("1.0.10", "1.0.9"), "sayısal karşılaştırma, metin değil")
	assert_true(UpdateCheck.is_newer("1.2", "1.1.9"))
	assert_true(UpdateCheck.is_newer("v2.0.0-beta.1", "v1.9.9"))
	assert_true(UpdateCheck.is_newer("1.1.0", "1.1.0-beta"), "kararlı sürüm ön sürümden yenidir")
	assert_true(UpdateCheck.is_newer("1.1.0-beta.10", "1.1.0-beta.2"))
	assert_false(UpdateCheck.is_newer("1.0.0", "1.0.0"))
	assert_false(UpdateCheck.is_newer("v1.0.0", "1.0"))
	assert_false(UpdateCheck.is_newer("1.1.0-beta", "1.1.0"))
	assert_false(UpdateCheck.is_newer("1.0.0", "1.1.0"))
	assert_false(UpdateCheck.is_newer("1.0.0+build5", "1.0.0"), "derleme bilgisi yok sayılır")
	assert_false(UpdateCheck.is_newer("", "1.0.0"))


func test_current_version() -> void:
	var v := UpdateCheck.current_version()
	assert_eq(v, str(ProjectSettings.get_setting("application/config/version")))
	assert_true(RegEx.create_from_string("^\\d+\\.\\d+").search(v) != null, v)


func _server_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, MOCK_ROOT + "/v1/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		print("    (sahte sunucu kapalı, güncelleme HTTP testleri atlandı)")
		assert_true(true)
	return res.ok


func test_latest_against_mock() -> void:
	if not await _server_up():
		return
	var old := UpdateCheck.API_URL
	UpdateCheck.API_URL = MOCK_ROOT + "/gh"
	var r: Dictionary = await UpdateCheck.latest(Brain)
	assert_true(r.ok, str(r))
	assert_eq(r.version, "1.1.0", "baştaki v atılır")
	assert_eq(r.name, "Pati 1.1.0")
	assert_eq(r.url, "https://github.com/D3XSIM/pati-desktop-pet/releases/tag/v1.1.0")
	assert_true(UpdateCheck.is_newer(r.version, "1.0.0"))
	var missing: Dictionary = await UpdateCheck.latest(Brain, "kimse/yok")
	assert_false(missing.ok)
	assert_true("yayımlanmış" in str(missing.error), str(missing))
	UpdateCheck.API_URL = old
	assert_eq(UpdateCheck.API_URL, "https://api.github.com")


func test_setup_asset() -> void:
	var assets := [
		{"name": "Pati-v1.2.0-windows.zip", "browser_download_url": "https://x/zip", "digest": "sha256:" + "a".repeat(64)},
		{"name": "Pati-v1.2.0-windows-setup.exe", "size": 1234, "digest": "sha256:" + "AB".repeat(32),
			"browser_download_url": "https://github.com/D3XSIM/pati-desktop-pet/releases/download/v1.2.0/Pati-v1.2.0-windows-setup.exe"},
	]
	var a := UpdateCheck.setup_asset(assets)
	assert_eq(a.setup_url, "https://github.com/D3XSIM/pati-desktop-pet/releases/download/v1.2.0/Pati-v1.2.0-windows-setup.exe")
	assert_eq(a.setup_sha256, "ab".repeat(32), "özet küçük harfe çevrilir, sha256: öneki atılır")
	assert_eq(a.setup_size, 1234)
	assert_eq(UpdateCheck.setup_asset([{"name": "Pati-windows-setup.exe", "digest": null, "browser_download_url": "u"}]).setup_sha256, "",
		"özeti olmayan dosya")
	assert_true(UpdateCheck.setup_asset([]).is_empty())
	assert_true(UpdateCheck.setup_asset(null).is_empty())


func test_updater_rules() -> void:
	assert_true(Updater.allowed_url("https://github.com/D3XSIM/pati-desktop-pet/releases/download/v1.2.0/Pati-v1.2.0-windows-setup.exe"))
	assert_false(Updater.allowed_url("https://github.com/baskasi/pati/releases/download/v1/Pati-windows-setup.exe"), "başka depo")
	assert_false(Updater.allowed_url("https://evil.example/D3XSIM/pati-desktop-pet/releases/download/x.exe"))
	assert_false(Updater.allowed_url("https://github.com/D3XSIM/pati-desktop-pet/releases/download/v1/../../x.exe"))
	assert_false(Updater.allowed_url("https://github.com/D3XSIM/pati-desktop-pet/releases/download/v1/Pati.zip"), "yalnızca exe")
	assert_false(Updater.is_installed(), "testler editörden/kaynaktan çalışır, kurulum yok")
	var info := {"setup_url": "https://github.com/D3XSIM/pati-desktop-pet/releases/download/v1/Pati-windows-setup.exe",
		"setup_sha256": "a".repeat(64)}
	assert_false(Updater.can_self_update(info), "kurulu değilken kendi kendine güncelleme yok")
	assert_true(Updater.SETUP_ARGS.has("/relaunch=1"))


func test_download_against_mock() -> void:
	if not await _server_up():
		return
	var old_api := UpdateCheck.API_URL
	var old_prefix := Updater.DOWNLOAD_PREFIX
	UpdateCheck.API_URL = MOCK_ROOT + "/gh"
	Updater.DOWNLOAD_PREFIX = MOCK_ROOT + "/gh/download/"
	var r: Dictionary = await UpdateCheck.latest(Brain, "D3XSIM/kurulumlu")
	assert_true(r.ok, str(r))
	assert_eq(r.version, "9.9.9")
	assert_true(str(r.setup_url).ends_with("/gh/download/Pati-v9.9.9-windows-setup.exe"), str(r.setup_url))
	assert_eq(str(r.setup_sha256).length(), 64)
	# Doğru özet: indirilir (yönlendirme izlenir) ve doğrulanır
	var d: Dictionary = await Updater.download(Brain, r)
	assert_true(d.ok, str(d))
	if d.ok:
		assert_true(FileAccess.file_exists(d.path))
		assert_eq(FileAccess.get_sha256(d.path), r.setup_sha256)
	# Yanlış özet: dosya silinir
	var bad := r.duplicate()
	bad.setup_sha256 = "0".repeat(64)
	var b: Dictionary = await Updater.download(Brain, bad)
	assert_false(b.ok)
	assert_true("doğrulanamadı" in str(b.error), str(b))
	assert_false(FileAccess.file_exists(ProjectSettings.globalize_path(Updater.DOWNLOAD_DIR.path_join("Pati-v9.9.9-windows-setup.exe"))))
	# Özet yoksa hiç indirilmez; izinsiz adres de indirilmez
	var no_sha := r.duplicate()
	no_sha.setup_sha256 = ""
	assert_false((await Updater.download(Brain, no_sha)).ok)
	Updater.DOWNLOAD_PREFIX = old_prefix
	assert_false((await Updater.download(Brain, r)).ok, "gerçek önek dışındaki adres reddedilir")
	# Açılışta eski kurulum dosyaları temizlenir
	var f := FileAccess.open(Updater.DOWNLOAD_DIR.path_join("eski-setup.exe"), FileAccess.WRITE)
	f.store_string("x")
	f.close()
	Updater.cleanup()
	assert_false(FileAccess.file_exists(Updater.DOWNLOAD_DIR.path_join("eski-setup.exe")))
	UpdateCheck.API_URL = old_api

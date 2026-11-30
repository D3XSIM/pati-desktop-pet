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

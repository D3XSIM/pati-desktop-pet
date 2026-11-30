class_name UpdateCheck
extends RefCounted
## Yeni sürüm denetimi (GitHub Releases; anahtar gerekmez).
## Yalnızca en son yayımlanan sürümün bilgisi okunur; hiçbir şey indirilmez.
## Testlerde adres sahte sunucuya çevrilir (API_URL).

static var API_URL := "https://api.github.com"

const DEFAULT_REPO := "D3XSIM/pati-desktop-pet"
const USER_AGENT := "PatiDesktopPet"
const TIMEOUT := 10.0


## En son sürüm. Dönüş: {ok, version ("1.1.0"), url (sürüm sayfası), name} ya da {ok: false, error}
static func latest(brain: Node, repo := DEFAULT_REPO) -> Dictionary:
	var url := "%s/repos/%s/releases/latest" % [API_URL.trim_suffix("/"), repo.strip_edges()]
	var headers := PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: " + USER_AGENT])
	var res: Dictionary = await brain.request_json(HTTPClient.METHOD_GET, url, headers, null, TIMEOUT)
	if not res.ok:
		var code := int(res.get("code", 0))
		var why := str(res.get("error", ""))
		if code == 404:
			return {"ok": false, "error": Lang.t("Henüz yayımlanmış bir sürüm yok.")}
		if code == 403 or code == 429:
			why = Lang.t("GitHub istek sınırı doldu, biraz sonra dene")
		elif code != 0:
			why = "HTTP %d" % code
		return {"ok": false, "error": Lang.t("Güncelleme denetlenemedi (%s).") % why}
	var data: Variant = res.data
	if typeof(data) != TYPE_DICTIONARY or str(data.get("tag_name", "")).is_empty():
		return {"ok": false, "error": Lang.t("GitHub beklenmedik bir yanıt verdi.")}
	var version := _strip_v(str(data.tag_name))
	var name := str(data.get("name", "")) if data.get("name") != null else ""
	var out := {"ok": true, "version": version, "url": str(data.get("html_url", "")),
		"name": name if not name.is_empty() else version, "setup_url": "", "setup_sha256": "", "setup_size": 0}
	out.merge(setup_asset(data.get("assets", [])), true)
	return out


## Sürümün Windows kurulum dosyası (…-windows-setup.exe). GitHub her dosya için SHA-256 özeti
## ("digest": "sha256:…") verir; indirilen dosya bununla doğrulanır. Dönüş: {setup_url, setup_sha256, setup_size}
static func setup_asset(assets: Variant) -> Dictionary:
	if typeof(assets) != TYPE_ARRAY:
		return {}
	for a: Variant in assets:
		if typeof(a) != TYPE_DICTIONARY:
			continue
		var asset_name := str(a.get("name", "")).to_lower()
		if not asset_name.ends_with("-windows-setup.exe"):
			continue
		var digest := str(a.get("digest", "")) if a.get("digest") != null else ""
		var sha := digest.substr(7).to_lower() if digest.begins_with("sha256:") else ""
		return {"setup_url": str(a.get("browser_download_url", "")), "setup_sha256": sha,
			"setup_size": int(a.get("size", 0))}
	return {}


## Uygulamanın kendi sürümü (project.godot → application/config/version).
static func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## latest, current'tan yeni mi? Anlamsal sürüm karşılaştırması; baştaki "v" yok sayılır.
## Ön sürüm (1.1.0-beta) aynı numaralı kararlı sürümden eskidir.
static func is_newer(latest_version: String, current: String) -> bool:
	if latest_version.strip_edges().is_empty():
		return false
	var a := _parse(latest_version)
	var b := _parse(current)
	var an: Array[int] = a.nums
	var bn: Array[int] = b.nums
	for i in maxi(an.size(), bn.size()):
		var x := an[i] if i < an.size() else 0
		var y := bn[i] if i < bn.size() else 0
		if x != y:
			return x > y
	var ap: String = a.pre
	var bp: String = b.pre
	if ap == bp:
		return false
	if ap.is_empty():
		return true     # 1.1.0 > 1.1.0-beta
	if bp.is_empty():
		return false
	return ap.naturalnocasecmp_to(bp) > 0


static func _strip_v(v: String) -> String:
	var s := v.strip_edges()
	return s.substr(1) if s.begins_with("v") or s.begins_with("V") else s


static func _parse(v: String) -> Dictionary:
	var s := _strip_v(v)
	var cut := s.find("+")      # derleme bilgisi karşılaştırmaya girmez
	if cut >= 0:
		s = s.left(cut)
	var pre := ""
	cut = s.find("-")
	if cut >= 0:
		pre = s.substr(cut + 1)
		s = s.left(cut)
	var nums: Array[int] = []
	for p in s.split("."):
		nums.append(p.to_int())
	while nums.size() < 3:
		nums.append(0)
	return {"nums": nums, "pre": pre}

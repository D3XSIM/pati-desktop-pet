class_name Activity
extends RefCounted
## Kullanıcının o an ne yaptığını tahmin eder: müzik dinliyor, okuyor, kod yazıyor, video izliyor,
## bilgisayardan uzaklaşmış... Girdi, ActivityWatcher'ın her ~2 saniyede verdiği örnektir:
##   {title: "Kara delik - Vikipedi — Mozilla Firefox", proc: "firefox", idle: 3, peak: 0.0, music_app: false}
##
## Gizlilik: pencere başlıkları yalnızca bellekte, bu sınıfın içinde değerlendirilir. Hiçbir yere
## yazılmaz, kaydedilmez, modele gönderilmez. Modele en fazla etkinliğin adı ("müzik dinliyor") gider.

const NONE := "none"
const MUSIC := "music"
const VIDEO := "video"
const READING := "reading"
const CODING := "coding"
const AWAY := "away"

const AWAY_SECONDS := 300          # 5 dakika hiç fare/klavye yoksa "uzaklaştı"
const SOUND_LEVEL := 0.015         # bu seviyenin üstü "ses çalıyor"
const STABLE_SAMPLES := 2          # bir etkinlik en az bu kadar örnek sürerse kabul edilir

const BROWSERS := ["chrome", "msedge", "firefox", "opera", "brave", "vivaldi", "arc", "yandex", "safari"]
const MUSIC_APPS := ["spotify", "itunes", "applemusic", "foobar2000", "aimp", "winamp", "musicbee", "tidal",
	"deezer", "amazon music", "musicbee", "groove", "music.ui", "rhythmbox", "audacious"]
const VIDEO_APPS := ["vlc", "mpc-hc", "mpc-hc64", "mpv", "potplayer", "potplayermini64", "netflix", "wmplayer",
	"video.ui", "obs64", "kmplayer"]
const CODE_APPS := ["code", "code - insiders", "cursor", "devenv", "idea64", "pycharm64", "rider64", "webstorm64",
	"clion64", "goland64", "studio64", "sublime_text", "notepad++", "windowsterminal", "wt", "powershell", "pwsh",
	"cmd", "godot", "unity", "zed", "nvim", "vim", "atom", "android studio"]
const READ_APPS := ["acrobat", "acrord32", "sumatrapdf", "foxitpdfreader", "foxitreader", "winword", "kindle",
	"calibre", "obsidian", "notion", "onenote", "evince", "okular", "zotero"]

const MUSIC_WORDS := ["spotify", "youtube music", "soundcloud", "deezer", "apple music", "tidal", "müzik", "music",
	"şarkı", "song", "playlist", "çalma listesi", "official audio", "official video", "lyrics", "şarkı sözleri",
	"remix", "radio", "radyo", "♪", "♫", "feat.", "ft."]
const VIDEO_WORDS := ["youtube", "netflix", "twitch", "prime video", "disney+", "blutv", "exxen", "puhu",
	"film", "dizi", "izle", "bölüm", "episode", "trailer", "fragman", "vimeo", "dailymotion"]
const READ_WORDS := ["wikipedia", "vikipedi", "medium", "makale", "article", "haber", "news", "blog", "docs",
	"documentation", "dokümantasyon", ".pdf", "ekşi", "dergi", "wiki", "rehber", "guide", "tutorial", "nasıl yapılır",
	"substack", "reddit", "stack overflow", "readme", "kitap", "book"]

var current := NONE
var _candidate := NONE
var _candidate_count := 0
var _peaks: Array[float] = []


## Tek bir örnekten etkinlik tahmini (geçmişe bakmadan).
static func classify(sample: Dictionary, sound_on: bool) -> String:
	var title := str(sample.get("title", "")).to_lower()
	var proc := str(sample.get("proc", "")).to_lower().trim_suffix(".exe")
	if int(sample.get("idle", 0)) >= AWAY_SECONDS:
		return AWAY
	var music_app := bool(sample.get("music_app", false)) or proc in MUSIC_APPS
	if sound_on:
		if music_app or _has_any(title, MUSIC_WORDS):
			return MUSIC
		if proc in VIDEO_APPS or _has_any(title, VIDEO_WORDS):
			return VIDEO
	if proc in CODE_APPS or proc.begins_with("godot"):
		return CODING
	if proc in READ_APPS:
		return READING
	if proc in BROWSERS and _has_any(title, READ_WORDS) and not _has_any(title, VIDEO_WORDS):
		return READING
	return NONE


static func _has_any(text: String, words: Array) -> bool:
	for w: String in words:
		if w in text:
			return true
	return false


## Yeni örneği işler. Kararlı etkinlik değiştiyse yeni etkinliği, değişmediyse "" döndürür.
## Ses kısa bir an susunca (şarkı arası) müzik bitmiş sayılmasın diye son 3 örneğe bakılır;
## kısa bir bildirim sesi de müzik sanılmasın diye etkinlik en az 2 örnek sürmelidir.
func feed(sample: Dictionary) -> String:
	_peaks.append(float(sample.get("peak", 0.0)))
	while _peaks.size() > 3:
		_peaks.pop_front()
	var loud := 0
	for p in _peaks:
		if p >= SOUND_LEVEL:
			loud += 1
	var guess := classify(sample, loud >= 1)
	if guess == _candidate:
		_candidate_count += 1
	else:
		_candidate = guess
		_candidate_count = 1
	# "Uzaklaştı" ve geri dönüş hemen kabul edilir; diğerleri biraz beklenir.
	var needed := 1 if guess == AWAY or current == AWAY else STABLE_SAMPLES
	if _candidate != current and _candidate_count >= needed:
		current = _candidate
		return current
	return ""


## Modele verilecek kısa açıklama (yalnızca etkinliğin adı; başlık ya da uygulama adı yok).
# i18n-skip-begin (modele gider)
static func describe(activity: String) -> String:
	return {
		MUSIC: "Kullanıcı şu an müzik dinliyor.",
		VIDEO: "Kullanıcı şu an video izliyor.",
		READING: "Kullanıcı şu an bir şey okuyor (makale, belge ya da sayfa).",
		CODING: "Kullanıcı şu an kod yazıyor.",
		AWAY: "Kullanıcı bir süredir bilgisayarın başında değildi.",
	}.get(activity, "")
# i18n-skip-end

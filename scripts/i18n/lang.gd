class_name Lang
extends RefCounted
## Arayüz dili: Türkçe (kaynak metinler) ya da İngilizce.
##
## Kaynak metinler kodda Türkçedir; İngilizceleri scripts/i18n/en_strings.gd içindeki EN
## sözlüğündedir (anahtar = Türkçe metin). İngilizce açıkken sözlük bir Godot Translation
## kaynağı olarak TranslationServer'a eklenir; böylece Label/Button/PopupMenu gibi
## kontrollerin sabit metinleri kendiliğinden çevrilir. Biçimlenen ("%d dakika") ya da
## kendiliğinden çevrilmeyen yollardan gösterilen metinler çağrıldıkları yerde Lang.t() ile sarılır.
##
## Ayar: Settings.g("language") = "auto" | "tr" | "en"
##   auto: işletim sisteminin dili Türkçeyse Türkçe, değilse İngilizce.
## setup() çağrılana kadar dil Türkçedir (testler bu yüzden Türkçe çalışır).

const LANGUAGES := ["auto", "tr", "en"]

static var _code := "tr"
static var _translation: Translation = null
static var _added := false


## Kaydedilmiş ayara göre dili kurar. main.gd _ready'de, arayüz kurulmadan önce çağrılır.
## override boş değilse ("tr"/"en") ayar yerine o kullanılır (geliştirici seçeneği --lang).
static func setup(override := "") -> void:
	var wanted := override if not override.is_empty() else str(Settings.g("language"))
	set_language(wanted)


## "auto" | "tr" | "en" → "tr" | "en"
static func resolve(code: String) -> String:
	match code:
		"tr", "en":
			return code
	return "tr" if OS.get_locale_language() == "tr" else "en"


## Dili hemen uygular (kaydetmez). Açık kontrollerin sabit metinleri hemen değişir.
static func set_language(code: String) -> void:
	_code = resolve(code)
	if _code == "en":
		if not _added:
			TranslationServer.add_translation(_get_translation())
			_added = true
		TranslationServer.set_locale("en")
	else:
		# Türkçede çeviri kaynağı tamamen kaldırılır: yoksa Godot "en" yedek diline düşüp
		# metinleri yine İngilizceye çevirebilir.
		if _added:
			TranslationServer.remove_translation(_get_translation())
			_added = false
		TranslationServer.set_locale("tr")


static func current() -> String:
	return _code


static func is_en() -> bool:
	return _code == "en"


## İngilizce açıksa ve çevirisi varsa İngilizcesini, değilse metnin kendisini verir.
static func t(text: String) -> String:
	if _code != "en":
		return text
	return str(EnStrings.EN.get(text, text))


## Paketin dile göre alanı: İngilizcede önce "<key>_en" (ör. phrases_en), yoksa Türkçesi.
static func pack_value(pack: Dictionary, key: String, fallback: Variant = null) -> Variant:
	if _code == "en":
		var en: Variant = pack.get(key + "_en")
		if en != null and not (en is String and (en as String).is_empty()) \
				and not (en is Dictionary and (en as Dictionary).is_empty()):
			return en
	return pack.get(key, fallback)


static func _get_translation() -> Translation:
	if _translation == null:
		_translation = Translation.new()
		_translation.locale = "en"
		for key: String in EnStrings.EN:
			_translation.add_message(key, EnStrings.EN[key])
	return _translation

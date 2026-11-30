class_name Emotion
extends RefCounted
## Kullanıcının mesajındaki duyguyu basit bir kelime listesiyle tahmin eder.
## Model gerektirmez, anında çalışır. Üç işe yarar:
##   1) Modele ipucu verir ("kullanıcı üzgün, ona üzüldüğünü göster")
##   2) Küçük modeller hep "idle" seçtiğinde ya da üzücü habere "dance" dediğinde hareketi düzeltir
##   3) Yapay zekâ kapalıyken bile Pati duyguya uygun tepki verir
## Kelimeler kök olarak yazılır: "üzül" hem "üzüldüm" hem "üzülüyorum" ile eşleşir.

const NEUTRAL := "neutral"

## duygu -> [hareket, ruh hâli etkisi]
const REACTIONS := {
	"sad": ["sad", 0],          # kullanıcı üzgün: Pati de üzülür
	"hurt": ["sad", -1],        # Pati'ye kırıcı bir şey söylendi
	"angry": ["sad", 0],        # kullanıcı sinirli: Pati endişelenir
	"scared": ["surprised", 0],
	"surprised": ["surprised", 0],
	"love": ["love", 1],
	"happy": ["happy", 1],
	"excited": ["jump", 1],
	"party": ["dance", 1],
	"tired": ["sleepy", 0],
}

## Eşitlikte hangisi kazanır (önce gelen). Üzücü şeyler neşeli kelimelerden önce gelir:
## "doğum günümde yalnızdım" üzgün sayılmalı.
const PRIORITY := ["hurt", "sad", "angry", "scared", "love", "surprised", "excited", "party", "happy", "tired"]

## Kelime kökleri. Kelimenin başı köke uyarsa sayılır; "=" ile başlayanlar tam kelime olmalı
## ("=sad" İngilizce sad, ama Türkçe "sadece" değil). Boşluklu olanlar kalıptır.
const STEMS := {
	"sad": ["üzgün", "üzül", "üzücü", "üzüyor", "ağla", "ağlıyor", "mutsuz", "berbat", "yalnız", "öldü",
		"ölmüş", "vefat", "kaybett", "kaybetti", "hastayım", "hastalan", "ayrıldı", "ayrıldık", "terk",
		"kırıldım", "kırgın", "moralim", "depres", "hüzün", "hüzünl", "keder", "özledim", "özlüyorum",
		"kovuldum", "atıldım", "unuttu", "başarısız", "perişan", "kötüyüm", "kötü hissed", "acı çek", "canım sıkıl", "canım sıkkın", "=sad", "cry",
		"crying", "lonely", "depressed", "upset", "died", "miss"],
	"hurt": ["aptal", "salak", "gerizekal", "sevmiyorum", "çirkin", "kötüsün", "nefret ediyorum senden",
		"senden nefret", "işe yaramaz", "=sus", "stupid", "hate you", "ugly"],
	"angry": ["sinir", "kızgın", "kızdım", "öfke", "nefret", "deliriyorum", "angry", "mad at"],
	"scared": ["kork", "ürk", "kabus", "endişe", "kaygı", "scared", "afraid"],
	"surprised": ["şaşır", "inanamıyorum", "inanılmaz", "vay", "cidden", "oha", "wow", "omg"],
	"love": ["seviyorum", "seviyom", "sevgi", "sevimli", "tatlısın", "tatlış", "canım", "aşk", "öpücük",
		"öperim", "sarıl", "çok iyisin", "love", "cute"],
	"happy": ["mutlu", "sevin", "harika", "süper", "mükemmel", "kazand", "başard", "geçtim", "müthiş",
		"güzel haber", "iyi haber", "tatil", "doğum gün", "teşekkür", "sağ ol", "haha", "ahah", "hehe",
		"=yay", "happy", "great", "awesome", "passed", "thanks"],
	"excited": ["yaşasın", "heyecan", "sabırsız", "oyun oyna", "koşalım", "zıpla", "excited"],
	"party": ["dans", "şarkı", "müzik", "parti", "eğlen", "kutla", "dance", "music", "party"],
	"tired": ["yorgun", "yoruldum", "uykum", "uyuyacağım", "uyumaya", "iyi geceler", "bitkin", "esni",
		"tired", "sleepy", "good night"],
}

const NEGATIONS_AFTER := ["değil", "degil"]       # Türkçe: "mutlu değilim"
const NEGATIONS_BEFORE := ["not", "dont", "don't", "never"]   # İngilizce: "not happy"

## Yapay zekâ kapalıyken söylenecek kısa cümleler.
const LINES := {
	"sad": ["Buna çok üzüldüm... Yanındayım.", "Gel sarılalım, geçecek.", "Ah... Ben hep buradayım."],
	"hurt": ["Ama ben seni seviyorum...", "Hıh, biraz kırıldım.", "Neden öyle diyorsun ki..."],
	"angry": ["Sakin ol, ben yanındayım.", "Derin bir nefes alalım mı?", "Kim kızdırdı seni?"],
	"scared": ["Korkma, ben buradayım!", "Yanında ben varım.", "Birlikte korkmayız."],
	"surprised": ["Vay canına!", "Gerçekten mi?!", "İnanamıyorum!"],
	"love": ["Ben de seni çok seviyorum!", "Kalbim pır pır ediyor!", "Sen de çok tatlısın!"],
	"happy": ["Yaşasın, çok sevindim!", "Harika haber!", "Seninle sevinmek çok güzel!"],
	"excited": ["Hadi hadi hadi!", "Çok heyecanlıyım!", "Ben hazırım!"],
	"party": ["Dans zamanı!", "Müziği aç!", "Parti başlasın!"],
	"tired": ["Biraz dinlenmelisin.", "Hadi beraber kestirelim.", "İyi uykular..."],
}

## Modelin cevabına eklenecek ipucu (duygunun Türkçe adı ve beklenen tavır).
const HINTS := {
	"sad": "Kullanıcı üzgün ya da üzücü bir şey anlattı. Sen de üzül, ona yanında olduğunu söyle. Şaka yapma. action: sad",
	"hurt": "Kullanıcı sana kırıcı bir şey söyledi. Kırıldığını sevimli bir dille söyle. action: sad, mood: -1",
	"angry": "Kullanıcı sinirli. Onu sakinleştir, yanında ol. action: sad",
	"scared": "Kullanıcı korkuyor ya da endişeli. Onu cesaretlendir. action: surprised",
	"surprised": "Kullanıcı şaşırtıcı bir şey anlattı. Sen de şaşır. action: surprised",
	"love": "Kullanıcı sana sevgi gösterdi. Sevgiyle karşılık ver. action: love, mood: 1",
	"happy": "Kullanıcı mutlu ya da güzel bir haber verdi. Onunla birlikte sevin. action: happy, mood: 1",
	"excited": "Kullanıcı heyecanlı. Sen de heyecanlan. action: jump, mood: 1",
	"party": "Kullanıcı eğlenmek, dans ya da müzik istiyor. action: dance, mood: 1",
	"tired": "Kullanıcı yorgun ya da uyuyacak. Ona dinlenmesini söyle. action: sleepy",
}

## Neşeli hareketler: üzücü bir habere bunlarla cevap vermek yanlış olur.
const CHEERFUL := ["happy", "dance", "jump", "love"]


## Metindeki baskın duyguyu bulur: {emotion, action, mood, score}
static func detect(text: String) -> Dictionary:
	var norm := normalize(text)
	var words := norm.split(" ", false)
	var scores := {}
	for i in words.size():
		var negated := (i + 1 < words.size() and _starts_with_any(words[i + 1], NEGATIONS_AFTER)) 			or (i > 0 and words[i - 1] in NEGATIONS_BEFORE)
		for emotion: String in STEMS:
			for stem: String in STEMS[emotion]:
				if " " in stem:
					continue
				var hit := words[i] == stem.substr(1) if stem.begins_with("=") else words[i].begins_with(stem)
				if hit:
					var e := emotion
					if negated:      # "mutlu değilim" üzgündür, "üzgün değilim" nötr
						e = "sad" if emotion in ["happy", "love", "excited"] else ""
					if not e.is_empty():
						scores[e] = int(scores.get(e, 0)) + 1
					break
	# Birden fazla kelimeden oluşan kalıplar
	var padded := " " + norm + " "
	for emotion: String in STEMS:
		for stem: String in STEMS[emotion]:
			if " " in stem and (" " + stem) in padded:
				scores[emotion] = int(scores.get(emotion, 0)) + 1
	var best := NEUTRAL
	var best_score := 0
	for emotion: String in PRIORITY:
		if int(scores.get(emotion, 0)) > best_score:
			best = emotion
			best_score = int(scores[emotion])
	return make(best, best_score)


static func make(emotion: String, score := 1) -> Dictionary:
	var r: Array = REACTIONS.get(emotion, ["idle", 0])
	return {"emotion": emotion, "action": r[0], "mood": r[1], "score": score}


## Türkçe büyük/küçük harf (I → ı, İ → i), noktalama temizliği.
static func normalize(text: String) -> String:
	var t := text.replace("I", "ı").replace("İ", "i").to_lower()
	t = RegEx.create_from_string("[^\\p{L}\\p{N}' ]+").sub(t, " ", true)
	return " ".join(t.split(" ", false))


static func _starts_with_any(word: String, prefixes: Array) -> bool:
	for n: String in prefixes:
		if word.begins_with(n):
			return true
	return false


## Modelin seçtiği hareketi kullanıcının duygusuyla uzlaştırır.
static func blend(parsed: Dictionary, feel: Dictionary) -> Dictionary:
	var out := parsed.duplicate()
	if feel.get("emotion", NEUTRAL) == NEUTRAL:
		return out
	var action := str(out.get("action", "idle"))
	var sad_news: bool = feel.action == "sad"
	if action in ["idle", "talk"]:
		out.action = feel.action                 # model kararsız kaldıysa duyguyu kullan
	elif sad_news and action in CHEERFUL:
		out.action = feel.action                 # üzücü habere dans etmesin
	if int(out.get("mood", 0)) == 0:
		out.mood = feel.mood
	elif sad_news and int(out.mood) > 0:
		out.mood = feel.mood
	return out


static func prompt_hint(feel: Dictionary) -> String:
	var hint: String = HINTS.get(feel.get("emotion", NEUTRAL), "")
	return "" if hint.is_empty() else "\nŞu anki mesajın duygusu: " + hint  # i18n-skip


static func line(emotion: String) -> String:
	var options: Array = LINES.get(emotion, [])
	return "" if options.is_empty() else Lang.t(str(options.pick_random()))

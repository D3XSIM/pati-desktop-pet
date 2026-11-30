class_name ProviderPresets
extends RefCounted
## Hazır yapay zekâ sağlayıcıları.
##   kind: "none" | "openai" (OpenAI uyumlu /chat/completions) | "anthropic" | "command"
##   cloud: true ise mesajlar internete, sağlayıcının sunucusuna gider.
##   structured: true ise cevap JSON şemasına zorlanır (desteklemezse şemasız tekrar denenir).
## Yeni bir OpenAI uyumlu sağlayıcı eklemek için listeye bir satır eklemek yeterli.

const LIST: Array[Dictionary] = [
	{"id": "none", "name": "Kapalı (yapay zekâ yok)", "kind": "none"},

	# --- Yerel (bilgisayarında çalışır, API anahtarı gerekmez) ---
	{"id": "lmstudio", "name": "LM Studio (yerel)", "kind": "openai", "url": "http://localhost:1234/v1", "structured": true},
	{"id": "llamacpp", "name": "llama.cpp llama-server (yerel)", "kind": "openai", "url": "http://localhost:8080/v1", "structured": true},
	{"id": "koboldcpp", "name": "KoboldCpp (yerel)", "kind": "openai", "url": "http://localhost:5001/v1"},
	{"id": "jan", "name": "Jan (yerel)", "kind": "openai", "url": "http://localhost:1337/v1"},
	{"id": "ollama", "name": "Ollama (yerel, isteğe bağlı)", "kind": "openai", "url": "http://localhost:11434/v1", "structured": true},
	{"id": "custom", "name": "Özel OpenAI uyumlu sunucu", "kind": "openai", "url": "", "key_optional": true},
	{"id": "command", "name": "Terminal komutu (llama-cli vb.)", "kind": "command"},

	# --- Bulut (kendi API anahtarınla) ---
	{"id": "openai", "name": "OpenAI (API anahtarı)", "kind": "openai", "url": "https://api.openai.com/v1", "cloud": true, "needs_key": true, "structured": true},
	{"id": "anthropic", "name": "Anthropic Claude (API anahtarı)", "kind": "anthropic", "url": "https://api.anthropic.com/v1", "cloud": true, "needs_key": true, "default_model": "claude-opus-5-5"},
	{"id": "gemini", "name": "Google Gemini (API anahtarı)", "kind": "openai", "url": "https://generativelanguage.googleapis.com/v1beta/openai", "cloud": true, "needs_key": true},
	{"id": "openrouter", "name": "OpenRouter (API anahtarı)", "kind": "openai", "url": "https://openrouter.ai/api/v1", "cloud": true, "needs_key": true},
	{"id": "groq", "name": "Groq (API anahtarı)", "kind": "openai", "url": "https://api.groq.com/openai/v1", "cloud": true, "needs_key": true},
	{"id": "deepseek", "name": "DeepSeek (API anahtarı)", "kind": "openai", "url": "https://api.deepseek.com/v1", "cloud": true, "needs_key": true},
	{"id": "mistral", "name": "Mistral (API anahtarı)", "kind": "openai", "url": "https://api.mistral.ai/v1", "cloud": true, "needs_key": true},
]


static func get_preset(id: String) -> Dictionary:
	for p in LIST:
		if p.id == id:
			return p
	return LIST[0]


static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return 0


static func uses_key(p: Dictionary) -> bool:
	return bool(p.get("needs_key", false)) or bool(p.get("key_optional", false))


static func uses_url(p: Dictionary) -> bool:
	return p.kind in ["openai", "anthropic"]

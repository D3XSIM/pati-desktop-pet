extends TestCase
## Gerçek HTTP istekleriyle uçtan uca test. tools/mock_llm_server.py çalışıyor olmalı:
##   python tools/mock_llm_server.py
## Sunucu yoksa bu testler atlanır (CI'da sunucu her zaman başlatılır).

const BASE := "http://127.0.0.1:8765/v1"


func _server_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, BASE + "/models", PackedStringArray(), null, 3.0)
	if not res.ok:
		print("    (sahte LLM sunucusu kapalı, HTTP testleri atlandı)")
		assert_true(true)
	return res.ok


func test_openai_compatible_chat() -> void:
	if not await _server_up():
		return
	var p := OpenAICompatProvider.new()
	var res: Dictionary = await p.chat(Brain, "sistem", [{"role": "user", "content": "selam"}], {"base_url": BASE, "max_tokens": 50})
	assert_true(res.ok, str(res.get("error")))
	var parsed := ResponseParser.parse(res.text)
	assert_true("selam" in str(parsed.reply))
	assert_eq(parsed.action, "happy")


func test_openai_model_list() -> void:
	if not await _server_up():
		return
	var res: Dictionary = await OpenAICompatProvider.new().list_models(Brain, {"base_url": BASE})
	assert_true(res.ok)
	assert_eq(res.models.size(), 2)


func test_openai_wrong_key_is_401() -> void:
	if not await _server_up():
		return
	var res: Dictionary = await OpenAICompatProvider.new().chat(Brain, "s", [{"role": "user", "content": "x"}], {"base_url": BASE, "api_key": "yanlis"})
	assert_false(res.ok)
	assert_eq(int(res.code), 401)
	var msg := Brain.friendly_error(res, {"api_key": "yanlis"})
	assert_true("anahtar" in msg.to_lower())


func test_anthropic_chat() -> void:
	if not await _server_up():
		return
	var p := AnthropicProvider.new()
	var res: Dictionary = await p.chat(Brain, "sistem", [{"role": "user", "content": "merhaba"}], {"base_url": BASE, "api_key": "test-key", "model": "claude-opus-5-5"})
	assert_true(res.ok, str(res.get("error")))
	assert_true("merhaba" in ResponseParser.parse(res.text).reply)


func test_anthropic_wrong_key() -> void:
	if not await _server_up():
		return
	var res: Dictionary = await AnthropicProvider.new().chat(Brain, "s", [{"role": "user", "content": "x"}], {"base_url": BASE, "api_key": "sk-ant-gizli-anahtar-123456"})
	assert_eq(int(res.code), 401)
	var msg := Brain.friendly_error(res, {"api_key": "sk-ant-gizli-anahtar-123456"})
	assert_false("gizli-anahtar" in msg, "anahtar hata mesajına sızmamalı")


func test_unreachable_server() -> void:
	var res: Dictionary = await OpenAICompatProvider.new().chat(Brain, "s", [{"role": "user", "content": "x"}], {"base_url": "http://127.0.0.1:1/v1", "timeout": 3})
	assert_false(res.ok)
	assert_eq(int(res.code), 0)


func test_base_without_v1_is_completed() -> void:
	if not await _server_up():
		return
	var p := OpenAICompatProvider.new()
	var root := BASE.trim_suffix("/v1")      # kullanıcı /v1 yazmayı unuttu
	var res: Dictionary = await p.chat(Brain, "s", [{"role": "user", "content": "selam"}], {"base_url": root})
	assert_true(res.ok, "adres /v1 ile tamamlanmalı: " + str(res.get("error")))
	var models: Dictionary = await p.list_models(Brain, {"base_url": root})
	assert_eq(models.models.size(), 2, "model listesi de /v1 ile alınmalı")


func test_base_candidates() -> void:
	assert_eq(OpenAICompatProvider.base_candidates("http://localhost:1234"),
		["http://localhost:1234", "http://localhost:1234/v1"] as Array[String])
	assert_eq(OpenAICompatProvider.base_candidates("http://localhost:1234/v1/").size(), 1)
	assert_eq(OpenAICompatProvider.base_candidates("https://openrouter.ai/api/v1").size(), 1)
	assert_eq(OpenAICompatProvider.base_candidates("https://generativelanguage.googleapis.com/v1beta/openai").size(), 1)

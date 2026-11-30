extends TestCase
## Ekranı anlama (etkinlik tahmini), fareyle sevme ve "ekranıma bak".


func _s(title: String, proc: String, idle := 0, peak := 0.0, music_app := false) -> Dictionary:
	return {"title": title, "proc": proc, "idle": idle, "peak": peak, "music_app": music_app}


func test_classify_activities() -> void:
	assert_eq(Activity.classify(_s("Daft Punk - Get Lucky (Official Audio) - YouTube - Google Chrome", "chrome"), true), Activity.MUSIC)
	assert_eq(Activity.classify(_s("Spotify Premium", "Spotify"), true), Activity.MUSIC)
	assert_eq(Activity.classify(_s("Belge - Word", "WINWORD", 0, 0.0, true), true), Activity.MUSIC, "Spotify arkada çalıyor")
	assert_eq(Activity.classify(_s("Kedi videoları - YouTube - Google Chrome", "chrome"), true), Activity.VIDEO)
	assert_eq(Activity.classify(_s("Kara delik - Vikipedi — Mozilla Firefox", "firefox"), false), Activity.READING)
	assert_eq(Activity.classify(_s("rapor.pdf - Adobe Acrobat", "Acrobat"), false), Activity.READING)
	assert_eq(Activity.classify(_s("main.gd - pati - Visual Studio Code", "Code"), false), Activity.CODING)
	assert_eq(Activity.classify(_s("Masaüstü", "explorer", 400), false), Activity.AWAY)
	assert_eq(Activity.classify(_s("Kedi videoları - YouTube - Google Chrome", "chrome"), false), Activity.NONE, "sessiz video sekmesi")
	assert_eq(Activity.classify(_s("Hesap Makinesi", "CalculatorApp"), false), Activity.NONE)


func test_tracker_debounce_and_gaps() -> void:
	var t := Activity.new()
	var music := _s("Song - YouTube Music - Chrome", "chrome", 0, 0.3)
	assert_eq(t.feed(music), "", "tek örnekle değişmez")
	assert_eq(t.feed(music), Activity.MUSIC, "iki örnekte müzik kabul edilir")
	var gap := _s("Song - YouTube Music - Chrome", "chrome", 0, 0.0)
	assert_eq(t.feed(gap), "", "şarkı arasında kısa sessizlik müziği bitirmez")
	assert_eq(t.current, Activity.MUSIC)
	assert_eq(t.feed(_s("x", "explorer", 600)), Activity.AWAY, "uzaklaşma hemen kabul edilir")
	assert_eq(t.feed(_s("x", "explorer", 0)), Activity.NONE, "dönüş hemen kabul edilir")


func test_describe_has_no_titles() -> void:
	assert_eq(Activity.describe(Activity.MUSIC), "Kullanıcı şu an müzik dinliyor.")
	assert_eq(Activity.describe(Activity.NONE), "")


func test_petting_needs_back_and_forth() -> void:
	var p := PettingDetector.new()
	var t := 0.0
	# Tek yönde geçip gitmek sevme değildir
	for i in 20:
		t += 0.03
		assert_false(p.feed(12.0, t))
	p.reset()
	# Sağa-sola sevme
	var got := false
	for i in 30:
		t += 0.03
		var dx := 15.0 if (i / 4) % 2 == 0 else -15.0
		if p.feed(dx, t):
			got = true
			break
	assert_true(got, "sağa-sola hareket sevme sayılmalı")
	assert_false(p.feed(-15.0, t + 0.05), "hemen tekrar tetiklenmez (bekleme süresi)")


func test_screen_look_intent() -> void:
	for t in ["Ekranıma bak", "ekrana bir bak bakalım", "Ekranda ne var?", "Şuna bak", "Ne görüyorsun?", "look at my screen"]:
		assert_true(Brain.wants_screen_look(t), "ekrana bakma isteği: " + t)
	for t in ["Ekran kartım bozuldu", "Bakalım ne olacak", "Merhaba"]:
		assert_false(Brain.wants_screen_look(t), "istek değil: " + t)


func test_image_content_formats() -> void:
	var o: Variant = OpenAICompatProvider.new().image_content("bak", "QUJD")
	assert_eq(o[1].type, "image_url")
	assert_true(str(o[1].image_url.url).begins_with("data:image/jpeg;base64,QUJD"))
	var a: Variant = AnthropicProvider.new().image_content("bak", "QUJD")
	assert_eq(a[0].type, "image")
	assert_eq(a[0].source.media_type, "image/jpeg")
	assert_eq(a[1].text, "bak")
	assert_eq(CommandProvider.new().image_content("bak", "QUJD"), null, "terminal modu görüntü desteklemez")
	var msgs := AnthropicProvider.normalize_messages([{"role": "user", "content": a}])
	assert_eq(typeof(msgs[0].content), TYPE_ARRAY, "görüntülü içerik korunmalı")


func test_new_animations_exist() -> void:
	var kuki := PackLoader.load_pack("kuki")
	for anim: String in ["read", "listen"]:
		assert_true((kuki.animations as Dictionary).has(anim), "Kuki: " + anim)
	assert_true((PackLoader.load_pack("nane").animations as Dictionary).has("listen"))

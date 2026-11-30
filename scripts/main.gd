extends Node2D
## Ana sahne: şeffaf pencereyi kurar, Pati'yi, konuşma balonunu, menüleri ve
## pencereleri oluşturur ve birbirine bağlar.
##
## Pencere görev çubuğu hariç tüm ekranı kaplar ama "fare geçirgenliği" sayesinde
## yalnızca Pati'nin (ve balonun) üstü tıklanabilir; ekranın geri kalanı alttaki
## programlara geçer. Windows'ta bu bölge aynı zamanda pencerenin görünen kısmıdır.

enum MenuId { FEED, PET, PLAY, SLEEP, CHAT, STATUS, MODE, SETTINGS, HIDE, QUIT, HISTORY, TASKS }

const STATS_TICK_SECONDS := 1.0

var pet: Pet
var bubble: SpeechBubble
var chat_input: ChatInput
var reactor: ActivityReactor
var draft_win: EmailDraftWindow
var tasks_win: TasksWindow
var _task_queue: Array[Dictionary] = []   # yapay zekâ meşgulken bekleyen görevler
var _task_retry := 0.0
var _last_rub_phrase := -INF
var menu: PopupMenu
var chat: ChatWindow
var settings_win: SettingsWindow
var tray: StatusIndicator
var pack: Dictionary
var area := Rect2()

var _hidden := false
var _last_region := PackedVector2Array([Vector2(-1, -1)])
var _stats_timer := 0.0
var _chatter_timer := 0.0
var _last_mood := ""
var _dev := {}   # geliştirici seçenekleri (komut satırından, kaydedilmez)


func _ready() -> void:
	_setup_window()
	_dev = _parse_dev_args()
	_apply_dev_ai()
	pack = PackLoader.load_pack(str(_dev.get("pack", Settings.g("pack"))))
	if pack.is_empty():
		OS.alert("Pati paketi yüklenemedi. Kurulum bozulmuş olabilir.", "Pati")
		get_tree().quit(1)
		return
	Brain.set_pack(pack)

	pet = Pet.new()
	add_child(pet)
	pet.setup(pack, area)
	if _dev.has("scale"):
		pet.set_pet_scale(int(_dev.scale))
	pet.said.connect(_on_pet_said)
	pet.context_menu_requested.connect(_show_menu)
	pet.interacted.connect(_on_pet_interacted)

	bubble = SpeechBubble.new()
	add_child(bubble)

	chat = ChatWindow.new()
	add_child(chat)
	settings_win = SettingsWindow.new()
	add_child(settings_win)
	chat_input = ChatInput.new()
	add_child(chat_input)
	chat_input.submitted.connect(_on_input_submitted)
	get_window().focus_exited.connect(func() -> void:
		# Başka bir yere tıklanınca boş kutuyu kapat (yazı varsa bekle).
		if chat_input.visible and chat_input.is_empty() and not Brain.busy:
			chat_input.close())
	_build_menu()
	_build_tray()

	Brain.thinking_started.connect(_on_brain_thinking)
	Brain.reply_ready.connect(_on_brain_reply)
	Brain.failed.connect(_on_brain_failed)
	Brain.reminder_due.connect(_on_reminder_due)
	draft_win = EmailDraftWindow.new()
	add_child(draft_win)
	draft_win.sent.connect(func(to: String) -> void:
		pet.say("E-postanı gönderdim: %s" % to, 5.0)
		pet.emote("happy", 2.0))
	Brain.email_draft.connect(func(to: String, subject: String, body: String) -> void: draft_win.open(to, subject, body))
	tasks_win = TasksWindow.new()
	add_child(tasks_win)
	tasks_win.run_now.connect(_run_task)
	Brain.task_due.connect(_run_task)
	Brain.email_new.connect(func(from: String, subject: String) -> void:
		if _hidden or chat_input.visible:
			return
		pet.say("Yeni e-postan var! %s: %s" % [from, subject], 8.0)
		pet.emote("surprised", 2.0))
	reactor = ActivityReactor.new()
	reactor.pet = pet
	reactor.can_talk = func() -> bool: return not bubble.visible and not chat_input.visible and not Brain.busy and not _hidden
	add_child(reactor)
	reactor.set_enabled((bool(Settings.g("sense_screen")) and not _dev.has("snapshot") and not _dev.has("ai")) or _dev.has("sense"))
	if _dev.has("sense"):   # --sense=saniye: algılanan etkinlikleri (yalnızca türünü) yazdır ve çık
		reactor.watcher.sampled.connect(func(_s: Dictionary) -> void: print("[sense] örnek alındı, etkinlik: ", reactor.current()))
		get_tree().create_timer(float(_dev.sense)).timeout.connect(func() -> void: get_tree().quit(0))
	get_window().mouse_exited.connect(func() -> void: pet.set_hover(false))
	Settings.changed.connect(_on_setting_changed)

	_chatter_timer = randf_range(240.0, 480.0)
	_last_mood = SaveManager.stats.mood()
	# Arka plan uygulaması: görev çubuğunda ve Alt+Tab'da görünmesin.
	get_tree().create_timer(0.3).timeout.connect(func() -> void: Taskbar.hide_window(get_window()))
	get_tree().create_timer(1.2).timeout.connect(_greet)
	_handle_dev_args()


## Geliştirici seçenekleri (README görselleri, animasyon kontrolü ve CI duman testi için).
## Ayarları değiştirmez.
##   godot --path . -- --snapshot=yol.png [--say="Merhaba"] [--anim=dance] [--wait=1.5] [--input="yazı"]
##   godot --path . -- --sheet=yol.png                tüm animasyonlar yan yana
##   godot --path . -- --lineup=yol.png               tüm karakterler yan yana
##   godot --path . -- --icon=yol.png                 64x64 uygulama ikonu
##   godot --path . -- --ai=lmstudio --ask="Merhaba!"   yapay zekâyı uçtan uca dener
##       [--model=ad] [--url=http://...] [--max_tokens=120]  (ayarlara kaydedilmez)
##   ortak: [--pack=uzayli] [--scale=4]
func _parse_dev_args() -> Dictionary:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var parts := a.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else ""
	return args


func _handle_dev_args() -> void:
	if _dev.has("sheet"):
		await _render_sheet(str(_dev.sheet))
		return
	if _dev.has("lineup"):
		await _render_lineup(str(_dev.lineup))
		return
	if _dev.has("icon"):
		await _render_icon(str(_dev.icon))
		return
	if _dev.has("ask"):
		await _ai_selftest()
		return
	if not _dev.has("snapshot"):
		return
	await get_tree().create_timer(1.6).timeout   # açılış selamı geçsin
	if _dev.has("anim"):
		pet.emote(str(_dev.anim), -1.0)
	if _dev.has("input"):
		_toggle_chat_input()
		chat_input.set_text(str(_dev.input))
	if _dev.has("send"):
		await _type_and_send(str(_dev.send))
	if _dev.has("say"):
		pet.say(str(_dev.say), 30.0)
	await get_tree().create_timer(float(_dev.get("wait", "1.5"))).timeout
	var r := pet.get_rect().grow(8)
	if bubble.visible:
		r = r.merge(bubble.get_bubble_rect().grow(8))
	if chat_input.visible:
		r = r.merge(chat_input.get_rect().grow(8))
	var err := (await _capture(Rect2i(r))).save_png(str(_dev.snapshot))
	print("snapshot: %s (%s)" % [_dev.snapshot, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


## Karaktere tıklamış gibi yazı kutusunu açar, metni Godot içinde tuş tuş yazar, Enter'a basar
## ve cevap balonda görünene kadar bekler. (Gerçek klavye kullanılmaz.)
func _type_and_send(text: String) -> void:
	_on_pet_interacted("poke")
	await get_tree().process_frame
	await get_tree().process_frame
	for ch in text:
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = ch.unicode_at(0)
		Input.parse_input_event(ev)
		await get_tree().process_frame
	var enter := InputEventKey.new()
	enter.pressed = true
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	Input.parse_input_event(enter)
	var t0 := Time.get_ticks_msec()
	while (Brain.busy or not bubble.visible or bubble.get_text() == "…") and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	print("[ui] gönderildi: %s → balon: %s (%d ms)" % [text, bubble.get_text(), Time.get_ticks_msec() - t0])


## Her animasyonu sırayla oynatır, görüntüsünü alır ve tek bir PNG'de yan yana dizer.
func _render_sheet(path: String) -> void:
	pet.set_physics_process(false)       # durum makinesi animasyonu değiştirmesin
	bubble.hide_bubble()
	pet.position = Vector2(area.size.x / 2.0, pet.floor_y())
	var shots: Array[Image] = []
	var anims: Array = pack.animations.keys() if pack.has("animations") else VoxelPetView.ANIMATIONS
	for anim in anims:
		pet.view.set_facing(1)
		pet.view.look = Vector2(0.8, -0.4) if anim == &"look" else Vector2.ZERO
		pet.view.play(StringName(anim))
		await get_tree().create_timer(0.55).timeout
		bubble.hide_bubble()
		shots.append(await _capture(Rect2i(pet.get_rect().grow(4))))
	var cell := shots[0].get_size()
	var cols := 5
	var rows := ceili(shots.size() / float(cols))
	var sheet := Image.create(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.93, 0.93, 0.97))
	for i in shots.size():
		var img := shots[i]
		img.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(i % cols * cell.x, i / cols * cell.y))
	var err := sheet.save_png(path)
	print("sheet: %s (%s)" % [path, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _render_lineup(path: String) -> void:
	pet.set_physics_process(false)
	var shots: Array[Image] = []
	for info in PackLoader.list_packs():
		pet.setup(PackLoader.load_pack(info.id), area)
		pet.position = Vector2(area.size.x / 2.0, pet.floor_y())
		pet.view.set_facing(-1)
		pet.view.play(&"happy" if shots.size() % 2 == 1 else &"idle")
		await get_tree().create_timer(0.6).timeout
		bubble.hide_bubble()
		shots.append(await _capture(Rect2i(pet.get_rect().grow(2))))
	var w := 0
	var h := 0
	for img in shots:
		w += img.get_width()
		h = maxi(h, img.get_height())
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var x := 0
	for img in shots:
		img.convert(Image.FORMAT_RGBA8)
		out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(x, h - img.get_height()))
		x += img.get_width()
	var err := out.save_png(path)
	print("lineup: %s (%s)" % [path, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _render_icon(path: String) -> void:
	pet.set_physics_process(false)
	pet.position = Vector2(area.size.x / 2.0, pet.floor_y())
	pet.view.play(&"idle")
	await get_tree().create_timer(0.6).timeout
	bubble.hide_bubble()
	var img := await _capture(Rect2i(pet.get_rect()))
	img.convert(Image.FORMAT_RGBA8)
	var used := img.get_used_rect()
	var side := maxi(used.size.x, used.size.y)
	var square := Image.create(side, side, false, Image.FORMAT_RGBA8)
	square.blend_rect(img, used, Vector2i((side - used.size.x) / 2, (side - used.size.y) / 2))
	square.resize(64, 64, Image.INTERPOLATE_LANCZOS)
	var err := square.save_png(path)
	print("icon: %s (%s)" % [path, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


## Yapay zekâ bağlantısını uçtan uca dener: bağlantı testi, model listesi ve gerçek bir sohbet.
## Ayarlar yalnızca bellekte değişir, dosyaya kaydedilmez.
## --ai/--model/--url/--max_tokens: yapay zekâ ayarlarını yalnızca bellekte değiştirir.
## --memory=dosya.json: hafızayı örnek bir dosyadan başlatır; --context: modele giden hafızayı yazdırır.
## Bu durumda gerçek sohbet hafızasına dokunmamak için geçici bir hafıza kullanılır.
func _apply_dev_ai() -> void:
	if not _dev.has("ai"):
		return
	for key in ["preset", "model", "base_url", "max_tokens"]:
		var arg: String = "ai" if key == "preset" else ("url" if key == "base_url" else key)
		if _dev.has(arg):
			var v: Variant = int(_dev[arg]) if key == "max_tokens" else str(_dev[arg])
			Settings.set_value("ai", key, v, false)
	Brain.memory = PetMemory.new("user://selftest_memory.json")
	if _dev.has("memory"):   # --memory=dosya.json: hafızayı bu dosyadan başlat (dosyanın kendisi değişmez)
		var seeded := PetMemory.new(str(_dev.memory))
		seeded.load_memory()
		seeded.path = "user://selftest_memory.json"
		Brain.memory = seeded
	Brain.reminders = Reminders.new("user://selftest_reminders.json")
	Brain.tasks = TaskScheduler.new("user://selftest_tasks.json")
	Brain.tool_used.connect(func(tool: String, summary: String) -> void: print("[ai] araç: %s → %s" % [tool, summary]))
	Brain.email_draft.connect(func(to: String, subject: String, body: String) -> void:
		print("[ai] taslak: kime=%s | konu=%s | metin=%s" % [to, subject, body.replace("\n", " / ").left(220)]))
	tree_exiting.connect(func() -> void:
		for f in ["user://selftest_memory.json", "user://selftest_reminders.json", "user://selftest_tasks.json"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f)))


func _ai_selftest() -> void:
	print("[ai] sağlayıcı: ", Brain.describe())
	var t0 := Time.get_ticks_msec()
	var test: Dictionary = await Brain.test_connection()
	print("[ai] bağlantı testi: %s — %s (%d ms)" % ["OK" if test.ok else "HATA", test.message, Time.get_ticks_msec() - t0])
	var models: Dictionary = await Brain.list_models()
	print("[ai] model listesi: ", models.models if models.ok else models.error)
	var result := {}
	var on_reply := func(reply: String, action: String, mood: int) -> void:
		result.merge({"ok": true, "reply": reply, "action": action, "mood": mood})
	var on_fail := func(msg: String) -> void:
		result.merge({"ok": false, "reply": msg})
	Brain.reply_ready.connect(on_reply)
	Brain.failed.connect(on_fail)
	for question in str(_dev.ask).split("|"):
		result.clear()
		t0 = Time.get_ticks_msec()
		var ctx := Brain.memory.build_context(question) if _dev.has("context") else ""
		Brain.ask(question)
		while result.is_empty():
			await get_tree().process_frame
		print("[ai] soru: %s" % question)
		if _dev.has("context"):
			print("[ai] hafıza bağlamı:%s" % ctx.replace("
", "
    "))
		print("[ai] cevap (%s, %d ms): %s | action=%s mood=%s" % [
			"OK" if result.ok else "HATA", Time.get_ticks_msec() - t0, result.reply,
			result.get("action", "-"), result.get("mood", "-")])
	get_tree().quit(0)


func _capture(r: Rect2i) -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	return img.get_region(r.intersection(Rect2i(Vector2i.ZERO, img.get_size())))


func _setup_window() -> void:
	var w := get_window()
	var screen := w.current_screen
	var rect := DisplayServer.screen_get_usable_rect(screen)
	var full_size := DisplayServer.screen_get_size(screen)
	# Pencere ekranla birebir aynı boyutta olursa Windows onu "tam ekran oyun" sanabilir.
	if rect.size == full_size:
		rect.size.y -= 1
	w.borderless = true
	w.transparent = true
	w.unresizable = true
	w.always_on_top = bool(Settings.g("always_on_top"))
	w.title = "Pati"
	w.position = rect.position
	w.size = rect.size
	get_viewport().transparent_bg = true
	area = Rect2(Vector2.ZERO, Vector2(rect.size))


func _process(delta: float) -> void:
	if pet == null:
		return
	if bubble.visible:
		bubble.follow(_speaker_rect(), area)
	_update_mouse_region()
	_retry_queued_tasks(delta)

	_stats_timer += delta
	if _stats_timer >= STATS_TICK_SECONDS:
		SaveManager.stats.tick(_stats_timer, pet.sleeping)
		_stats_timer = 0.0
		_check_mood()

	_chatter_timer -= delta
	if _chatter_timer <= 0.0:
		_chatter_timer = randf_range(300.0, 600.0)
		_idle_chatter()


## Yalnızca Pati ve balonun olduğu bölge tıklanabilir/görünür olsun.
func _update_mouse_region() -> void:
	var region: PackedVector2Array
	if _hidden:
		region = PackedVector2Array([Vector2(-10, -10), Vector2(-9, -10), Vector2(-9, -9)])
	elif pet.is_dragging():
		region = PackedVector2Array()   # boş = tüm pencere fareyi yakalar (sürüklerken)
	else:
		var r := pet.get_rect().grow(2)
		if bubble.visible:
			r = r.merge(bubble.get_bubble_rect().grow(2))
		if chat_input.visible:
			r = r.merge(chat_input.get_rect().grow(2))
		r = Rect2(r.position.floor(), r.size.ceil())
		region = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	if region != _last_region:
		_last_region = region
		DisplayServer.window_set_mouse_passthrough(region, get_window().get_window_id())


# ------------------------------------------------------------------ Menü

func _build_menu() -> void:
	menu = PopupMenu.new()
	menu.add_item("Besle", MenuId.FEED)
	menu.add_item("Sev", MenuId.PET)
	menu.add_item("Oyna", MenuId.PLAY)
	menu.add_item("Uyut", MenuId.SLEEP)
	menu.add_separator()
	menu.add_item("Konuş…", MenuId.CHAT)
	menu.add_item("Sohbet geçmişi…", MenuId.HISTORY)
	menu.add_item("Görevler…", MenuId.TASKS)
	menu.add_item("Nasılsın?", MenuId.STATUS)
	menu.add_separator()
	menu.add_check_item("Maskot modu (köşede dur)", MenuId.MODE)
	menu.add_item("Ayarlar…", MenuId.SETTINGS)
	menu.add_item("Gizle", MenuId.HIDE)
	menu.add_item("Çıkış", MenuId.QUIT)
	menu.id_pressed.connect(_on_menu)
	add_child(menu)


func _show_menu(screen_pos: Vector2i) -> void:
	menu.set_item_text(menu.get_item_index(MenuId.SLEEP), "Uyandır" if pet.sleeping else "Uyut")
	menu.set_item_checked(menu.get_item_index(MenuId.MODE), pet.is_mascot_mode())
	menu.set_item_text(menu.get_item_index(MenuId.HIDE), "Göster" if _hidden else "Gizle")
	menu.reset_size()
	menu.position = screen_pos
	menu.popup()


func _on_menu(id: int) -> void:
	var stats := SaveManager.stats
	match id:
		MenuId.FEED:
			stats.feed()
			pet.emote("happy", 2.0)
			pet.say_phrase("fed")
			Brain.react_to_event("fed")
		MenuId.PET:
			_on_pet_interacted("petted")
		MenuId.PLAY:
			stats.play()
			if randf() < 0.5:
				pet.emote("jump")
			else:
				pet.emote("dance", 3.0)
			pet.say_phrase("play")
		MenuId.SLEEP:
			if pet.sleeping:
				pet.machine.change("idle")
				pet.say_phrase("wake")
			else:
				pet.machine.change("sleep")
				pet.say_phrase("sleepy")
		MenuId.CHAT:
			if not chat_input.visible:
				_toggle_chat_input()
		MenuId.HISTORY:
			chat.open()
		MenuId.TASKS:
			tasks_win.open()
		MenuId.STATUS:
			pet.say("Açlık %d · Enerji %d · Mutluluk %d\nRuh hâlim: %s." % [
				roundi(stats.hunger), roundi(stats.energy), roundi(stats.happiness), stats.mood_tr()], 5.0)
		MenuId.MODE:
			Settings.set_value("general", "mode", "roam" if pet.is_mascot_mode() else "mascot")
		MenuId.SETTINGS:
			settings_win.open()
		MenuId.HIDE:
			_set_hidden(not _hidden)
		MenuId.QUIT:
			quit()


func _build_tray() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_STATUS_INDICATOR):
		return
	tray = StatusIndicator.new()
	tray.icon = load("res://icon.png")
	tray.tooltip = "Pati"
	tray.pressed.connect(func(button: int, pos: Vector2i) -> void:
		if button == MOUSE_BUTTON_LEFT:
			_set_hidden(not _hidden)
		else:
			_show_menu(pos))
	add_child(tray)


func _set_hidden(value: bool) -> void:
	_hidden = value
	pet.visible = not value
	pet.process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
	if value:
		bubble.hide_bubble()


func quit() -> void:
	SaveManager.save_game()
	Brain.memory.save()
	get_tree().quit()


# ---------------------------------------------------------- Olaylar

func _greet() -> void:
	if SaveManager.offline_seconds > 0.0 or Brain.memory.history.is_empty():
		pet.say_phrase("greet")
		pet.emote("wave", 2.4)


func _on_pet_said(text: String, duration: float) -> void:
	if _hidden:
		return
	bubble.show_text(text, duration)
	bubble.follow(_speaker_rect(), area)


## Balonun hizalanacağı alan: karakter, yazı kutusu açıksa kutu da dahil.
func _speaker_rect() -> Rect2:
	var r := pet.get_rect()
	if chat_input.visible:
		r = r.merge(chat_input.follow(pet.get_rect(), area))
	return r


func _toggle_chat_input() -> void:
	if chat_input.visible:
		chat_input.close()
		return
	bubble.hide_bubble()
	chat_input.open("%s ile konuş…" % str(pack.get("name", "Pati")))
	chat_input.follow(pet.get_rect(), area)
	if pet.machine.current_name == "idle":
		pet.emote("look", 1.0)


func _on_input_submitted(text: String) -> void:
	chat.add_user(text)       # sohbet geçmişi penceresinde de görünsün
	chat_input.set_busy(true)
	Brain.ask(text)


func _on_pet_interacted(kind: String) -> void:
	match kind:
		"poke":
			# Codex maskotu gibi: tıklayınca yazı kutusu açılır/kapanır.
			_toggle_chat_input()
		"petted":
			SaveManager.stats.pet()
			pet.emote("happy", 2.0)
			pet.say_phrase("petted")
			Brain.react_to_event("petted")
		"rubbed":
			# Fareyle sevildi: kalpler, mutluluk; arada bir de bir şey söyler.
			SaveManager.stats.pet()
			pet.emote("love", 2.2)
			var t := Time.get_ticks_msec() / 1000.0
			if t - _last_rub_phrase > 20.0 and not bubble.visible and not chat_input.visible:
				_last_rub_phrase = t
				pet.say_phrase("petted")
		"thrown":
			pet.say_phrase("thrown")
		"woke":
			pet.say_phrase("wake")


## Ruh hâli değişince bir kez söyler (ör. acıkınca).
func _check_mood() -> void:
	var mood := SaveManager.stats.mood()
	if mood == _last_mood:
		return
	_last_mood = mood
	if pet.sleeping or Brain.busy:
		return
	match mood:
		"hungry":
			pet.say_phrase("hungry")
		"sleepy":
			pet.say_phrase("sleepy")
		"sad":
			pet.say_phrase("sad")
			pet.emote("sad", 2.5)


func _idle_chatter() -> void:
	if pet.sleeping or Brain.busy or bubble.visible or pet.machine.current_name != "idle":
		return
	var category: String = {"hungry": "hungry", "sleepy": "sleepy", "sad": "sad", "happy": "happy"}.get(SaveManager.stats.mood(), "bored")
	pet.say_phrase(category)


func _on_brain_thinking() -> void:
	pet.emote("think", -1.0)
	bubble.show_text("…", 120.0)


func _on_brain_reply(reply: String, action: String, mood: int) -> void:
	chat_input.set_busy(false)
	SaveManager.stats.change_happiness(mood * 5.0)
	var duration := clampf(2.5 + reply.length() * 0.06, 2.5, 9.0)
	pet.say(reply, duration)
	if action in ["idle", "talk"]:
		pet.emote("talk", minf(duration, 3.0))
	elif action in ["sad", "sleepy", "love"]:
		pet.emote(action, clampf(duration, 3.5, 6.0))   # duygusal anlar biraz daha uzun sürsün
	else:
		pet.emote(action, 2.5)


## Zamanı gelen tekrar eden görevi yapar. Yapay zekâ meşgulse görev kuyruğa alınır.
func _run_task(task: Dictionary) -> void:
	var p: Dictionary = task.get("params", {})
	match str(task.action):
		"remind":
			_on_reminder_due(str(p.get("message", "")))
		"check_email":
			if Brain.busy:
				_task_queue.append(task)
				return
			var c: Dictionary = await PetTools.check_email(Brain)
			chat.add_system("Görev: " + str(c.summary))
			if not _hidden:
				pet.say(str(c.summary), 10.0)
				pet.emote("surprised" if int(c.total) > 0 else "happy", 2.0)
		"draft_email":
			if Brain.busy:
				_task_queue.append(task)
				return
			var mail: Dictionary = {"subject": str(p.get("subject", "")), "body": str(p.get("body", ""))}
			if str(mail.body).is_empty() and not str(p.get("prompt", "")).is_empty():
				pet.emote("think", -1.0)
				mail = await Brain.compose_email(str(p.prompt))
				pet.machine.change("idle")
			draft_win.open(str(p.get("to", "")), str(mail.subject), str(mail.body))
			pet.say("Görev zamanı: e-posta taslağını hazırladım, kontrol eder misin?", 8.0)
		"ask":
			if not Brain.is_enabled():
				return
			if Brain.busy or chat_input.visible:
				_task_queue.append(task)
				return
			Brain.ask(str(p.get("prompt", "")), true)


func _retry_queued_tasks(delta: float) -> void:
	if _task_queue.is_empty():
		return
	_task_retry -= delta
	if _task_retry > 0.0 or Brain.busy or chat_input.visible:
		return
	_task_retry = 5.0
	_run_task(_task_queue.pop_front())


## Hatırlatıcının zamanı geldi: Pati gizliyse görünür, zıplar ve söyler.
func _on_reminder_due(message: String) -> void:
	if _hidden:
		_set_hidden(false)
	if chat_input.visible and chat_input.is_empty():
		chat_input.close()
	pet.say("Hatırlatma: %s!" % message.strip_edges().trim_suffix(".").trim_suffix("!"), 20.0)
	pet.emote("jump")
	chat.add_system("Hatırlatma: " + message)


func _on_brain_failed(message: String) -> void:
	chat_input.set_busy(false)
	if pet.machine.current_name == "emote":
		pet.machine.change("idle")
	pet.say(message, 6.0)


func _on_setting_changed(section: String, key: String) -> void:
	if section != "general":
		return
	match key:
		"scale":
			pet.set_pet_scale(int(Settings.g("scale")))
			pet.position = pet.home_position() if pet.is_mascot_mode() else Vector2(pet.position.x, pet.floor_y())
		"pack":
			var new_pack := PackLoader.load_pack(str(Settings.g("pack")))
			if not new_pack.is_empty():
				pack = new_pack
				Brain.set_pack(pack)
				pet.setup(pack, area)
				pet.say_phrase("greet")
		"mode", "corner":
			if pet.is_mascot_mode() and pet.is_on_floor():
				pet.machine.change("walk", {"target_x": pet.home_position().x})
		"sense_screen":
			reactor.set_enabled(bool(Settings.g("sense_screen")))
		"always_on_top":
			get_window().always_on_top = bool(Settings.g("always_on_top"))
			Taskbar.hide_window(get_window())   # Godot pencere stilini yeniledi, tekrar gizle
		"pixel_size", "outline":
			pet.setup(pack, area)

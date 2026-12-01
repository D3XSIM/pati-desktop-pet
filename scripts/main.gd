extends Node2D
## Ana sahne: şeffaf pencereyi kurar, Pati'yi, konuşma balonunu, menüleri ve
## pencereleri oluşturur ve birbirine bağlar.
##
## Pencere görev çubuğu hariç tüm ekranı kaplar ama "fare geçirgenliği" sayesinde
## yalnızca Pati'nin (ve balonun) üstü tıklanabilir; ekranın geri kalanı alttaki
## programlara geçer. Windows'ta bu bölge aynı zamanda pencerenin görünen kısmıdır.

enum MenuId { FEED, PET, PLAY, SLEEP, CHAT, STATUS, MODE, SETTINGS, HIDE, QUIT, HISTORY, TASKS, WARDROBE, FOCUS, COMPANION, CREATOR, UPDATE, SNOW }

const STATS_TICK_SECONDS := 1.0

var pet: Pet
var bubble: SpeechBubble
var chat_input: ChatInput
var reactor: ActivityReactor
var ball: PetBall
var wardrobe_win: WardrobeWindow
var focus := FocusTimer.new()
var friend: Pet                        # ikinci hayvan (isteğe bağlı)
var friend_bubble: SpeechBubble
var director: CompanionDirector
var day_log := DayLog.new()
var creator_win: CharacterCreator
var _update_url := ""
var _update_info := {}
var _updating := false
var _summary_check := 30.0
var focus_label: Label
var _day_check := 0.0
var draft_win: EmailDraftWindow
var confirm_win: AgentConfirmWindow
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
var snow: SnowLayer
var fireworks: FireworksLayer
var _season_check := 3.0
var _last_count := -1

var _hidden := false
var _last_region := PackedVector2Array([Vector2(-1, -1)])
var _stats_timer := 0.0
var _chatter_timer := 0.0
var _last_mood := ""
var _dev := {}   # geliştirici seçenekleri (komut satırından, kaydedilmez)


func _ready() -> void:
	_setup_window()
	_dev = _parse_dev_args()
	Lang.setup(str(_dev.get("lang", "")))   # arayüz kurulmadan önce (--lang=en|tr ayarı geçersiz kılar, kaydedilmez)
	_apply_dev_ai()
	pack = PackLoader.load_pack(str(_dev.get("pack", Settings.g("pack"))))
	if pack.is_empty():
		OS.alert(Lang.t("Pati paketi yüklenemedi. Kurulum bozulmuş olabilir."), "Pati")
		get_tree().quit(1)
		return
	Brain.set_pack(pack)

	# Kar ve havai fişek karakterin arkasında çizilir
	snow = SnowLayer.new()
	add_child(snow)
	snow.stop()
	fireworks = FireworksLayer.new()
	add_child(fireworks)
	if _dev.has("clock"):   # --clock=2026-12-31T23:59:50: saati kaydır (yılbaşı geri sayımını denemek için)
		Season.set_clock(str(_dev.clock))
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
		pet.say(Lang.t("E-postanı gönderdim: %s") % to, 5.0)
		pet.emote("happy", 2.0))
	Brain.email_draft.connect(func(to: String, subject: String, body: String) -> void: draft_win.open(to, subject, body))
	# Ajan bir şeyi değiştirmeden önce izin ister (dosya taşıma vb.)
	confirm_win = AgentConfirmWindow.new()
	add_child(confirm_win)
	confirm_win.answered.connect(Brain.confirm_answer)
	Brain.confirm_requested.connect(func(question: String, details: PackedStringArray) -> void:
		if _hidden:
			_set_hidden(false)
		pet.say(Lang.t("Bunu yapmadan önce izin istiyorum, pencereye bakar mısın?"), 6.0)
		pet.emote("think", 2.0)
		confirm_win.ask(question, details))
	tasks_win = TasksWindow.new()
	add_child(tasks_win)
	tasks_win.run_now.connect(_run_task)
	Brain.task_due.connect(_run_task)
	Brain.email_new.connect(func(from: String, subject: String) -> void:
		if _hidden or chat_input.visible:
			return
		pet.say(Lang.t("Yeni e-postan var! %s: %s") % [from, subject], 8.0)
		pet.emote("surprised", 2.0))
	wardrobe_win = WardrobeWindow.new()
	add_child(wardrobe_win)
	wardrobe_win.accessory_chosen.connect(func(_id: String) -> void: apply_outfit())
	var progress: PetProgress = SaveManager.progress
	progress.leveled_up.connect(_on_level_up)
	progress.achievement_unlocked.connect(_on_achievement)
	progress.visit(Time.get_date_string_from_system())
	apply_outfit()
	focus_label = Label.new()
	focus_label.visible = false
	focus_label.add_theme_font_size_override("font_size", 14)
	focus_label.add_theme_color_override("font_color", Color("321632"))
	focus_label.add_theme_color_override("font_outline_color", Color("fff5e0"))
	focus_label.add_theme_constant_override("outline_size", 6)
	focus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(focus_label)
	focus.phase_changed.connect(_on_focus_phase)
	focus.finished_focus.connect(func(_r: int) -> void: _count("focus_done"))
	day_log.load_file()
	creator_win = CharacterCreator.new()
	add_child(creator_win)
	creator_win.pack_created.connect(func(_id: String) -> void:
		pet.say(Lang.t("Yeni bir arkadaş! Ayarlar → Karakter'den seçebilirsin."), 5.0))
	Brain.calendar_soon.connect(func(text: String) -> void:
		if _hidden:
			_set_hidden(false)
		pet.say(text, 12.0)
		pet.emote("surprised", 2.0)
		chat.add_system(Lang.t("Takvim: %s") % text))
	Updater.cleanup()
	get_tree().create_timer(15.0).timeout.connect(_check_update)
	reactor = ActivityReactor.new()
	reactor.pet = pet
	reactor.can_talk = func() -> bool: return not bubble.visible and not chat_input.visible and not Brain.busy and not _hidden and not focus.is_focusing()
	reactor.paused = func() -> bool: return focus.is_focusing()
	reactor.watcher.sampled.connect(func(_s: Dictionary) -> void: day_log.add_activity(reactor.current(), 2.0))
	reactor.mirror = func(anim: String, seconds: float) -> void:
		if director:
			director.mirror(anim, seconds)
	friend_bubble = SpeechBubble.new()
	add_child(friend_bubble)
	set_companion(str(Settings.g("companion")))
	add_child(reactor)
	reactor.set_enabled((bool(Settings.g("sense_screen")) and not _dev.has("snapshot") and not _dev.has("ai")) or _dev.has("sense"))
	if _dev.has("sense"):   # --sense=saniye: algılanan etkinlikleri (yalnızca türünü) yazdır ve çık
		reactor.watcher.sampled.connect(func(s: Dictionary) -> void:
			print("[sense] mod=%s etkinlik=%s pil=%s şarj=%s" % [reactor.watcher.mode, reactor.current(), s.get("battery", "?"), s.get("charging", "?")]))
		get_tree().create_timer(float(_dev.sense)).timeout.connect(func() -> void: get_tree().quit(0))
	get_window().mouse_exited.connect(func() -> void: pet.set_hover(false))
	Settings.changed.connect(_on_setting_changed)
	_update_snow()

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
##   ortak: [--pack=uzayli] [--scale=4] [--lang=en|tr]  (arayüz dili, ayarlara kaydedilmez)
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
	if _dev.has("accessory"):   # --accessory=tac: kilide bakmadan aksesuar tak (görüntü almak için)
		pet.set_accessory(str(_dev.accessory))
	if _dev.has("friend"):   # --friend=nane: yanına arkadaş getir; --friend_talk: hemen konuşsunlar
		set_companion(str(_dev.friend))
		if _dev.has("friend_talk") and director:
			director._dialog()
	if _dev.has("focus"):   # --focus: odak modunu başlat (görüntü almak için)
		_start_focus(int(_dev.focus) if str(_dev.focus).is_valid_int() else 0)
	if _dev.has("ball"):   # --ball: top oyununu başlat (görüntü almak için)
		start_ball_game()
	if _dev.has("snow"):   # --snow: kar yağdır (görüntü almak için)
		snow.start(area, _fx_pixel())
	if _dev.has("fireworks"):   # --fireworks: havai fişek (görüntü almak için)
		fireworks.celebrate(_fireworks_area(), 20.0, _fx_pixel())
	await get_tree().create_timer(float(_dev.get("wait", "1.5"))).timeout
	var r := pet.get_rect().grow(8)
	if _dev.has("snow") or _dev.has("fireworks") or _dev.has("clock"):
		r = r.merge(_fireworks_area()).intersection(area)
	if bubble.visible:
		r = r.merge(bubble.get_bubble_rect().grow(8))
	if chat_input.visible:
		r = r.merge(chat_input.get_rect().grow(8))
	if ball:
		r = r.merge(ball.get_rect().grow(8))
	if focus_label.visible:
		r = r.merge(focus_label.get_rect().grow(8))
	if friend:
		r = r.merge(friend.get_rect().grow(8))
		if friend_bubble.visible:
			r = r.merge(friend_bubble.get_bubble_rect().grow(8))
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
	if _dev.has("sandbox"):
		# --sandbox=klasör: ajan gerçek klasörlere dokunmaz, hiçbir şey açmaz; dosya taşıma izni verilir.
		# Klasörde Masaüstü/ ve İndirilenler/ alt klasörleri kullanılır, notlar Notlar/'a yazılır.
		var box := str(_dev.sandbox).replace("\\", "/").trim_suffix("/")
		AgentTools.roots_override = {"Masaüstü": box + "/Masaüstü", "İndirilenler": box + "/İndirilenler"}  # i18n-skip
		AgentTools.notes_dir_override = box + "/Notlar"
		AgentTools.dry_open = true
		Brain.auto_confirm = 1
		Brain.tool_used.connect(func(_t: String, _s: String) -> void:
			if not AgentTools.open_log.is_empty():
				print("[ai] açılacaktı: ", AgentTools.open_log.back()))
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
	if friend and friend_bubble.visible:
		friend_bubble.follow(friend.get_rect(), area)
	_update_mouse_region()
	_retry_queued_tasks(delta)
	_update_ball(delta)
	_update_focus(delta)
	_update_season(delta)
	_summary_check -= delta
	if _summary_check <= 0.0:
		_summary_check = 60.0
		_check_evening_summary()
	_day_check -= delta
	if _day_check <= 0.0:
		_day_check = 60.0
		SaveManager.progress.visit(Time.get_date_string_from_system())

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
	elif pet.is_dragging() or (friend and friend.is_dragging()):
		region = PackedVector2Array()   # boş = tüm pencere fareyi yakalar (sürüklerken)
	elif ball and ball.held:
		region = PackedVector2Array()   # topu tutarken de tüm pencere fareyi yakalar
	else:
		var r := pet.get_rect().grow(2)
		if bubble.visible:
			r = r.merge(bubble.get_bubble_rect().grow(2))
		if chat_input.visible:
			r = r.merge(chat_input.get_rect().grow(2))
		var rects: Array[Rect2] = [r]
		if ball:
			rects.append(ball.get_rect().grow(6))
		if focus_label.visible:
			rects.append(focus_label.get_rect().grow(2))
		rects.append_array(snow.rects())
		rects.append_array(fireworks.rects())
		if friend and friend.visible:
			rects.append(friend.get_rect().grow(2))
			if friend_bubble.visible:
				rects.append(friend_bubble.get_bubble_rect().grow(2))
		region = MouseRegion.polygon(rects)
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
	menu.add_item("Dolap ve başarımlar…", MenuId.WARDROBE)
	menu.add_item("Odak modu", MenuId.FOCUS)
	menu.add_item("Arkadaşını çağır", MenuId.COMPANION)
	menu.add_item("Karakter yap…", MenuId.CREATOR)
	menu.add_item("Yeni sürümü indir", MenuId.UPDATE)
	menu.add_item("Nasılsın?", MenuId.STATUS)
	menu.add_separator()
	menu.add_check_item("Maskot modu (köşede dur)", MenuId.MODE)
	menu.add_check_item("Kar yağsın", MenuId.SNOW)
	menu.add_item("Ayarlar…", MenuId.SETTINGS)
	menu.add_item("Gizle", MenuId.HIDE)
	menu.add_item("Çıkış", MenuId.QUIT)
	menu.id_pressed.connect(_on_menu)
	add_child(menu)


func _show_menu(screen_pos: Vector2i) -> void:
	menu.set_item_text(menu.get_item_index(MenuId.SLEEP), "Uyandır" if pet.sleeping else "Uyut")
	menu.set_item_checked(menu.get_item_index(MenuId.MODE), pet.is_mascot_mode())
	menu.set_item_checked(menu.get_item_index(MenuId.SNOW), snow.is_snowing())
	menu.set_item_text(menu.get_item_index(MenuId.HIDE), "Göster" if _hidden else "Gizle")
	menu.set_item_disabled(menu.get_item_index(MenuId.UPDATE), _update_url.is_empty() or _updating)
	var update_text := "Pati güncel"
	if not _update_url.is_empty():
		update_text = Lang.t("Güncelle (v%s)") % str(_update_info.get("version", "")) 			if Updater.can_self_update(_update_info) else "Yeni sürümü indir"
	menu.set_item_text(menu.get_item_index(MenuId.UPDATE), update_text)
	menu.set_item_text(menu.get_item_index(MenuId.COMPANION), "Arkadaşını gönder" if friend
		else Lang.t("Arkadaşını çağır (%s)") % str(PackLoader.load_pack(_friend_pack_id()).get("name", "?")))
	menu.set_item_text(menu.get_item_index(MenuId.FOCUS), "Odak modunu bitir" if focus.is_active()
		else Lang.t("Odak modu (%d dk)") % int(Settings.g("focus_minutes")))
	menu.reset_size()
	menu.position = screen_pos
	menu.popup()


func _on_menu(id: int) -> void:
	var stats := SaveManager.stats
	match id:
		MenuId.FEED:
			stats.feed()
			_count("fed")
			pet.emote("happy", 2.0)
			pet.say_phrase("fed")
			Brain.react_to_event("fed")
		MenuId.PET:
			_on_pet_interacted("petted")
		MenuId.PLAY:
			stats.play()
			start_ball_game()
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
		MenuId.WARDROBE:
			wardrobe_win.open()
		MenuId.CREATOR:
			creator_win.open()
		MenuId.UPDATE:
			if Updater.can_self_update(_update_info):
				_self_update()
			elif not _update_url.is_empty():
				OS.shell_open(_update_url)
		MenuId.COMPANION:
			var friend_id := "" if friend else _friend_pack_id()
			Settings.set_value("general", "companion", friend_id)
			set_companion(friend_id)
		MenuId.FOCUS:
			if focus.is_active():
				focus.stop()
			else:
				_start_focus(0)
		MenuId.STATUS:
			pet.say(Lang.t("Açlık %d · Enerji %d · Mutluluk %d\nRuh hâlim: %s.") % [
				roundi(stats.hunger), roundi(stats.energy), roundi(stats.happiness), Lang.t(stats.mood_tr())], 5.0)
		MenuId.SNOW:
			Settings.set_value("general", "snow", "off" if snow.is_snowing() else "on")
			_update_snow()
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
	if friend:
		friend.visible = not value
		friend.process_mode = pet.process_mode
	if value:
		bubble.hide_bubble()
		friend_bubble.hide_bubble()
	_update_snow()


func quit() -> void:
	SaveManager.save_game()
	Brain.memory.save()
	get_tree().quit()


# ---------------------------------------------------------- Olaylar

# ----------------------------------------------------------- Kış ve yılbaşı

func _fx_pixel() -> int:
	return maxi(1, int(_dev.get("scale", Settings.g("scale"))))


## Havai fişeklerin patladığı alan: karakterin üstü ve iki yanı.
func _fireworks_area() -> Rect2:
	var pr := pet.get_rect()
	var w := 300.0 * _fx_pixel()
	var h := 170.0 * _fx_pixel()
	var box := Rect2(pr.get_center().x - w / 2.0, pr.position.y - h, w, h + pr.size.y * 0.4)
	return box.intersection(area)


## Kar: ayara göre (otomatik = 1 Aralık-15 Ocak) yağar; Pati gizliyken durur.
func _update_snow() -> void:
	if snow == null:
		return
	var want := Season.snow_on(str(Settings.g("snow")), Season.now()) and not _hidden
	if want and not snow.is_snowing():
		snow.start(area, _fx_pixel())
	elif not want and snow.is_snowing():
		snow.stop()


## Yılbaşı: 31 Aralık'ta haber verir, gece yarısından 10 saniye önce geri sayar,
## 1 Ocak'ta (gece yarısı ya da o gün ilk açılışta) havai fişekle kutlar.
func _update_season(delta: float) -> void:
	_season_check -= delta
	if _season_check > 0.0:
		return
	_season_check = 0.25
	var d := Season.now()
	var n := Season.countdown(d)
	if n > 0:
		if n != _last_count:
			_last_count = n
			if _hidden:
				_set_hidden(false)
			pet.say("%d…" % n if n > 1 else "1!", 1.3)
			pet.emote("surprised" if n > 3 else "jump", 1.0)
		return
	if Season.is_new_year_day(d) and int(Settings.g("new_year_done")) != int(d.year):
		_celebrate_new_year(int(d.year))
	elif Season.is_new_years_eve(d) and str(Settings.g("nye_hint_day")) != "%d" % int(d.year):
		Settings.set_value("general", "nye_hint_day", "%d" % int(d.year), not _dev.has("clock"))
		_announce(Lang.t("Bu gece yılbaşı! Gece yarısı birlikte geri sayalım mı? Ben burada olacağım!"), "happy")
	# Gün değişince (ör. 1 Aralık) kar kendiliğinden başlar ya da durur
	if int(d.second) < 1:
		_update_snow()


func _celebrate_new_year(year: int) -> void:
	Settings.set_value("general", "new_year_done", year, not _dev.has("clock"))   # denemeler gerçek ayarı bozmasın
	_last_count = -1
	if _hidden:
		_set_hidden(false)
	fireworks.celebrate(_fireworks_area(), 25.0, _fx_pixel())
	var text := Lang.t("Mutlu yıllar! %d geldi, yeni yılın kutlu olsun!") % year
	pet.say(text, 8.0)
	pet.emote("dance", 10.0)
	chat.add_system(text)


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
	if focus_label and focus_label.visible:
		r = r.merge(focus_label.get_rect())
	return r


func _toggle_chat_input() -> void:
	if chat_input.visible:
		chat_input.close()
		return
	bubble.hide_bubble()
	chat_input.open(Lang.t("%s ile konuş…") % str(pack.get("name", "Pati")))
	chat_input.follow(pet.get_rect(), area)
	if pet.machine.current_name == "idle":
		pet.emote("look", 1.0)


func _on_input_submitted(text: String) -> void:
	_count("chat")
	if RegEx.create_from_string("(?i)(g[üu]n[üu]n [öo]zeti|bug[üu]n[üu] [öo]zetle|bug[üu]n ne yapt[ıi]k|daily summary)").search(text):
		chat.add_user(text)
		chat_input.close()
		say_day_summary(true)
		return
	# "25 dakika odaklanmam lazım" / "odak modunu bitir": modelsiz, hemen.
	var f := FocusTimer.parse_request(text)
	if f == -2:
		chat.add_user(text)
		focus.stop()
		chat_input.close()
		return
	if f >= 0:
		chat.add_user(text)
		chat_input.close()
		_start_focus(f)
		return
	chat.add_user(text)       # sohbet geçmişi penceresinde de görünsün
	chat_input.set_busy(true)
	Brain.ask(text)


func _on_pet_interacted(kind: String) -> void:
	match kind:
		"poke":
			# Codex maskotu gibi: tıklayınca yazı kutusu açılır/kapanır.
			_toggle_chat_input()
		"petted":
			_count("petted")
			SaveManager.stats.pet()
			pet.emote("happy", 2.0)
			pet.say_phrase("petted")
			Brain.react_to_event("petted")
		"fetched":
			_count("fetched")
			SaveManager.stats.play()
			if not bubble.visible:
				pet.say(Lang.t(["Getirdim! Bir daha!", "Hav! Yine at!", "Kolaydı!"].pick_random()), 2.5)
		"rubbed":
			# Fareyle sevildi: kalpler, mutluluk; arada bir de bir şey söyler.
			_count("rubbed")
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


# ----------------------------------------------------------- Güncelleme

## Günde bir kez GitHub'da yeni sürüm var mı bakar; varsa söyler ve menüye indirme bağlantısı koyar.
func _check_update() -> void:
	if not bool(Settings.g("check_updates")) or _dev.has("snapshot") or _dev.has("ai"):
		return
	var today := Time.get_date_string_from_system()
	if str(Settings.g("last_update_check")) == today:
		return
	Settings.set_value("general", "last_update_check", today)
	var r: Dictionary = await UpdateCheck.latest(Brain)
	if not r.ok or not UpdateCheck.is_newer(str(r.version), UpdateCheck.current_version()):
		return
	_update_url = str(r.url)
	_update_info = r
	if Updater.can_self_update(r):
		_announce(Lang.t("Yeni sürümüm çıktı: v%s! Güncellemek için bana sağ tıkla → Güncelle.") % r.version, "jump")
	else:
		_announce(Lang.t("Yeni sürümüm çıktı: v%s! İndirmek için bana sağ tıkla → Yeni sürümü indir.") % r.version, "jump")


## Kurulum programıyla kurulmuş Pati'yi günceller: indir → doğrula → kurulumu başlat → kapan.
## Kurulum bitince Pati yeniden açılır. Bir şey ters giderse sürüm sayfası açılır.
func _self_update() -> void:
	if _updating:
		return
	_updating = true
	pet.say(Lang.t("Yeni sürümü indiriyorum, biraz sürebilir…"), 8.0)
	pet.emote("think", 3.0)
	var r: Dictionary = await Updater.download(self, _update_info)
	if not r.ok:
		_updating = false
		pet.say(str(r.error) + " " + Lang.t("Sürüm sayfasını açıyorum."), 8.0)
		pet.emote("sad", 2.0)
		OS.shell_open(_update_url)
		return
	pet.say(Lang.t("Kuruyorum, birazdan yeni hâlimle döneceğim!"), 4.0)
	pet.emote("wave", 2.0)
	await get_tree().create_timer(2.0).timeout
	if Updater.launch(str(r.path)) < 0:
		_updating = false
		pet.say(Lang.t("Kurulum başlatılamadı. Sürüm sayfasını açıyorum."), 8.0)
		OS.shell_open(_update_url)
		return
	quit()


# ----------------------------------------------------------- Günün özeti

## XP/başarım ve günlük sayaç için tek giriş noktası.
func _count(event: String) -> void:
	SaveManager.progress.record(event)
	day_log.record(event)


## Akşam (ayarlanan saatte, günde bir kez) günün özetini söyler.
func _check_evening_summary() -> void:
	day_log.save()
	if not bool(Settings.g("daily_summary")) or day_log.was_summarized() or _hidden:
		return
	var hm := TaskScheduler.parse_time(str(Settings.g("summary_time")))
	var now := Time.get_time_dict_from_system()
	if hm.x < 0 or int(now.hour) * 60 + int(now.minute) < hm.x * 60 + hm.y:
		return
	if reactor and reactor.current() == Activity.AWAY:
		return
	if bubble.visible or chat_input.visible or Brain.busy or focus.is_focusing():
		return
	say_day_summary(false)


## Günün özeti: yapay zekâ bağlıysa onun ağzından, değilse hazır cümleyle.
func say_day_summary(asked: bool) -> void:
	var text := day_log.summary()
	day_log.mark_summarized()
	if text.is_empty():
		if asked:
			pet.say(Lang.t("Bugün henüz pek bir şey yapmadık. Hadi biraz oynayalım!"), 5.0)
		return
	chat.add_system(Lang.t("Günün özeti: %s") % text)
	if Brain.is_enabled() and not Brain.busy:
		var request := "Bugünün kısa özeti şu: %s Bunu bana sevimli, sıcak 2 cümleyle anlat ve iyi geceler dile."  # i18n-skip
		if Lang.is_en():
			request = "Here is a short summary of today: %s Tell me about it in 2 cute, warm sentences and wish me good night."
		Brain.ask(request % text, true)
	else:
		pet.say(text + (Lang.t(" İyi geceler!") if not asked else ""), 12.0)
		pet.emote("happy", 2.5)


# ----------------------------------------------------------- İki hayvan

## Ana karakterden farklı ilk yerleşik karakter (Kuki ↔ Nane).
func _friend_pack_id() -> String:
	for p: Dictionary in PackLoader.list_packs():
		var id := str(p.get("id", ""))
		if id != str(pack.get("id", "")) and str(p.get("type", "sprite")) == "sprite":
			return id
	return ""


## Yanına ikinci bir hayvan getirir ("" = gönderir).
func set_companion(id: String) -> void:
	if friend:
		friend.queue_free()
		friend = null
		friend_bubble.hide_bubble()
	if director:
		director.queue_free()
		director = null
	if id.is_empty() or id == str(pack.get("id", "")):
		return
	var fpack := PackLoader.load_pack(id)
	if fpack.is_empty() or str(fpack.get("type", "sprite")) == "voxel":
		return
	friend = Pet.new()
	add_child(friend)
	friend.home_offset = pet.size().x * 1.6
	friend.setup(fpack, area)
	friend.position = friend.home_position()
	friend.said.connect(func(text: String, duration: float) -> void:
		if not _hidden:
			friend_bubble.show_text(text, duration)
			friend_bubble.follow(friend.get_rect(), area))
	friend.context_menu_requested.connect(_show_menu)
	friend.interacted.connect(_on_friend_interacted)
	director = CompanionDirector.new()
	director.main_pet = pet
	director.friend = friend
	director.can_talk = func() -> bool: return not bubble.visible and not friend_bubble.visible and not chat_input.visible \
		and not Brain.busy and not _hidden and not focus.is_focusing()
	add_child(director)
	friend.say_phrase("greet")
	friend.emote("wave", 2.4)


func _on_friend_interacted(kind: String) -> void:
	if friend == null:
		return
	match kind:
		"poke", "petted", "rubbed":
			friend.emote("love" if kind == "rubbed" else "happy", 2.0)
			if kind != "rubbed" or randf() < 0.2:
				friend.say_phrase("petted")
			_count("rubbed" if kind == "rubbed" else "petted")
		"thrown":
			friend.say_phrase("thrown")


# ----------------------------------------------------------- Odak modu

func _start_focus(minutes: int) -> void:
	focus.focus_minutes = minutes if minutes > 0 else int(Settings.g("focus_minutes"))
	focus.break_minutes = int(Settings.g("break_minutes"))
	focus.start()


func _on_focus_phase(phase: String, seconds: int) -> void:
	var minutes := seconds / 60
	match phase:
		"focus":
			pet.say(Lang.t("Odak zamanı! %d dakika buradayım, sessizce bekliyorum.") % minutes, 4.0)
			pet.emote("read", -1.0)
		"break":
			pet.machine.change("idle")
			pet.emote("jump")
			pet.say(Lang.t("Harika, %d dakika odaklandın! %d dakika mola: su iç, gözlerini dinlendir.") % [focus.focus_minutes, minutes], 10.0)
		"long_break":
			pet.machine.change("idle")
			pet.emote("dance", 4.0)
			pet.say(Lang.t("%d tur oldu, süpersin! Şimdi %d dakika uzun mola.") % [focus.round, minutes], 10.0)
		"idle":
			if focus.round > 0 and pet.machine.current_name == "emote":
				pet.machine.change("idle")
			pet.say("Mola bitti! Yeni tur için sağ tık → Odak modu ya da bana \"odaklan\" yaz." if focus.round > 0
				else "Odak modu kapandı.", 6.0)
	_update_focus(0.0)


func _update_focus(delta: float) -> void:
	focus.tick(delta)
	focus_label.visible = focus.is_active() and not _hidden
	if not focus_label.visible:
		return
	focus_label.text = (Lang.t("Odak %s") if focus.is_focusing() else Lang.t("Mola %s")) % focus.clock()
	var r := pet.get_rect()
	focus_label.size = focus_label.get_minimum_size()
	var top := r.position.y
	if chat_input.visible:
		top = minf(top, chat_input.get_rect().position.y)
	focus_label.position = Vector2(r.get_center().x - focus_label.size.x / 2.0, top - focus_label.size.y - 2.0).round()
	# Odakta kalsın: sevildikten ya da sürüklendikten sonra yine gözlüğünü taksın.
	if focus.is_focusing() and pet.machine.current_name == "idle":
		pet.emote("read", -1.0)


# ----------------------------------------------------------- Dolap ve seviye

## Takılı aksesuarı uygular; seçili yoksa ve kışsa (Aralık-Şubat) bere takar.
func apply_outfit() -> void:
	var id := str(Settings.g("accessory"))
	if not id.is_empty() and not SaveManager.progress.is_unlocked(id):
		id = ""
	if id.is_empty() and bool(Settings.g("seasonal_outfit")):
		# Kendiliğinden giyinme: 1 Aralık-15 Ocak Noel kıyafeti, sonra Şubat sonuna kadar bere
		var d := Season.now()
		if Season.is_winter(d):
			id = "noel"
		elif int(d.month) in [1, 2]:
			id = "bere"
	pet.set_accessory(id)


func _on_level_up(level: int, unlocked: Array) -> void:
	var text := Lang.t("Seviye %d oldum!") % level
	if not unlocked.is_empty():
		var names: Array[String] = []
		for a in unlocked:
			names.append(Lang.t(str(PetProgress.ACCESSORY_NAMES.get(a, a))))
		text += Lang.t(" Yeni aksesuar: %s. Dolaptan takabilirsin!") % ", ".join(names)
	_announce(text, "jump")


func _on_achievement(_id: String, title: String) -> void:
	_announce(Lang.t("Başarım açıldı: %s!") % Lang.t(title), "love")


## Sohbet balonu doluysa biraz bekleyip söyler.
func _announce(text: String, anim: String) -> void:
	if _hidden:
		return
	if bubble.visible or Brain.busy:
		get_tree().create_timer(5.0).timeout.connect(func() -> void: _announce(text, anim))
		return
	pet.say(text, 6.0)
	pet.emote(anim, 2.5)
	chat.add_system(text)
	if wardrobe_win.visible:
		wardrobe_win.refresh()


# ----------------------------------------------------------- Top oyunu

## Top yoksa karakterin yanına bir top atar; karakter koşup getirir.
func start_ball_game() -> void:
	if _hidden:
		return
	if ball == null:
		ball = PetBall.new()
		add_child(ball)
		ball.setup(pet.scale_factor, area)
		ball.thrown.connect(_on_ball_thrown)
		pet.ball = ball
		ball.position = pet.get_rect().get_center() + Vector2(0, -pet.size().y * 0.6)
	var dir := -1.0 if pet.position.x > area.get_center().x else 1.0
	ball.toss(Vector2(dir * randf_range(500.0, 900.0), -randf_range(500.0, 800.0)))
	pet.say(Lang.t(["Top! Top!", "Hadi at, getireyim!", "Yakalayacağım!"].pick_random()), 2.0)


func _on_ball_thrown() -> void:
	if pet.sleeping or pet.is_dragging():
		return
	if pet.machine.current_name in ["idle", "walk", "sit", "emote"]:
		get_tree().create_timer(0.35).timeout.connect(func() -> void:
			if ball and not pet.is_dragging() and not pet.sleeping:
				pet.machine.change("fetch"))


func _update_ball(delta: float) -> void:
	if ball == null:
		return
	# Uzun süre yerde kalırsa top kaldırılır.
	if ball.idle_time > 45.0 or _hidden:
		pet.ball = null
		ball.queue_free()
		ball = null


## Zamanı gelen tekrar eden görevi yapar. Yapay zekâ meşgulse görev kuyruğa alınır.
func _run_task(task: Dictionary) -> void:
	var p: Dictionary = task.get("params", {})
	_count("task_done")
	match str(task.action):
		"remind":
			_on_reminder_due(str(p.get("message", "")))
		"check_email":
			if Brain.busy:
				_task_queue.append(task)
				return
			var c: Dictionary = await PetTools.check_email(Brain)
			chat.add_system(Lang.t("Görev: %s") % str(c.summary))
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
			pet.say(Lang.t("Görev zamanı: e-posta taslağını hazırladım, kontrol eder misin?"), 8.0)
		"weather":
			if Brain.busy:
				_task_queue.append(task)
				return
			var city := str(p.get("city", ""))
			var w: Dictionary = await PetTools.weather(Brain, city if not city.is_empty() else PetTools.city_for(Brain))
			chat.add_system(Lang.t("Görev: %s") % str(w.summary))
			if not _hidden:
				pet.say(str(w.summary), 12.0)
		"calendar":
			if Brain.busy:
				_task_queue.append(task)
				return
			var cal: Dictionary = await PetTools.calendar(Brain, 1)
			chat.add_system(Lang.t("Görev: %s") % str(cal.summary))
			if not _hidden:
				pet.say(str(cal.summary), 12.0)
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
	day_log.record("reminder")
	if _hidden:
		_set_hidden(false)
	if chat_input.visible and chat_input.is_empty():
		chat_input.close()
	pet.say(Lang.t("Hatırlatma: %s!") % message.strip_edges().trim_suffix(".").trim_suffix("!"), 20.0)
	pet.emote("jump")
	chat.add_system(Lang.t("Hatırlatma: %s") % message)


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
			if friend:
				friend.set_pet_scale(int(Settings.g("scale")))
				friend.position = friend.home_position()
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

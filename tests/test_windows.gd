extends TestCase
## Pencereler hatasız kurulup açılabiliyor mu (ayarlar, sohbetler, e-posta taslağı)?


func test_windows_build_and_open() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var old_mem: PetMemory = Brain.memory
	Brain.memory = PetMemory.new(temp_path("win_memory.json"))
	Brain.memory.add("user", "Kedim Pamuk hastalandı", PetMemory.now() - 2 * 86400)
	Brain.memory.add("assistant", "Geçmiş olsun!", PetMemory.now() - 2 * 86400)
	Brain.memory.add("user", "Pamuk iyileşti", PetMemory.now() - 60)

	var settings := SettingsWindow.new()
	tree.root.add_child(settings)
	settings.open()
	assert_true(settings.visible)
	settings.hide()

	var chat := ChatWindow.new()
	tree.root.add_child(chat)
	chat.open()
	assert_eq(chat._sessions.size(), 2, "iki ayrı sohbet")
	assert_true("Pamuk iyileşti" in chat._log.get_parsed_text(), "en son sohbet açılmalı")
	assert_true("İlgili sohbetler" in chat._log.get_parsed_text(), "eski kedi sohbetine bağlantı")
	chat._show_session(0)
	assert_true("hastalandı" in chat._log.get_parsed_text())
	chat._search.text = "hastalandı"
	chat._refresh_list()
	assert_eq(chat._shown, [0] as Array[int])
	chat.hide()

	var draft := EmailDraftWindow.new()
	tree.root.add_child(draft)
	draft.open("ayse@ornek.test", "Selam", "Merhaba")
	assert_eq(draft._to.text, "ayse@ornek.test")
	assert_true(draft._send.disabled, "e-posta ayarlanmamışken Gönder kapalı")
	draft.hide()

	for w in [settings, chat, draft]:
		w.queue_free()
	Brain.memory = old_mem
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path("win_memory.json")))


func test_tasks_window() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var old_tasks: TaskScheduler = Brain.tasks
	Brain.tasks = TaskScheduler.new(temp_path("win_tasks.json"))
	var w := TasksWindow.new()
	tree.root.add_child(w)
	w.open()
	w._text.text = "Su iç"
	w._time.text = "15:00"
	w._save()
	assert_eq(Brain.tasks.items.size(), 1)
	assert_eq(Brain.tasks.items[0].params.message, "Su iç")
	w._kind.selected = TaskScheduler.KINDS.find("weekly")
	w._day_boxes[0].button_pressed = true      # Pzt
	w._save()
	assert_eq(Brain.tasks.items[0].schedule.days, [1] as Array[int])
	w._delete()
	assert_eq(Brain.tasks.items.size(), 0)
	w.queue_free()
	Brain.tasks = old_tasks
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path("win_tasks.json")))

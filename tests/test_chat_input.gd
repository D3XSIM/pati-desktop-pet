extends TestCase
## Karakterin üstünde açılan yazı kutusu.


func _make() -> ChatInput:
	var c := ChatInput.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(c)
	return c


func test_open_close() -> void:
	var c := _make()
	assert_false(c.visible, "başta kapalı")
	c.open("Kuki ile konuş…")
	assert_true(c.visible)
	var closed := [false]
	c.closed.connect(func() -> void: closed[0] = true)
	c.close()
	assert_false(c.visible)
	assert_true(closed[0], "closed sinyali gelmeli")
	c.queue_free()


func test_submit_sends_trimmed_text_and_clears() -> void:
	var c := _make()
	c.open("x")
	var got: Array[String] = []
	c.submitted.connect(func(t: String) -> void: got.append(t))
	c._on_submitted("   ")
	assert_eq(got.size(), 0, "boş mesaj gönderilmemeli")
	c.set_text("  Merhaba Kuki!  ")
	c._on_submitted(c._edit.text)
	assert_eq(got, ["Merhaba Kuki!"] as Array[String])
	assert_true(c.is_empty(), "gönderince kutu temizlenmeli")
	c.queue_free()


func test_busy_locks_typing() -> void:
	var c := _make()
	c.open("Nane ile konuş…")
	c.set_busy(true)
	assert_false(c._edit.editable)
	assert_eq(c._edit.placeholder_text, "Düşünüyor…")
	c.set_busy(false)
	assert_true(c._edit.editable)
	assert_eq(c._edit.placeholder_text, "Nane ile konuş…")
	c.queue_free()


func test_follow_stays_above_target_and_inside_area() -> void:
	var c := _make()
	var area := Rect2(0, 0, 1000, 600)
	var pet := Rect2(900, 400, 120, 150)      # sağ kenara taşan karakter
	var r := c.follow(pet, area)
	assert_true(r.end.y <= pet.position.y, "kutu karakterin üstünde olmalı")
	assert_true(r.end.x <= area.end.x and r.position.x >= area.position.x, "pencere içinde kalmalı")
	c.queue_free()


func _bubble() -> SpeechBubble:
	var b := SpeechBubble.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(b)
	return b


func test_short_bubble_does_not_scroll() -> void:
	var b := _bubble()
	b.show_text("Merhaba!", 3.0)
	assert_false(b.is_scrollable())
	b.queue_free()


func test_long_bubble_scrolls_and_stays_small() -> void:
	var b := _bubble()
	var long := "Kuantum, bir temel fiziksel kurallara dayanır. ".repeat(8)
	b.show_text(long, 3.0)
	assert_true(b.is_scrollable(), "uzun cevap kaydırılabilir olmalı")
	var h := b.get_bubble_rect().size.y
	assert_true(h < 200.0, "balon ekranı kaplamamalı: %s" % h)
	assert_eq(b.get_scroll(), 0, "baştan başlamalı")
	await (Engine.get_main_loop() as SceneTree).process_frame
	b.scroll_lines(2.0)
	assert_true(b.get_scroll() > 0, "aşağı kaymalı")
	b.show_text("Kısa.", 3.0)
	assert_false(b.is_scrollable())
	assert_eq(b.get_scroll(), 0, "yeni mesaj başa dönmeli")
	b.queue_free()

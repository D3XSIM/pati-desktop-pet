extends TestCase
## Top oyunu ve çok parçalı fare bölgesi.


func test_mouse_region_parts() -> void:
	var one := MouseRegion.polygon([Rect2(10, 10, 50, 40)] as Array[Rect2])
	assert_eq(one.size(), 4, "tek dikdörtgen eskisi gibi 4 köşe")
	var overlap := MouseRegion.merge_overlapping([Rect2(0, 0, 50, 50), Rect2(40, 40, 50, 50)] as Array[Rect2])
	assert_eq(overlap.size(), 1, "üst üste binenler birleşir")
	var two := MouseRegion.polygon([Rect2(0, 0, 50, 50), Rect2(400, 300, 30, 30)] as Array[Rect2])
	assert_true(two.size() > 8, "iki ayrı parça köprüyle bağlanır")
	assert_eq(two[0], Vector2(0, 0))
	assert_eq(two[two.size() - 1], Vector2(0, 0), "köprü merkeze döner")


func test_ball_falls_bounces_and_rests() -> void:
	var b := PetBall.new()
	b.setup(3, Rect2(0, 0, 800, 600))
	b.position = Vector2(400, 100)
	var bounced := false
	for i in 600:
		b._physics_process(1.0 / 60.0)
		if b.velocity.y < -50.0:
			bounced = true
	assert_true(bounced, "yere çarpınca sekmeli")
	assert_true(b.is_resting(), "sonunda durmalı")
	assert_almost(b.position.y, b.floor_y(), 0.5)
	b.free()


func test_pet_fetches_ball() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var area := Rect2(0, 0, 1400, 700)
	var pet := Pet.new()
	tree.root.add_child(pet)
	pet.setup(PackLoader.load_pack("kuki"), area)
	pet.position = Vector2(300, pet.floor_y())
	var b := PetBall.new()
	tree.root.add_child(b)
	b.setup(pet.scale_factor, area)
	b.position = Vector2(900, b.floor_y())
	pet.ball = b
	var events: Array[String] = []
	pet.interacted.connect(func(k: String) -> void: events.append(k))
	pet.machine.change("fetch")
	var carried := false
	for i in 900:
		pet.machine.update(1.0 / 30.0)
		b._physics_process(1.0 / 30.0)
		carried = carried or b.carried
		if "fetched" in events:
			break
	assert_true(carried, "top ağza alınmalı")
	assert_true("fetched" in events, "top getirilmeli")
	assert_eq(pet.machine.current_name, "emote", "getirince sevinir")
	pet.queue_free()
	b.queue_free()

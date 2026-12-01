class_name FireworksLayer
extends Node2D
## Yılbaşı havai fişekleri: alttan yükselen roketler patlayıp renkli piksellere dağılır.
## Pencere bölgesine her patlama için tek bir dikdörtgen eklenir (rects()); patlama kısa
## sürdüğü için o anda o alanın tıklanmaması sorun olmaz.

const COLORS := [Color(1.0, 0.36, 0.45), Color(1.0, 0.83, 0.25), Color(0.45, 0.85, 1.0),
	Color(0.62, 1.0, 0.5), Color(0.86, 0.55, 1.0), Color(1.0, 0.6, 0.25)]
const GRAVITY := 55.0
const PARTICLES := 26

var area := Rect2()
var px := 2
var _time_left := 0.0
var _spawn_in := 0.0
var _rockets: Array = []     # {pos, vel, top, color}
var _bursts: Array = []      # {parts: [{pos, vel}], age, life, color}


## seconds boyunca, area içinde (genelde karakterin çevresi) havai fişek atar.
func celebrate(burst_area: Rect2, seconds: float, pixel := 2) -> void:
	area = burst_area
	px = maxi(1, pixel)
	_time_left = seconds
	_spawn_in = 0.0
	visible = true
	set_process(true)


func is_active() -> bool:
	return _time_left > 0.0 or not _rockets.is_empty() or not _bursts.is_empty()


func _process(delta: float) -> void:
	if not is_active():
		visible = false
		set_process(false)
		queue_redraw()
		return
	_time_left = maxf(0.0, _time_left - delta)
	_spawn_in -= delta
	if _time_left > 0.0 and _spawn_in <= 0.0:
		_spawn_in = randf_range(0.45, 0.9)
		var x := randf_range(area.position.x + area.size.x * 0.1, area.end.x - area.size.x * 0.1)
		var top := randf_range(area.position.y, area.position.y + area.size.y * 0.45)
		_rockets.append({"pos": Vector2(x, area.end.y), "vel": Vector2(randf_range(-12, 12), -randf_range(260, 330) * px / 2.0),
			"top": top, "color": COLORS[randi() % COLORS.size()]})
	var still: Array = []
	for r: Dictionary in _rockets:
		r.pos = (r.pos as Vector2) + (r.vel as Vector2) * delta
		if (r.pos as Vector2).y <= float(r.top):
			_burst(r.pos, r.color)
		else:
			still.append(r)
	_rockets = still
	var alive: Array = []
	for b: Dictionary in _bursts:
		b.age = float(b.age) + delta
		if float(b.age) >= float(b.life):
			continue
		for p: Dictionary in b.parts:
			p.vel = (p.vel as Vector2) + Vector2(0, GRAVITY * px / 2.0) * delta
			p.pos = (p.pos as Vector2) + (p.vel as Vector2) * delta
		alive.append(b)
	_bursts = alive
	queue_redraw()


func _burst(at: Vector2, color: Color) -> void:
	var parts: Array = []
	for i in PARTICLES:
		var a := TAU * i / PARTICLES + randf_range(-0.08, 0.08)
		var speed := randf_range(55.0, 120.0) * px / 2.0
		parts.append({"pos": at, "vel": Vector2(cos(a), sin(a)) * speed})
	_bursts.append({"parts": parts, "age": 0.0, "life": randf_range(1.3, 1.8), "color": color})


func _draw() -> void:
	for r: Dictionary in _rockets:
		var p := (r.pos as Vector2).floor()
		draw_rect(Rect2(p, Vector2(px, px * 2)), Color(1, 0.95, 0.8))
		draw_rect(Rect2(p + Vector2(0, px * 2), Vector2(px, px * 2)), Color(1, 0.7, 0.3, 0.6))
	for b: Dictionary in _bursts:
		var fade := 1.0 - float(b.age) / float(b.life)
		var c: Color = b.color
		c.a = clampf(fade * 1.4, 0.0, 1.0)
		var s := px * (2 if fade > 0.5 else 1)
		for p: Dictionary in b.parts:
			draw_rect(Rect2((p.pos as Vector2).floor(), Vector2(s, s)), c)
			if fade > 0.6:   # parlak çekirdek
				draw_rect(Rect2((p.pos as Vector2).floor(), Vector2(px, px)), Color(1, 1, 1, c.a))


## Pencere bölgesi: her roket ve her patlama için bir dikdörtgen.
func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not visible:
		return out
	for r: Dictionary in _rockets:
		out.append(Rect2((r.pos as Vector2).floor(), Vector2(px, px * 4)))
	for b: Dictionary in _bursts:
		var box := Rect2((b.parts[0].pos as Vector2), Vector2.ZERO)
		for p: Dictionary in b.parts:
			box = box.expand(p.pos)
		out.append(box.grow(px * 2))
	return out

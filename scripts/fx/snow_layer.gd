class_name SnowLayer
extends Node2D
## Ekranda hafif kar yağışı (piksel art kar taneleri).
## Windows'ta pencerenin yalnızca tıklanabilir bölgesi görünür; bu yüzden her tanenin küçük
## dikdörtgeni bölgeye eklenir (rects()). Taneler küçük olduğu için tıklamayı fark edilir
## biçimde engellemez.

const COUNT_PER_1000PX := 40
const CORE := Color(1.0, 1.0, 1.0, 0.95)
const ARM := Color(0.80, 0.89, 1.0, 0.9)

var area := Rect2()
var px := 2                      # bir kar pikselinin boyutu (karakter ölçeğiyle aynı)
var _flakes: Array = []          # [{pos: Vector2, speed: float, drift: float, phase: float, big: bool}]
var _time := 0.0


func start(screen_area: Rect2, pixel := 2) -> void:
	area = screen_area
	px = maxi(1, pixel)
	_flakes.clear()
	var n := maxi(12, int(area.size.x / 1000.0 * COUNT_PER_1000PX))
	for i in n:
		_flakes.append(_new_flake(randf_range(area.position.y, area.end.y)))
	visible = true
	set_process(true)


func stop() -> void:
	_flakes.clear()
	visible = false
	set_process(false)
	queue_redraw()


func is_snowing() -> bool:
	return visible and not _flakes.is_empty()


func _new_flake(y: float) -> Dictionary:
	return {
		"pos": Vector2(randf_range(area.position.x, area.end.x), y),
		"speed": randf_range(22.0, 48.0) * px / 2.0,
		"drift": randf_range(6.0, 16.0) * px / 2.0,
		"phase": randf() * TAU,
		"big": randf() < 0.35,
	}


func _process(delta: float) -> void:
	if _flakes.is_empty():
		return
	_time += delta
	for i in _flakes.size():
		var f: Dictionary = _flakes[i]
		var p: Vector2 = f.pos
		p.y += float(f.speed) * delta
		p.x += sin(_time * 0.9 + float(f.phase)) * float(f.drift) * delta
		if p.y > area.end.y:
			_flakes[i] = _new_flake(area.position.y - 4.0 * px)
			continue
		f.pos = p
	queue_redraw()


func _draw() -> void:
	for f: Dictionary in _flakes:
		var p := (f.pos as Vector2).floor()
		if bool(f.big):
			# + biçiminde tane: ortası beyaz, kolları açık mavi (beyaz zeminde de görünür)
			draw_rect(Rect2(p + Vector2(px, 0), Vector2(px, px)), ARM)
			draw_rect(Rect2(p + Vector2(0, px), Vector2(px, px)), ARM)
			draw_rect(Rect2(p + Vector2(2 * px, px), Vector2(px, px)), ARM)
			draw_rect(Rect2(p + Vector2(px, 2 * px), Vector2(px, px)), ARM)
			draw_rect(Rect2(p + Vector2(px, px), Vector2(px, px)), CORE)
		else:
			draw_rect(Rect2(p, Vector2(px, px)), CORE)


## Pencere bölgesine eklenecek dikdörtgenler (her tane için bir tane).
func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not visible:
		return out
	for f: Dictionary in _flakes:
		var s := px * (3 if bool(f.big) else 1)
		out.append(Rect2((f.pos as Vector2).floor(), Vector2(s, s)))
	return out

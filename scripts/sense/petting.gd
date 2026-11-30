class_name PettingDetector
extends RefCounted
## Fareyle sevmeyi algılar: imleç karakterin üstündeyken (tıklamadan) sağa-sola gidip gelirse
## "seviliyor" sayılır. Gerçek sevme hareketi gibi birkaç kez yön değiştirmek gerekir;
## üstünden geçip gitmek sayılmaz.

const WINDOW := 1.2          # son bu kadar saniyedeki hareketlere bakılır
const NEED_TURNS := 3        # en az bu kadar yön değiştirme
const NEED_DISTANCE := 60.0  # toplam en az bu kadar piksel
const COOLDOWN := 2.5        # art arda tetiklenmesin

var _moves: Array = []       # [[zaman, mesafe], ...]
var _turns: Array[float] = []
var _last_dir := 0
var _cooldown_until := -INF


## Yatay fare hareketini işler. Sevme algılandıysa true döner.
func feed(dx: float, t: float) -> bool:
	if absf(dx) < 1.0:
		return false
	var dir := 1 if dx > 0.0 else -1
	if _last_dir != 0 and dir != _last_dir:
		_turns.append(t)
	_last_dir = dir
	_moves.append([t, absf(dx)])
	while not _moves.is_empty() and t - float(_moves[0][0]) > WINDOW:
		_moves.pop_front()
	while not _turns.is_empty() and t - _turns[0] > WINDOW:
		_turns.pop_front()
	if t < _cooldown_until:
		return false
	var distance := 0.0
	for m in _moves:
		distance += float(m[1])
	if _turns.size() >= NEED_TURNS and distance >= NEED_DISTANCE:
		_cooldown_until = t + COOLDOWN
		_moves.clear()
		_turns.clear()
		return true
	return false


func reset() -> void:
	_moves.clear()
	_turns.clear()
	_last_dir = 0

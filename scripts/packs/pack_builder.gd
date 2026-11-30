class_name PackBuilder
extends RefCounted
## Görsellerden (her poz için bir görsel) Pati sprite paketi üretir. Arayüzü yoktur.
##
## tools/pixel_art_import.py (büyük görseli piksel art'a çevirme) ve tools/build_art_packs.py
## (pozlardan kareler, efektler, gölge) araçlarının GDScript karşılığıdır; uygulama içindeki
## Karakter Oluşturucu (CharacterCreator) bunu kullanır. Python gerekmez.
##
##   var poz := PackBuilder.to_pixel_art(Image.load_from_file("oturuyor.png"))
##   var sonuc := PackBuilder.build({"name": "Boncuk", ...}, {"oturuyor": poz})
##   PackBuilder.save_pack(sonuc, "user://packs/boncuk")

const FRAME := Vector2i(96, 96)
const ANCHOR := Vector2i(48, 91)
## Bir pozun sığabileceği en büyük boyut (kareye sığsın, üstte efektlere yer kalsın).
const MAX_POSE := Vector2i(92, 88)
const SHADOW := Color8(52, 26, 48, 64)
const REQUIRED_POSE := "oturuyor"
## Desteklenen pozlar. Yalnızca "oturuyor" zorunlu; eksikler onunla doldurulur.
const POSES: Array[String] = ["oturuyor", "yuruyor", "uyuyor", "seviniyor", "saskin", "goz_kirpiyor"]

## Arka plan rengine bu kadar yakın (|dr|+|dg|+|db|) pikseller arka plan sayılır.
const BG_TOLERANCE := 66
## Normal (piksel art olmayan) görseller en fazla bu boyuta küçültülüp işlenir.
const WORK_SIZE := 640
## Piksel ızgarası en fazla bu kadar hücre içerebilir (daha büyüğü zaten küçültülür).
const MAX_CELLS := 256 * 256
const PIXEL_ART_META := "pati_pixel_art"
const SCALE_META := "pati_scale"
const SOURCE_META := "pati_source_size"

# Efekt renkleri ve çizimleri (tools/draw_pixel_pets.py ve build_art_packs.py ile aynı).
const FX_COLORS := {
	"h": "ff5a7a", "H": "ffb0c0", "z": "a9b8ff", "n": "7cc8ff", "g": "e4dcf0",
	"s": "fff1a8", "S": "ffffff", "q": "7ccfff", "C": "b8bfd8", "c": "8c93b3", "d": "5aa8ff",
}
const HEART := [".hh.hh.", "hHhhhhh", "hhhhhhh", ".hhhhh.", "..hhh..", "...h..."]
const ZED := ["zzzz", "...z", "..z.", ".z..", "zzzz"]
const SMALLZ := ["zzz", ".z.", "zzz"]
const NOTE := ["..nnnn", "..n..n", "..n..n", "nnn.nnn", "nnn.nnn"]
const SPARK := ["..s..", "..s..", "ssSss", "..s..", "..s.."]
const TINY := [".s.", "sSs", ".s."]
const CLOUD := [".....CCC.....", "...CCCCCCC.CC", ".CCCCCCCCCCCC", "CCCCCCCCCCCCC", ".ccccccccccc."]
const DROP := ["d", "d"]
const BANG := ["h", "h", "h", ".", "h"]
const DOT := ["gg", "gg"]

# Müzik notası: art/_fx/nota.png (proje sahibinin çizimi). Dışa aktarılmış sürümde art/ klasörü
# olmadığı için aynı çizimin bir kopyası burada da var.
const NOTE_FILE := "res://art/_fx/nota.png"
const NOTE_ART := [
	"............aaaaaba", ".......aaaaabbbccba", ".......abbccccdddba", ".......acdddaaaaaba",
	".......acaaa....aba", ".......aca....aaaba", ".......aca..aabbbca", ".......aca.abccccca",
	"...aaaaacaaccccccda", ".aaeeeefcaadccccda.", "aegffffhca.adddaa..", "affffffaa...aaa....",
	"affffhha...........", "ahhhhaa............", ".aaaa..............",
]
const NOTE_COLORS := {
	"a": "1e3048", "b": "b4f6d8", "c": "54ccc6", "d": "248a96",
	"e": "fce496", "f": "fcc660", "g": "fcf6e4", "h": "d28430",
}

# Kulaklık renkleri (notanın paletinden).
const HP_OUT := Color8(30, 48, 72)
const HP_MAIN := Color8(95, 211, 198)
const HP_DARK := Color8(40, 150, 155)
const HP_SHINE := Color8(210, 250, 242)

static var _note_cache: Image


# ------------------------------------------------------------ Görsel → piksel art


## Büyük bir görseli (yapay zekâ çizimi, büyütülmüş piksel art, elle çizim) saydam arka planlı,
## keskin kenarlı küçük bir piksel art poza çevirir.
##  - Saydam değilse arka plan kenarlardan doldurularak silinir (renk toleranslı).
##  - Büyütülmüş piksel art ise ızgara bulunur ve her hücrenin ortası okunur (gerçek boyut).
##  - Değilse karakter target_height piksel boyuna küçültülür (hücre ortalaması).
##    scale > 0 verilirse boy yerine bu oran kullanılır (kaynakta kaç piksel = 1 piksel); aynı
##    karakterin pozları böylece aynı büyüklükte olur (bkz. relative_scale).
##  - Benzer renkler birleştirilir, boşluklar kırpılır.
## Görsel boşsa ya da içinde karakter bulunamazsa null döner.
static func to_pixel_art(img: Image, target_height := 80, scale := 0.0) -> Image:
	if img == null or img.is_empty():
		return null
	target_height = clampi(target_height, 8, MAX_POSE.y)
	var src := _rgba(img)
	var transparent := _is_transparent(src)

	# 1) Büyütülmüş piksel art: ızgarayı bul, hücreleri oku.
	var grid := _detect_grid(src)
	if not grid.is_empty():
		var cells := _sample_cells(src, grid)
		if float(cells.uniformity) >= 0.8:
			var small: Image = cells.image
			if not transparent:
				_remove_background(small, true, false)
			small = _crop(small)
			if small != null and small.get_height() >= 10 and small.get_width() >= 4:
				# Temiz (tam katlı) piksel art'ta tek piksellik renkler (göz parıltısı, allık) korunur.
				var min_count := 1 if bool(grid.exact) else 3
				var cell_scale := 1.0
				if small.get_width() > MAX_POSE.x or small.get_height() > MAX_POSE.y:
					cell_scale = maxf(float(small.get_height()) / target_height, float(small.get_width()) / MAX_POSE.x)
					small = _downsample(small, cell_scale)
					min_count = 3
				return _mark(_crop(_snap_colors(small, min_count)), float(grid.p) * cell_scale, img)

	# 2) Normal görsel: işlem boyutuna (en yakın komşu ile) küçült, arka planı sil, kırp, küçült.
	var work := src
	var longest := maxi(src.get_width(), src.get_height())
	var k := 1.0   # işlem boyutu / kaynak boyutu
	if longest > WORK_SIZE:
		work = src.duplicate() as Image
		k = float(WORK_SIZE) / longest
		work.resize(maxi(1, roundi(src.get_width() * k)), maxi(1, roundi(src.get_height() * k)), Image.INTERPOLATE_NEAREST)
	if transparent:
		_threshold_alpha(work)
	else:
		_remove_background(work, false, true)
	var content := _crop(work)
	if content == null:
		return null
	var cw := content.get_width()
	var ch := content.get_height()
	var s := scale * k if scale > 0.0 else float(ch) / target_height
	s = maxf(s, maxf(float(ch) / MAX_POSE.y, float(cw) / MAX_POSE.x))   # kareye sığmalı
	if s > 1.0:
		content = _downsample(content, s)
	return _mark(_crop(_snap_colors(content)), maxf(s, 1.0) / k, img)


## to_pixel_art çıktısını işaretler: build tekrar çevirmesin (ör. dikdörtgen, kenarları tamamen
## dolu bir poz arka planlı sanılmasın) ve diğer pozlar aynı ölçekle çevrilebilsin.
static func _mark(img: Image, scale: float, source: Image) -> Image:
	if img != null:
		img.set_meta(PIXEL_ART_META, true)
		img.set_meta(SCALE_META, scale)
		img.set_meta(SOURCE_META, maxi(source.get_width(), source.get_height()))
	return img


## reference (to_pixel_art çıktısı, ör. oturuyor pozu) ile aynı büyüklükte çıkması için source
## görseline verilecek scale. Görseller aynı çerçevede çizilmiş sayılır (uzun kenar oranı).
## Bilinmiyorsa 0 (görsel kendi boyuna göre çevrilir).
static func relative_scale(reference: Image, source: Image) -> float:
	if reference == null or source == null or not reference.has_meta(SCALE_META):
		return 0.0
	var ref_size := float(reference.get_meta(SOURCE_META, 0))
	if ref_size <= 0.0:
		return 0.0
	return float(reference.get_meta(SCALE_META)) * maxi(source.get_width(), source.get_height()) / ref_size


## Görsel büyütülmüş piksel art ise bir çizim pikselinin kaç gerçek piksel olduğunu döndürür,
## değilse 0.
static func detect_period(img: Image) -> float:
	if img == null or img.is_empty():
		return 0.0
	var src := _rgba(img)
	var grid := _detect_grid(src)
	if grid.is_empty() or float(_sample_cells(src, grid).uniformity) < 0.8:
		return 0.0
	return float(grid.p)


static func _rgba(img: Image) -> Image:
	var out := img.duplicate() as Image
	if out.is_compressed():
		out.decompress()
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	return out


## Görselin belirgin bir kısmı (≥ %1) zaten saydamsa true.
static func _is_transparent(img: Image) -> bool:
	if img.detect_alpha() == Image.ALPHA_NONE:
		return false
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var step := maxi(1, int(sqrt(float(w * h) / 20000.0)))
	var total := 0
	var clear := 0
	for y in range(0, h, step):
		for x in range(0, w, step):
			total += 1
			if data[(y * w + x) * 4 + 3] < 128:
				clear += 1
	return clear * 100 >= total


static func _threshold_alpha(img: Image) -> void:
	var data := img.get_data()
	for i in range(3, data.size(), 4):
		data[i] = 255 if data[i] >= 128 else 0
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)


## Saydam olmayan piksellerin çevresine kırpar; hiç piksel yoksa null.
static func _crop(img: Image) -> Image:
	var r := img.get_used_rect()
	if r.size.x <= 0 or r.size.y <= 0:
		return null
	if r.position == Vector2i.ZERO and r.size == img.get_size():
		return img
	return img.get_region(r)


# ------------------------------------------------------------ Arka plan


## Kenarlardan başlayıp arka plan rengine yakın pikselleri doldurarak siler.
## holes: karakterin içinde kalan, arka planla aynı renkteki ≥ 6 piksellik boşlukları da siler
##        (piksel art'ta kuyruk ile gövde arası gibi; göz parıltıları korunur).
## fringe: arka plana komşu, arka plana oldukça yakın tek sıra kenar piksellerini de siler
##         (yumuşak kenarlı çizimlerde açık renkli hale kalmasın).
static func _remove_background(img: Image, holes: bool, fringe: bool) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var bg := _border_color(data, w, h)
	# 0 = bakılmadı, 1 = arka plan, 2 = karakter
	var state := PackedByteArray()
	state.resize(w * h)
	state.fill(0)
	var queue := PackedInt32Array()
	for x in w:
		queue.append(x)
		queue.append((h - 1) * w + x)
	for y in h:
		queue.append(y * w)
		queue.append(y * w + w - 1)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		if state[i] != 0:
			continue
		if _bg_dist(data, i * 4, bg) > BG_TOLERANCE:
			state[i] = 2
			continue
		state[i] = 1
		var x := i % w
		if x > 0:
			queue.append(i - 1)
		if x < w - 1:
			queue.append(i + 1)
		if i >= w:
			queue.append(i - w)
		if i + w < w * h:
			queue.append(i + w)

	if holes:
		_remove_holes(data, state, w, h, bg)

	if fringe:
		var extra := PackedInt32Array()
		for i in w * h:
			if state[i] == 1 or _bg_dist(data, i * 4, bg) > BG_TOLERANCE * 2:
				continue
			var x := i % w
			if (x > 0 and state[i - 1] == 1) or (x < w - 1 and state[i + 1] == 1) \
					or (i >= w and state[i - w] == 1) or (i + w < w * h and state[i + w] == 1):
				extra.append(i)
		for i in extra:
			state[i] = 1

	for i in w * h:
		data[i * 4 + 3] = 0 if state[i] == 1 or data[i * 4 + 3] < 128 else 255
	img.set_data(w, h, false, Image.FORMAT_RGBA8, data)


## Karakterin içinde kalmış, arka planla neredeyse aynı renkte ve en az 6 piksellik bölgeler.
static func _remove_holes(data: PackedByteArray, state: PackedByteArray, w: int, h: int, bg: Color) -> void:
	var seen := PackedByteArray()
	seen.resize(w * h)
	seen.fill(0)
	for start in w * h:
		if state[start] == 1 or seen[start] == 1 or _bg_dist(data, start * 4, bg) > 18:
			continue
		var comp := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < comp.size():
			var i := comp[head]
			head += 1
			var x := i % w
			for n in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
				var j: int = n
				if j < 0 or j >= w * h or seen[j] == 1 or state[j] == 1 or _bg_dist(data, j * 4, bg) > 18:
					continue
				seen[j] = 1
				comp.append(j)
		if comp.size() >= 6:
			for i in comp:
				state[i] = 1


## Kenar piksellerinde en sık görülen renk (saydam kenar = arka plan zaten saydam).
static func _border_color(data: PackedByteArray, w: int, h: int) -> Color:
	var counts := {}
	var sums := {}
	var idx := PackedInt32Array()
	for x in w:
		idx.append(x)
		idx.append((h - 1) * w + x)
	for y in range(1, h - 1):
		idx.append(y * w)
		idx.append(y * w + w - 1)
	for i in idx:
		var o := i * 4
		if data[o + 3] < 128:
			continue
		var key := ((data[o] >> 4) << 8) | ((data[o + 1] >> 4) << 4) | (data[o + 2] >> 4)
		counts[key] = int(counts.get(key, 0)) + 1
		var s: Vector3 = sums.get(key, Vector3.ZERO)
		sums[key] = s + Vector3(data[o], data[o + 1], data[o + 2])
	var best := -1
	for key in counts:
		if best < 0 or int(counts[key]) > int(counts[best]):
			best = key
	if best < 0:
		return Color8(255, 255, 255)
	var avg: Vector3 = sums[best] / float(counts[best])
	return Color8(roundi(avg.x), roundi(avg.y), roundi(avg.z))


## Pikselin arka plan rengine uzaklığı (saydam piksel = 0, yani arka plan).
static func _bg_dist(data: PackedByteArray, o: int, bg: Color) -> int:
	if data[o + 3] < 128:
		return 0
	return absi(data[o] - bg.r8) + absi(data[o + 1] - bg.g8) + absi(data[o + 2] - bg.b8)


# ------------------------------------------------------------ Piksel ızgarası


## Büyütülmüş piksel art'ın ızgarasını arar: {p, ox, oy, score} ya da {} (piksel art değil).
static func _detect_grid(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	if w < 30 or h < 30:
		return {}
	var hi := minf(60.0, minf(w, h) / 8.0)
	if hi < 5.0:
		return {}
	var data := img.get_data()
	var prof_x := _edge_profile(data, w, h, true)
	var prof_y := _edge_profile(data, w, h, false)
	# Tam sayı katıyla (en yakın komşu) büyütülmüş temiz piksel art: kenarlar tam ızgarada.
	var ex := _exact_period(prof_x, hi)
	var ey := _exact_period(prof_y, hi)
	if ex.z >= 0.9 and ey.z >= 0.9:
		var p := minf(ex.x, ey.x)
		if is_zero_approx(fmod(maxf(ex.x, ey.x), p)) and (w / p) * (h / p) <= MAX_CELLS:
			return {"p": p, "ox": fmod(ex.y, p), "oy": fmod(ey.y, p), "score": minf(ex.z, ey.z), "exact": true}
	# Bulanık / tam olmayan büyütme: kenarlara en iyi oturan ızgara.
	var gx := _best_period(prof_x, 5.0, hi)
	var gy := _best_period(prof_y, 5.0, hi)
	if gx.z < 0.3 or gy.z < 0.3:
		return {}
	if absf(gx.x - gy.x) > 0.15 * maxf(gx.x, gy.x):
		return {}
	var p := (gx.x + gy.x) / 2.0
	if (w / p) * (h / p) > MAX_CELLS:
		return {}
	return {"p": p, "ox": gx.y, "oy": gy.y, "score": minf(gx.z, gy.z), "exact": false}


## Her sütundaki (columns=true) ya da satırdaki güçlü renk değişimi sayısı.
static func _edge_profile(data: PackedByteArray, w: int, h: int, columns: bool) -> PackedInt32Array:
	var prof := PackedInt32Array()
	prof.resize(w if columns else h)
	prof.fill(0)
	if columns:
		var step := maxi(1, int(h / 400.0))
		for y in range(0, h, step):
			var row := y * w
			for x in range(1, w):
				if _px_diff(data, (row + x) * 4, (row + x - 1) * 4) > 90:
					prof[x] += 1
	else:
		var step := maxi(1, int(w / 400.0))
		for y in range(1, h):
			for x in range(0, w, step):
				if _px_diff(data, (y * w + x) * 4, ((y - 1) * w + x) * 4) > 90:
					prof[y] += 1
	return prof


## İki piksel arasındaki fark; saydam pikseller saydam beyaz sayılır.
static func _px_diff(data: PackedByteArray, a: int, b: int) -> int:
	var ta := data[a + 3] < 128
	var tb := data[b + 3] < 128
	if ta and tb:
		return 0
	var ra := 255 if ta else data[a]
	var ga := 255 if ta else data[a + 1]
	var ba := 255 if ta else data[a + 2]
	var rb := 255 if tb else data[b]
	var gb := 255 if tb else data[b + 1]
	var bb := 255 if tb else data[b + 2]
	return absi(ra - rb) + absi(ga - gb) + absi(ba - bb) + (255 if ta != tb else 0)


## Güçlü kenar konumları arasındaki farkların ortak böleni: Vector3(periyot, kaydırma, kenarların
## ızgaraya düşen oranı). Bulunamazsa güven 0.
static func _exact_period(prof: PackedInt32Array, hi: float) -> Vector3:
	var total := 0
	var peak := 0
	for v in prof:
		total += v
		peak = maxi(peak, v)
	if total < 20:
		return Vector3.ZERO
	var g := 0
	var first := -1
	var strong := 0
	for x in prof.size():
		if prof[x] * 50 < peak:   # zayıf (gürültü) kenarları atla
			continue
		strong += 1
		if first < 0:
			first = x
		else:
			g = _gcd(g, x - first)
	if strong < 4 or g < 3 or g > hi:
		return Vector3.ZERO
	var off := first % g
	var hit := 0
	for x in prof.size():
		if prof[x] > 0 and x % g == off:
			hit += prof[x]
	return Vector3(g, off, float(hit) / total)


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var t := a % b
		a = b
		b = t
	return a


## Kenar konumlarına en iyi oturan ızgara: Vector3(periyot, kaydırma, güven).
## (pixel_art_import.py best_period ile aynı yöntem; 0.2 piksel hassasiyet.)
static func _best_period(prof: PackedInt32Array, lo: float, hi: float) -> Vector3:
	var xs := PackedInt32Array()
	var vs := PackedInt32Array()
	var total := 0
	for x in prof.size():
		if prof[x] > 0:
			xs.append(x)
			vs.append(prof[x])
			total += prof[x]
	if total < 20:
		return Vector3(lo, 0.0, 0.0)
	var best_score := 0.0
	var best_p := lo
	var best_off := 0.0
	var bins := PackedFloat32Array()
	bins.resize(40)
	var uniform := PackedFloat32Array()
	uniform.resize(40)
	for p10 in range(int(lo * 10), int(hi * 10) + 1, 2):
		var p := p10 / 10.0
		bins.fill(0.0)
		uniform.fill(0.0)
		for k in xs.size():
			bins[int(fmod(float(xs[k]), p) / p * 40.0) % 40] += vs[k]
		# Karşılaştırma için her konumda bir kenar olsaydı (rastgele): konumlar tam sayı
		# olduğundan küçük adımlarda kenarlar zaten birkaç kutuya düşer.
		for x in prof.size():
			uniform[int(fmod(float(x), p) / p * 40.0) % 40] += 1.0
		# kenarlar ızgara çizgisinin ±1.5 pikselinde toplanmalı
		var win := maxi(1, roundi(40.0 * 1.5 / p))
		var best_w := _best_window(bins, win)
		var score := best_w.x / total - _best_window(uniform, win).x / prof.size()   # rastgeleye göre kazanç
		var off_b := int(best_w.y)
		if score > best_score + 0.01:
			best_score = score
			best_p = p
			best_off = off_b / 40.0 * p
	return Vector3(best_p, best_off, best_score)


## Dairesel 40 kutuda ±win genişliğindeki en dolu pencere: Vector2(toplam, merkez).
static func _best_window(bins: PackedFloat32Array, win: int) -> Vector2:
	var best := Vector2(-1.0, 0.0)
	for o in 40:
		var sc := 0.0
		for k in range(-win, win + 1):
			sc += bins[posmod(o + k, 40)]
		if sc > best.x:
			best = Vector2(sc, o)
	return best


## Her hücrenin ortasından 4x4 örnek alır, en çok görülen rengi seçer.
## {image: hücre başına bir piksel, uniformity: hücrelerin ne kadar tek renk olduğu (0-1)}
static func _sample_cells(img: Image, grid: Dictionary) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var p: float = grid.p
	var ox: float = grid.ox
	var oy: float = grid.oy
	var cols := int((w - ox) / p)
	var rows := int((h - oy) / p)
	var out := Image.create_empty(maxi(1, cols), maxi(1, rows), false, Image.FORMAT_RGBA8)
	var winners := PackedInt32Array()
	var agree := PackedFloat32Array()
	var fracs := [0.3, 0.45, 0.6, 0.75]
	for j in rows:
		for i in cols:
			var votes := {}
			var sums := {}
			var n := 0
			for fy in fracs:
				for fx in fracs:
					var xx := int(ox + (i + fx) * p)
					var yy := int(oy + (j + fy) * p)
					if xx < 0 or yy < 0 or xx >= w or yy >= h:
						continue
					var o := (yy * w + xx) * 4
					var key := -1
					if data[o + 3] >= 128:
						key = ((data[o] >> 3) << 10) | ((data[o + 1] >> 3) << 5) | (data[o + 2] >> 3)
					votes[key] = int(votes.get(key, 0)) + 1
					var s: Vector3 = sums.get(key, Vector3.ZERO)
					sums[key] = s + Vector3(data[o], data[o + 1], data[o + 2])
					n += 1
			var best := -2
			for key in votes:
				if best == -2 or int(votes[key]) > int(votes[best]):
					best = key
			winners.append(best)
			agree.append(float(votes.get(best, 0)) / maxi(1, n))
			if best >= 0:
				var avg: Vector3 = sums[best] / float(votes[best])
				out.set_pixel(i, j, Color8(roundi(avg.x), roundi(avg.y), roundi(avg.z)))
	# Tek renklilik: en sık renk (büyük ihtimalle arka plan) dışındaki hücrelerin ortalaması.
	var freq := {}
	for k in winners:
		freq[k] = int(freq.get(k, 0)) + 1
	var common := -2
	for k in freq:
		if common == -2 or int(freq[k]) > int(freq[common]):
			common = k
	var sum := 0.0
	var count := 0
	for idx in winners.size():
		if winners[idx] != common:
			sum += agree[idx]
			count += 1
	return {"image": out, "uniformity": sum / count if count > 0 else 0.0}


# ------------------------------------------------------------ Küçültme ve renkler


## Saydam arka planlı görseli s kat küçültür. Her hedef piksel kaynaktaki hücresinin
## ortalamasıdır; hücrenin yarısından azı doluysa saydam.
static func _downsample(img: Image, s: float) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	if s <= 1.0:
		return img
	var ow := maxi(1, roundi(w / s))
	var oh := maxi(1, roundi(h / s))
	var sx := float(w) / ow
	var sy := float(h) / oh
	var data := img.get_data()
	var out := Image.create_empty(ow, oh, false, Image.FORMAT_RGBA8)
	var nx := clampi(int(ceil(sx)), 1, 6)
	var ny := clampi(int(ceil(sy)), 1, 6)
	for y in oh:
		for x in ow:
			var r := 0
			var g := 0
			var b := 0
			var filled := 0
			var total := 0
			for j in ny:
				var yy := mini(h - 1, int((y + (j + 0.5) / ny) * sy))
				for i in nx:
					var xx := mini(w - 1, int((x + (i + 0.5) / nx) * sx))
					var o := (yy * w + xx) * 4
					total += 1
					if data[o + 3] >= 128:
						filled += 1
						r += data[o]
						g += data[o + 1]
						b += data[o + 2]
			if filled * 2 >= total and filled > 0:
				out.set_pixel(x, y, Color8(roundi(float(r) / filled), roundi(float(g) / filled), roundi(float(b) / filled)))
	return out


## Benzer renkleri birleştirir: sık kullanılan renkler palet olur, diğerleri en yakına çekilir.
## Saydamlık da 0/255 olur (yumuşak kenar kalmaz).
## min_count: bundan az pikselde geçen renkler palete girmez, en yakın renge çekilir
## (sıkıştırma gürültüsünü temizler).
static func _snap_colors(img: Image, min_count := 3, max_colors := 32) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var counts := {}
	var sums := {}
	for i in w * h:
		var o := i * 4
		if data[o + 3] < 128:
			continue
		var key := ((data[o] >> 3) << 10) | ((data[o + 1] >> 3) << 5) | (data[o + 2] >> 3)
		counts[key] = int(counts.get(key, 0)) + 1
		var s: Vector3 = sums.get(key, Vector3.ZERO)
		sums[key] = s + Vector3(data[o], data[o + 1], data[o + 2])
	var keys := counts.keys()
	keys.sort_custom(func(a: int, b: int) -> bool: return int(counts[a]) > int(counts[b]))
	var palette: Array[Vector3] = []
	for key in keys:
		var c: Vector3 = sums[key] / float(counts[key])
		if not palette.is_empty() and int(counts[key]) < min_count:
			continue
		var far := true
		for q in palette:
			if absf(c.x - q.x) + absf(c.y - q.y) + absf(c.z - q.z) <= 36.0:
				far = false
				break
		if far:
			palette.append(c)
			if palette.size() >= max_colors:
				break
	if palette.is_empty():
		_threshold_alpha(img)
		return img
	var cache := {}
	for i in w * h:
		var o := i * 4
		if data[o + 3] < 128:
			data[o + 3] = 0
			continue
		data[o + 3] = 255
		var key := (data[o] << 16) | (data[o + 1] << 8) | data[o + 2]
		var q: Vector3
		if cache.has(key):
			q = cache[key]
		else:
			var best := INF
			for c in palette:
				var d := absf(data[o] - c.x) + absf(data[o + 1] - c.y) + absf(data[o + 2] - c.z)
				if d < best:
					best = d
					q = c
			cache[key] = q
		data[o] = roundi(q.x)
		data[o + 1] = roundi(q.y)
		data[o + 2] = roundi(q.z)
	img.set_data(w, h, false, Image.FORMAT_RGBA8, data)
	return img


# ------------------------------------------------------------ Paket üretimi


## Pozlardan paket üretir.
## info: {id?, name, species, personality, author, license?}
## poses: {poz_adı: Image} — to_pixel_art çıktısı ya da büyük/arka planlı görsel (o zaman
##        burada çevrilir). "oturuyor" zorunlu; eksik pozların yerine o kullanılır.
## Dönüş: {ok: true, pet_json: Dictionary, sheet: Image} ya da {ok: false, error: String}
static func build(info: Dictionary, poses: Dictionary) -> Dictionary:
	var name := str(info.get("name", "")).strip_edges()
	if name.is_empty():
		return {"ok": false, "error": Lang.t("Karaktere bir ad ver.")}
	var ready := prepare_poses(poses)
	if not ready.has(REQUIRED_POSE):
		return {"ok": false, "error": Lang.t("'Oturuyor' pozu zorunlu: onun için bir görsel seç.")}
	var id := str(info.get("id", "")).strip_edges()
	if id.is_empty():
		id = slug(name)
	var outline := _outline_color(ready)
	var anims := animation_specs()
	var cols := 0
	for a in anims:
		cols = maxi(cols, (a.frames as Array).size())
	var sheet := Image.create_empty(cols * FRAME.x, anims.size() * FRAME.y, false, Image.FORMAT_RGBA8)
	var anim_json := {}
	for row in anims.size():
		var a: Dictionary = anims[row]
		var frames: Array = a.frames
		for col in frames.size():
			var f := render_frame(ready, frames[col], outline)
			sheet.blit_rect(f, Rect2i(Vector2i.ZERO, FRAME), Vector2i(col * FRAME.x, row * FRAME.y))
		anim_json[a.name] = {"row": row, "frames": frames.size(), "fps": a.fps, "loop": a.loop}

	var species := str(info.get("species", "")).strip_edges()
	var personality := str(info.get("personality", "")).strip_edges()
	if personality.is_empty():
		# i18n-skip-begin (pakete yazılan varsayılan Türkçe kişilik; arayüz metni değil)
		personality = "%s adında sevimli bir %s karakterisin. Kullanıcının ekranında yaşıyorsun. Kısa, sıcak ve neşeli konuşursun." % [name, species if not species.is_empty() else "masaüstü"]
		# i18n-skip-end
	var pet := {
		"format": 1, "type": "sprite", "id": id, "name": name, "species": species,
		"author": str(info.get("author", "")).strip_edges(),
		"license": str(info.get("license", "Tasarımcısına aittir")),  # i18n-skip
		"sprite_sheet": "sprites.png",
		"frame_size": [FRAME.x, FRAME.y], "anchor": [ANCHOR.x, ANCHOR.y],
		"walk_speed": int(info.get("walk_speed", 40)),
		"animations": anim_json,
		"personality": personality,
		"phrases": default_phrases(name),
	}
	return {"ok": true, "pet_json": pet, "sheet": sheet}


## pet.json + sprites.png dosyalarını dir klasörüne yazar (klasörü oluşturur).
## Dönüş: "" (başarılı) ya da hata mesajı.
static func save_pack(result: Dictionary, dir: String) -> String:
	if not bool(result.get("ok", false)):
		return str(result.get("error", Lang.t("Paket üretilemedi.")))
	var sheet := result.get("sheet") as Image
	var pet: Variant = result.get("pet_json")
	if sheet == null or typeof(pet) != TYPE_DICTIONARY:
		return Lang.t("Paket eksik: sprites.png ya da pet.json yok.")
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		return Lang.t("Klasör oluşturulamadı: %s (%s)") % [dir, error_string(err)]
	err = sheet.save_png(dir.path_join("sprites.png"))
	if err != OK:
		return Lang.t("sprites.png yazılamadı (%s)") % error_string(err)
	var f := FileAccess.open(dir.path_join("pet.json"), FileAccess.WRITE)
	if f == null:
		return Lang.t("pet.json yazılamadı (%s)") % error_string(FileAccess.get_open_error())
	f.store_string(JSON.stringify(pet, "\t", false) + "\n")
	f.close()
	return ""


## Klasör adı / paket kimliği: "Pamuk Şeker" → "pamuk-seker".
static func slug(name: String) -> String:
	var map := {
		"ç": "c", "Ç": "c", "ğ": "g", "Ğ": "g", "ı": "i", "İ": "i", "ö": "o", "Ö": "o",
		"ş": "s", "Ş": "s", "ü": "u", "Ü": "u", "â": "a", "Â": "a", "î": "i", "Î": "i", "û": "u", "Û": "u",
	}
	var out := ""
	var dash := false
	for ch in name:
		var c: String = map.get(ch, ch)
		c = c.to_lower()
		var code := c.unicode_at(0)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			if dash and not out.is_empty():
				out += "-"
			out += c
			dash = false
		else:
			dash = true
	return out if not out.is_empty() else "karakter"


## Varsayılan cümleler (pet.json "phrases"). Kullanıcı paketine yazılır; arayüz metni değildir.
# i18n-skip-begin
static func default_phrases(name: String) -> Dictionary:
	return {
		"greet": ["Selam! Ben %s." % name, "Hoş geldin!", "Seni bekliyordum!"],
		"hungry": ["Karnım guruldadı...", "Bir şeyler atıştırsak mı?", "Yemek saati mi?"],
		"fed": ["Nefis, teşekkürler!", "Ağzına sağlık!", "Mmm, tam istediğim gibi!"],
		"petted": ["Hıh hıh, çok güzel!", "Bir daha!", "Sen en iyisisin!"],
		"play": ["Oyun zamanı!", "Yakala beni!", "Hadi, bir tur daha!"],
		"sleepy": ["Gözlerim kapanıyor...", "Biraz kestireceğim.", "Esneme... hıııh."],
		"wake": ["Uyandım! Ne kaçırdım?", "Günaydın!", "Ne güzel bir uykuydu!"],
		"happy": ["Bugün harika bir gün!", "Seni çok seviyorum!", "Mutluluktan uçuyorum!"],
		"sad": ["Biraz yalnız hissediyorum...", "Benimle biraz vakit geçirir misin?", "Mızz..."],
		"bored": ["Sıkıldım...", "Hadi bir şeyler yapalım!", "Bugün ne yapsak?"],
		"poke": ["Hey!", "Gıdıklanıyorum!", "Hı?"],
		"thrown": ["Uçuyoruuum!", "Yavaş ol!", "Başım döndü..."],
		"no_brain": ["Hı? (Şu an düşünemiyorum, ayarlardan bir model bağla.)", "Kafam boş ama kalbim dolu!"],
	}
# i18n-skip-end


## Animasyon listesi (yerleşik paketlerle aynı ad, hız ve kare işlemleri).
## Kare: {pose, dy?, dx?, breath?, headphones?, fx?, fx_frame?}
static func animation_specs() -> Array[Dictionary]:
	var sit := "oturuyor"
	var walk := "yuruyor"
	var sleep := "uyuyor"
	var joy := "seviniyor"
	var wow := "saskin"
	return [
		{"name": "idle", "fps": 2, "loop": true, "frames": [{"pose": sit}, {"pose": sit, "breath": true}]},
		{"name": "blink", "fps": 3, "loop": false, "frames": [{"pose": "goz_kirpiyor"}]},
		{"name": "look", "fps": 2, "loop": true, "frames": [{"pose": sit}, {"pose": sit, "breath": true}]},
		{"name": "walk", "fps": 8, "loop": true, "frames": [
			{"pose": walk}, {"pose": walk, "dy": -2}, {"pose": walk, "dy": -3}, {"pose": walk, "dy": -1}]},
		{"name": "crouch", "fps": 4, "loop": true, "frames": [{"pose": sit, "breath": true}]},
		{"name": "jump", "fps": 8, "loop": false, "frames": [
			{"pose": sit, "breath": true}, {"pose": joy, "dy": -3}, {"pose": joy, "dy": -5}, {"pose": walk, "dy": -2}]},
		{"name": "fall", "fps": 6, "loop": true, "frames": [{"pose": wow, "dy": -2}, {"pose": wow, "dy": -2, "dx": 1}]},
		{"name": "dragged", "fps": 5, "loop": true, "frames": [{"pose": wow, "dx": -1}, {"pose": wow, "dx": 1}]},
		{"name": "sit", "fps": 2, "loop": true, "frames": [{"pose": sit}, {"pose": sit, "breath": true}]},
		{"name": "sleep", "fps": 2, "loop": true, "frames": [
			{"pose": sleep, "fx": "zzz", "fx_frame": 0}, {"pose": sleep, "fx": "zzz", "fx_frame": 1, "breath": true},
			{"pose": sleep, "fx": "zzz", "fx_frame": 2}, {"pose": sleep, "fx": "zzz", "fx_frame": 3, "breath": true}]},
		{"name": "happy", "fps": 8, "loop": true, "frames": [
			{"pose": joy, "fx": "hearts", "fx_frame": 0}, {"pose": joy, "dy": -3, "fx": "hearts", "fx_frame": 1},
			{"pose": joy, "dy": -5, "fx": "hearts", "fx_frame": 2}, {"pose": joy, "dy": -3, "fx": "hearts", "fx_frame": 3}]},
		{"name": "talk", "fps": 6, "loop": true, "frames": [{"pose": sit}, {"pose": sit, "breath": true}]},
		{"name": "dance", "fps": 6, "loop": true, "frames": [
			{"pose": sit, "headphones": true, "dx": -1, "fx": "notes", "fx_frame": 0},
			{"pose": sit, "headphones": true, "dy": -2, "fx": "notes", "fx_frame": 1},
			{"pose": sit, "headphones": true, "dx": 1, "fx": "notes", "fx_frame": 2},
			{"pose": sit, "headphones": true, "dy": -2, "fx": "notes", "fx_frame": 3}]},
		{"name": "think", "fps": 3, "loop": true, "frames": [
			{"pose": wow, "fx": "dots", "fx_frame": 1}, {"pose": wow, "fx": "dots", "fx_frame": 2},
			{"pose": wow, "fx": "dots", "fx_frame": 3}, {"pose": wow, "fx": "dots", "fx_frame": 0}]},
		{"name": "wave", "fps": 4, "loop": true, "frames": [
			{"pose": joy, "fx": "spark", "fx_frame": 0}, {"pose": joy, "dy": -2, "fx": "spark", "fx_frame": 1},
			{"pose": joy, "fx": "spark", "fx_frame": 2}, {"pose": joy, "dy": -2, "fx": "spark", "fx_frame": 1}]},
		{"name": "sad", "fps": 3, "loop": true, "frames": [
			{"pose": sit, "fx": "rain", "fx_frame": 0}, {"pose": sit, "breath": true, "fx": "rain", "fx_frame": 1},
			{"pose": sit, "fx": "rain", "fx_frame": 2}, {"pose": sit, "breath": true, "fx": "rain", "fx_frame": 3}]},
		{"name": "love", "fps": 4, "loop": true, "frames": [
			{"pose": sit, "fx": "hearts", "fx_frame": 0}, {"pose": sit, "fx": "hearts", "fx_frame": 1},
			{"pose": sit, "breath": true, "fx": "hearts", "fx_frame": 2}, {"pose": sit, "fx": "hearts", "fx_frame": 3}]},
		{"name": "surprised", "fps": 6, "loop": true, "frames": [
			{"pose": wow, "fx": "bang", "fx_frame": 0}, {"pose": wow, "dy": -3, "fx": "bang", "fx_frame": 1},
			{"pose": wow, "dy": -2, "fx": "bang", "fx_frame": 0}, {"pose": wow, "fx": "bang", "fx_frame": 1}]},
		{"name": "read", "fps": 2, "loop": true, "frames": [
			{"pose": sit}, {"pose": sit}, {"pose": sit, "breath": true},
			{"pose": sit}, {"pose": sit}, {"pose": sit, "breath": true}]},
		{"name": "listen", "fps": 3, "loop": true, "frames": [
			{"pose": sit, "headphones": true, "fx": "notes", "fx_frame": 0},
			{"pose": sit, "headphones": true, "dy": -1, "fx": "notes", "fx_frame": 1},
			{"pose": sit, "headphones": true, "breath": true, "fx": "notes", "fx_frame": 2},
			{"pose": sit, "headphones": true, "dy": -1, "fx": "notes", "fx_frame": 3}]},
	]


## Pozları kareye hazırlar: bilinmeyenleri atar, büyük ya da arka planlı olanları çevirir,
## saydamlığı 0/255 yapar ve kırpar.
static func prepare_poses(poses: Dictionary) -> Dictionary:
	var ready := {}
	# Önce oturuyor: çevrilmesi gereken diğer pozlar onunla aynı ölçekte çevrilir.
	var order: Array = poses.keys()
	order.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) == REQUIRED_POSE and str(b) != REQUIRED_POSE)
	for key in order:
		var pose_name := str(key)
		if not POSES.has(pose_name) or not (poses[key] is Image):
			continue
		var img: Image = poses[key]
		if img.is_empty():
			continue
		var p := _rgba(img)
		if img.has_meta(PIXEL_ART_META):
			p = _crop(p)
			if p != null:
				for m in [PIXEL_ART_META, SCALE_META, SOURCE_META]:
					if img.has_meta(m):
						p.set_meta(m, img.get_meta(m))
		elif p.get_width() > MAX_POSE.x or p.get_height() > MAX_POSE.y or not _is_transparent(p):
			p = to_pixel_art(img, 80, relative_scale(ready.get(REQUIRED_POSE), img))
		else:
			_threshold_alpha(p)
			p = _crop(p)
		if p != null:
			ready[pose_name] = p
	return ready


## Tek bir animasyon karesi (önizleme için). poses: prepare_poses çıktısı ya da ham pozlar.
static func preview(poses: Dictionary, anim := "idle", frame := 0) -> Image:
	var ready := prepare_poses(poses)
	if not ready.has(REQUIRED_POSE):
		return null
	for a in animation_specs():
		if a.name == anim:
			var frames: Array = a.frames
			return render_frame(ready, frames[clampi(frame, 0, frames.size() - 1)], _outline_color(ready))
	return null


## Bir kare çizer (build_art_packs.py build_frame): gölge, poz (+nefes, kaydırma), kulaklık, efekt.
## poses: prepare_poses çıktısı; eksik poz yerine "oturuyor" kullanılır.
static func render_frame(poses: Dictionary, spec: Dictionary, outline: Color) -> Image:
	var f := Image.create_empty(FRAME.x, FRAME.y, false, Image.FORMAT_RGBA8)
	var pose: Image = poses.get(str(spec.get("pose", REQUIRED_POSE)), poses[REQUIRED_POSE])
	if bool(spec.get("breath", false)):
		pose = _breathe(pose)
	var w := pose.get_width()
	var h := pose.get_height()
	_shadow(f, ANCHOR.x, ANCHOR.y + 1.5, w * 0.42, 2.6)
	var left := ANCHOR.x - int(w / 2.0) + int(spec.get("dx", 0))
	var top := ANCHOR.y + 1 - h + int(spec.get("dy", 0))
	f.blend_rect(pose, Rect2i(Vector2i.ZERO, pose.get_size()), Vector2i(left, top))
	if bool(spec.get("headphones", false)):
		_draw_headphones(f, pose, left, top)

	var fx := str(spec.get("fx", ""))
	var i := int(spec.get("fx_frame", 0))
	var fw := FRAME.x
	var right := mini(fw - 16, left + w - 4)
	match fx:
		"hearts":
			_stamp(f, HEART, right, maxi(1, top - 2 - i * 2), outline)
			if i % 2 == 1:
				_stamp(f, HEART, maxi(1, left - 10), top + 10 - i * 2, outline)
		"zzz":
			_stamp(f, SMALLZ, right - 4, maxi(1, top - 4 - i * 2), outline)
			if i >= 1:
				_stamp(f, ZED, mini(fw - 10, right + 4), maxi(1, top - 14 - i * 2), outline)
		"notes":
			var note := _note_image()
			var nw := note.get_width()
			var x := mini(fw - nw, left + w - 8) if i % 2 == 0 else maxi(0, left - nw + 10)
			f.blend_rect(note, Rect2i(Vector2i.ZERO, note.get_size()), Vector2i(x, maxi(0, top - 4 - (i % 3) * 3)))
		"dots":
			for k in i:
				_stamp(f, DOT, right - 6 + k * 6, maxi(1, top - k * 3), outline)
		"rain":
			var cx := maxi(1, mini(fw - 28, ANCHOR.x - 13))
			var cy := maxi(1, top - 18)
			var offs := [4, 12, 20]
			for k in offs.size():
				_stamp(f, DROP, cx + int(offs[k]), cy + 11 + (i * 2 + k * 3) % 7, outline)
			_stamp(f, CLOUD, cx, cy, outline)
		"bang":
			_stamp(f, BANG, right + 2, maxi(1, top - 4 - (i % 2) * 2), outline)
		"spark":
			_stamp(f, SPARK, maxi(1, left - 8 + i), top + 26 - i, outline, 1)
			_stamp(f, TINY, mini(fw - 4, right + 8), top + 4 + i * 2, outline, 1)
			_stamp(f, TINY, maxi(1, left - 2), top + i, outline, 1)
	return f


## Nefes: alttaki 12 satır (patiler) sabit, üst kısım 1 piksel aşağı çöker.
static func _breathe(pose: Image) -> Image:
	var w := pose.get_width()
	var h := pose.get_height()
	var cut := maxi(1, h - 12)
	var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	out.blit_rect(pose, Rect2i(0, 0, w, cut), Vector2i(0, 1))
	if h - cut - 1 > 0:
		out.blit_rect(pose, Rect2i(0, cut + 1, w, h - cut - 1), Vector2i(0, cut + 1))
	return out


static func _shadow(f: Image, cx: float, cy: float, rx: float, ry: float) -> void:
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			if pow((x + 0.5 - cx) / rx, 2) + pow((y + 0.5 - cy) / ry, 2) <= 1.0:
				_put(f, x, y, SHADOW)


static func _put(f: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < f.get_width() and y < f.get_height():
		f.set_pixel(x, y, c)


## Küçük bir efekt çizimini scale katı büyüklükte, dış hatları kontur rengiyle basar.
static func _stamp(f: Image, rows: Array, x0: int, y0: int, outline: Color, scale := 2) -> void:
	var mask := {}
	for j in rows.size():
		var row: String = rows[j]
		for i in row.length():
			var ch := row[i]
			if ch == ".":
				continue
			var c := Color.html(str(FX_COLORS[ch]))
			for a in scale:
				for b in scale:
					mask[Vector2i(x0 + i * scale + a, y0 + j * scale + b)] = c
	for p in mask:
		var v: Vector2i = p
		for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not mask.has(v + n):
				_put(f, v.x + n.x, v.y + n.y, outline)
	for p in mask:
		var v: Vector2i = p
		_put(f, v.x, v.y, mask[p])


## Önden duran bir pozda başın yanları ve tepesi: Vector4i(sol_x, sağ_x, kulaklık_y, tepe_y).
## Kulaklıklar başın en geniş olduğu satıra (yanaklar), bant başın tepesine oturur.
static func _head_geometry(pose: Image) -> Vector4i:
	var w := pose.get_width()
	var h := pose.get_height()
	var best := Vector3i(-1, -1, -1)
	for y in range(int(h * 0.22), int(h * 0.5)):
		var first := -1
		var last := -1
		for x in w:
			if pose.get_pixel(x, y).a > 0.5:
				if first < 0:
					first = x
				last = x
		if first >= 0 and (best.x < 0 or last - first > best.y - best.x):
			best = Vector3i(first, last, y)
	if best.x < 0:
		return Vector4i(-1, -1, -1, -1)
	var cx := int((best.x + best.y) / 2.0)
	var top := 0
	for y in h:
		if pose.get_pixel(cx, y).a > 0.5:
			top = y
			break
	return Vector4i(best.x, best.y, best.z, top)


## Poza kulaklık çizer: başın üstünden geçen bant + iki yanda yuvarlak kulaklık.
static func _draw_headphones(f: Image, pose: Image, ox: int, oy: int) -> void:
	var g := _head_geometry(pose)
	if g.x < 0 or g.y - g.x < 6:
		return
	var left := g.x
	var right := g.y
	var cup_y := g.z
	var cx := (left + right) / 2.0
	var band_y0 := cup_y - 7
	var apex := g.w - 1
	# Bant: iki uç ve tepe noktasından geçen parabol, 2 piksel kalın, konturlu.
	var pts: Array[Vector2i] = []
	for x in range(left + 1, right):
		var t := (x - cx) / ((right - left) / 2.0)
		pts.append(Vector2i(x, roundi(apex + (band_y0 - apex) * t * t)))
	for p in pts:
		for dy in [-1, 2]:
			_put(f, ox + p.x, oy + p.y + dy, HP_OUT)
	for p in pts:
		_put(f, ox + p.x, oy + p.y, HP_MAIN)
		_put(f, ox + p.x, oy + p.y + 1, HP_DARK)
	# Bant ile kulaklık arasındaki dikey parça
	for side_x in [left + 1, right - 1]:
		for y in range(band_y0, cup_y - 3):
			for dx in [-1, 0, 1]:
				_put(f, ox + side_x + dx, oy + y, HP_OUT if dx != 0 else HP_MAIN)
	# Kulaklıklar: 7x11, köşeleri yuvarlak
	for side_x in [left, right]:
		var x0: int = side_x - 3
		var y0 := cup_y - 5
		for y in 11:
			for x in 7:
				if (x == 0 or x == 6) and (y == 0 or y == 10):
					continue
				var c := HP_MAIN
				if x == 0 or x == 6 or y == 0 or y == 10:
					c = HP_OUT
				elif x == 1 or y == 1:
					c = HP_SHINE if (x == 1 and y >= 2 and y <= 5) else HP_MAIN
				elif x >= 4 or y >= 8:
					c = HP_DARK
				_put(f, ox + x0 + x, oy + y0 + y, c)


## Pozlardaki en koyu renk: efektlerin konturu bununla çizilir.
static func _outline_color(poses: Dictionary) -> Color:
	var best := Color8(50, 25, 40)
	var best_sum := INF
	var names := poses.keys()
	names.sort()
	for n in names:
		var img: Image = poses[n]
		var data := img.get_data()
		for o in range(0, data.size(), 4):
			if data[o + 3] < 128:
				continue
			var s := data[o] + data[o + 1] + data[o + 2]
			if s < best_sum:
				best_sum = s
				best = Color8(data[o], data[o + 1], data[o + 2])
	return best


static func _note_image() -> Image:
	if _note_cache != null:
		return _note_cache
	var path := ProjectSettings.globalize_path(NOTE_FILE)
	if not path.is_empty() and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			_note_cache = _rgba(img)
			_threshold_alpha(_note_cache)
			return _note_cache
	var rows: Array = NOTE_ART
	var out := Image.create_empty((rows[0] as String).length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				out.set_pixel(x, y, Color.html(str(NOTE_COLORS[row[x]])))
	_note_cache = out
	return out

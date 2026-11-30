extends Node
## Pati Paketlerini bulur ve yükler (autoload: PackLoader).
##
## Bir paket = içinde pet.json olan bir klasör. İki tür var:
##   "sprite" → 2D piksel art: sprites.png (her animasyon bir satır) + pet.json
##   "voxel"  → 3D model: her parça (gövde, kafa, kulak...) bir kutu listesi
##
## Arama yerleri:
##   res://packs/   (uygulamayla gelen paketler)
##   user://packs/  (kullanıcının eklediği paketler)
## Ayrıntılar: docs/pet-pack-format.md

const BUILTIN_DIR := "res://packs"
const USER_DIR := "user://packs"
const REQUIRED_PARTS := ["body", "head"]
const MAX_BOXES := 2000


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(USER_DIR)


## Bulunan tüm paketler: [{id, name, dir}]
func list_packs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen := {}
	for base in [USER_DIR, BUILTIN_DIR]:   # kullanıcı paketi aynı kimlikteki yerleşik paketi ezer
		if not DirAccess.dir_exists_absolute(base):
			continue
		for folder in DirAccess.get_directories_at(base):
			var dir: String = base.path_join(folder)
			var info := read_pack_json(dir)
			if info.is_empty():
				continue
			var id := str(info.get("id", folder))
			if seen.has(id):
				continue
			seen[id] = true
			result.append({"id": id, "name": str(info.get("name", id)), "dir": dir})
	return result


func read_pack_json(dir: String) -> Dictionary:
	var path := dir.path_join("pet.json")
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Geçersiz pet.json: %s" % path)
		return {}
	return data


## Paketi yükler. Hata olursa yerleşik "kuki" paketine düşer.
## Dönen sözlük: pet.json içeriği + "dir" + (sprite: "frames", "used_rect") ya da (voxel: "palette_colors")
func load_pack(id: String) -> Dictionary:
	for p in list_packs():
		if p.id == id:
			var pack := load_pack_from_dir(p.dir)
			if not pack.is_empty():
				return pack
	if id != "kuki":
		push_warning("'%s' paketi yüklenemedi, varsayılan paket kullanılıyor." % id)
		return load_pack("kuki")
	return {}


func load_pack_from_dir(dir: String) -> Dictionary:
	var info := read_pack_json(dir)
	if info.is_empty():
		return {}
	var errors := validate(info)
	if not errors.is_empty():
		push_warning("Paket hatalı (%s): %s" % [dir, ", ".join(errors)])
		return {}
	info["dir"] = dir
	if is_voxel(info):
		info["palette_colors"] = parse_palette(info.palette)
		return info
	var texture := _load_texture(dir.path_join(str(info.get("sprite_sheet", "sprites.png"))))
	if texture == null:
		return {}
	info["frames"] = build_sprite_frames(info, texture)
	info["used_rect"] = used_rect(info, texture)
	return info


static func is_voxel(info: Dictionary) -> bool:
	return str(info.get("type", "sprite")) == "voxel"


static func parse_palette(palette: Dictionary) -> Dictionary:
	var out := {}
	for key in palette:
		out[str(key)] = Color.html(str(palette[key]))
	return out


## pet.json'u denetler; hata mesajlarının listesini döndürür (boş = geçerli).
static func validate(info: Dictionary) -> Array[String]:
	var kind := str(info.get("type", "sprite"))
	if kind == "sprite":
		return validate_sprite(info)
	if kind != "voxel":
		return ["'type' alanı \"sprite\" ya da \"voxel\" olmalı"] as Array[String]
	return validate_voxel(info)


static func validate_sprite(info: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var anims: Variant = info.get("animations")
	if typeof(anims) != TYPE_DICTIONARY:
		errors.append("'animations' eksik")
		return errors
	if not anims.has("idle"):
		errors.append("'idle' animasyonu eksik")
	for name in anims:
		var a: Variant = anims[name]
		if typeof(a) != TYPE_DICTIONARY or not a.has("row") or not a.has("frames") or int(a.get("frames", 0)) < 1:
			errors.append("'%s' animasyonunda 'row' ve 'frames' (en az 1) olmalı" % name)
	var fs: Variant = info.get("frame_size", [96, 96])
	if typeof(fs) != TYPE_ARRAY or fs.size() != 2 or int(fs[0]) <= 0 or int(fs[1]) <= 0:
		errors.append("'frame_size' [genişlik, yükseklik] olmalı")
	return errors


static func validate_voxel(info: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var palette: Variant = info.get("palette")
	if typeof(palette) != TYPE_DICTIONARY or palette.is_empty():
		errors.append("'palette' eksik")
		palette = {}
	else:
		for key in palette:
			if not Color.html_is_valid(str(palette[key])):
				errors.append("'%s' rengi geçersiz: %s" % [key, palette[key]])
	var parts: Variant = info.get("parts")
	if typeof(parts) != TYPE_DICTIONARY:
		errors.append("'parts' eksik")
		return errors
	for name in REQUIRED_PARTS:
		if not parts.has(name):
			errors.append("'%s' parçası eksik" % name)
	var total := 0
	for name in parts:
		var p: Variant = parts[name]
		if typeof(p) != TYPE_DICTIONARY:
			errors.append("'%s' parçası bir nesne olmalı" % name)
			continue
		var parent := str(p.get("parent", "root"))
		if parent != "root" and not parts.has(parent):
			errors.append("'%s' parçasının ebeveyni '%s' yok" % [name, parent])
		var boxes: Variant = p.get("boxes", [])
		if typeof(boxes) != TYPE_ARRAY:
			errors.append("'%s' parçasında 'boxes' bir liste olmalı" % name)
			continue
		for b in boxes:
			total += 1
			if typeof(b) != TYPE_ARRAY or b.size() != 7:
				errors.append("'%s' parçasında kutu [x, y, z, g, y, d, \"renk\"] olmalı" % name)
				break
			if not palette.has(str(b[6])):
				errors.append("'%s' parçasında paletteki olmayan renk: %s" % [name, b[6]])
				break
	if total > MAX_BOXES:
		errors.append("çok fazla kutu (%d > %d)" % [total, MAX_BOXES])
	if errors.is_empty() and _has_cycle(parts):
		errors.append("parçalar arasında döngü var (bir parça kendi atası olamaz)")
	var rs: Variant = info.get("render_size", [48, 48])
	if typeof(rs) != TYPE_ARRAY or rs.size() != 2 or int(rs[0]) < 16 or int(rs[0]) > 256 or int(rs[1]) < 16 or int(rs[1]) > 256:
		errors.append("'render_size' 16-256 arası [genişlik, yükseklik] olmalı")
	return errors


static func _has_cycle(parts: Dictionary) -> bool:
	for name in parts:
		var seen := {}
		var cur := str(name)
		while cur != "root" and parts.has(cur):
			if seen.has(cur):
				return true
			seen[cur] = true
			cur = str(parts[cur].get("parent", "root"))
	return false


func build_sprite_frames(info: Dictionary, texture: Texture2D) -> SpriteFrames:
	var fs: Array = info.get("frame_size", [96, 96])
	var w := int(fs[0])
	var h := int(fs[1])
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var anims: Dictionary = info.animations
	for name in anims:
		var a: Dictionary = anims[name]
		frames.add_animation(name)
		frames.set_animation_speed(name, float(a.get("fps", 6)))
		frames.set_animation_loop(name, bool(a.get("loop", true)))
		for i in int(a.frames):
			var atlas := AtlasTexture.new()
			atlas.atlas = texture
			atlas.region = Rect2(i * w, int(a.row) * h, w, h)
			frames.add_frame(name, atlas)
	return frames


## Tüm karelerde dolu (saydam olmayan) piksellerin birleşimi: tıklama alanı bu kadar olur.
func used_rect(info: Dictionary, texture: Texture2D) -> Rect2:
	var fs: Array = info.get("frame_size", [96, 96])
	var w := int(fs[0])
	var h := int(fs[1])
	var img := texture.get_image()
	if img == null:
		return Rect2(0, 0, w, h)
	if img.is_compressed():
		img.decompress()
	var r := Rect2i()
	var first := true
	for name in info.animations:
		var a: Dictionary = info.animations[name]
		for i in int(a.frames):
			var region := Rect2i(i * w, int(a.row) * h, w, h).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
			if region.size == Vector2i.ZERO:
				continue
			var used := img.get_region(region).get_used_rect()
			if used.size == Vector2i.ZERO:
				continue
			r = used if first else r.merge(used)
			first = false
	return Rect2(r) if not first else Rect2(0, 0, w, h)


func _load_texture(path: String) -> Texture2D:
	# Yerleşik paketler Godot tarafından içe aktarılır (dışa aktarılmış sürümde de çalışır).
	if path.begins_with("res://"):
		var tex := load(path) as Texture2D
		if tex == null:
			push_warning("Sprite sayfası yüklenemedi: %s" % path)
		return tex
	# Kullanıcı paketleri ham PNG olarak okunur.
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		push_warning("Sprite sayfası okunamadı: %s" % path)
		return null
	return ImageTexture.create_from_image(img)


func user_packs_dir() -> String:
	return ProjectSettings.globalize_path(USER_DIR)

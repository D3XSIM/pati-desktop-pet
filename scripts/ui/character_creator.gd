class_name CharacterCreator
extends Window
## Karakter Oluşturucu: her poz için bir görsel seçilir (yapay zekâ çizimi, elle çizim ya da
## büyütülmüş piksel art), görseller piksel art'a çevrilir ve kullanıcı paket klasörüne
## (user://packs/<kimlik>/) bir sprite paketi yazılır. Asıl iş PackBuilder'da.

signal pack_created(id: String)

const POSE_LABELS := {
	"oturuyor": "Oturuyor (zorunlu)",
	"yuruyor": "Yürüyor",
	"uyuyor": "Uyuyor",
	"seviniyor": "Seviniyor",
	"saskin": "Şaşkın",
	"goz_kirpiyor": "Göz kırpıyor",
}
const PREVIEW_SIZE := 192

## Paketlerin yazılacağı klasör (testlerde geçici bir klasörle değiştirilir).
var packs_dir := "user://packs"

var _poses := {}          # poz adı → piksel art Image
var _sources := {}        # poz adı → seçilen asıl görsel (ölçek değişince yeniden çevrilir)
var _pose_previews := {}  # poz adı → TextureRect
var _pose_notes := {}     # poz adı → Label
var _pose_clear := {}     # poz adı → "Kaldır" düğmesi
var _name: LineEdit
var _species: LineEdit
var _personality: TextEdit
var _author: LineEdit
var _preview: TextureRect
var _status: Label
var _dialog: FileDialog
var _dialog_pose := ""
var _confirm: ConfirmationDialog


func _init() -> void:
	title = "Karakter Oluştur"
	size = Vector2i(560, 700)
	min_size = Vector2i(460, 520)
	transient = true
	always_on_top = true
	visible = false
	wrap_controls = true
	close_requested.connect(hide)

	var root := UIHelpers.make_root(self)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)

	v.add_child(UIHelpers.note("Her poz için bir görsel seç: yapay zekâyla üretilmiş, elle çizilmiş ya da büyütülmüş piksel art olabilir. Arka plan silinir, görsel piksel art'a çevrilir. Karakter sağa baksın. Yalnızca 'Oturuyor' zorunlu; eksik pozların yerine o kullanılır."))

	_name = LineEdit.new()
	_name.placeholder_text = "ör. Boncuk"
	_name.text_changed.connect(func(_t: String) -> void: _set_status(""))
	UIHelpers.row(v, "Ad", _name)
	_species = LineEdit.new()
	_species.placeholder_text = "ör. tavşan"
	UIHelpers.row(v, "Tür", _species)
	_personality = TextEdit.new()
	_personality.placeholder_text = "Yapay zekâya karakteri anlatan 2-4 cümle. Boş bırakılırsa basit bir tanım yazılır."
	_personality.custom_minimum_size.y = 80
	_personality.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	UIHelpers.row(v, "Kişilik", _personality)
	_author = LineEdit.new()
	_author.placeholder_text = "senin adın"
	UIHelpers.row(v, "Yazar", _author)

	v.add_child(HSeparator.new())
	for pose in PackBuilder.POSES:
		_build_pose_row(v, pose)

	v.add_child(HSeparator.new())
	var center := CenterContainer.new()
	var preview_box := VBoxContainer.new()
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(PREVIEW_SIZE, PREVIEW_SIZE)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview_box.add_child(_preview)
	var cap := UIHelpers.note("Önizleme (boşta)")
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_box.add_child(cap)
	center.add_child(preview_box)
	v.add_child(center)

	_status = UIHelpers.note("")
	root.add_child(_status)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	var create := Button.new()
	create.text = "Oluştur"
	create.pressed.connect(_on_create_pressed)
	var close := Button.new()
	close.text = "Kapat"
	close.pressed.connect(hide)
	buttons.add_child(create)
	buttons.add_child(close)
	root.add_child(buttons)

	_dialog = FileDialog.new()
	_dialog.use_native_dialog = true
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.filters = PackedStringArray(["*.png, *.webp, *.jpg, *.jpeg ; Görseller"])
	_dialog.title = "Görsel seç"
	_dialog.file_selected.connect(func(path: String) -> void: load_pose_file(_dialog_pose, path))
	add_child(_dialog)

	_confirm = ConfirmationDialog.new()
	_confirm.title = "Karakter zaten var"
	_confirm.ok_button_text = "Üzerine yaz"
	_confirm.cancel_button_text = "Vazgeç"
	_confirm.confirmed.connect(func() -> void: create_pack(true))
	add_child(_confirm)
	_refresh_preview()


func _build_pose_row(parent: Control, pose: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = str(POSE_LABELS.get(pose, pose))
	l.custom_minimum_size.x = 150
	h.add_child(l)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(48, 48)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	h.add_child(thumb)
	var pick := Button.new()
	pick.text = "Görsel seç…"
	pick.pressed.connect(func() -> void:
		_dialog_pose = pose
		_dialog.popup_centered())
	h.add_child(pick)
	var clear := Button.new()
	clear.text = "Kaldır"
	clear.disabled = true
	clear.pressed.connect(func() -> void: clear_pose(pose))
	h.add_child(clear)
	var note := UIHelpers.note("")
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(note)
	parent.add_child(h)
	_pose_previews[pose] = thumb
	_pose_notes[pose] = note
	_pose_clear[pose] = clear
	_update_pose_row(pose)


func open() -> void:
	if visible:
		grab_focus()
	else:
		popup_centered()


## Dosyadan bir poz yükler ve piksel art'a çevirir. Dönüş: "" ya da hata mesajı.
func load_pose_file(pose: String, path: String) -> String:
	var img := Image.new()
	var err := img.load(path)
	if err != OK or img.is_empty():
		var msg := Lang.t("Görsel açılamadı: %s (%s)") % [path.get_file(), error_string(err)]
		_set_status(msg, false)
		return msg
	return set_pose_image(pose, img)


## Bir pozun görselini ayarlar (piksel art'a çevirerek). Dönüş: "" ya da hata mesajı.
## Diğer pozlar "oturuyor" ile aynı ölçekte çevrilir; o değişirse hepsi yeniden çevrilir.
func set_pose_image(pose: String, img: Image) -> String:
	if not PackBuilder.POSES.has(pose):
		return Lang.t("Bilinmeyen poz: %s") % pose
	var pixel := _convert(pose, img)
	if pixel == null:
		var msg := Lang.t("%s: görselde karakter bulunamadı (arka plan tek renk ya da saydam olmalı).") % Lang.t(str(POSE_LABELS.get(pose, pose)))
		_set_status(msg, false)
		return msg
	_sources[pose] = img
	_poses[pose] = pixel
	if pose == PackBuilder.REQUIRED_POSE:
		for other in _sources:
			if other != pose:
				var again := _convert(other, _sources[other])
				if again != null:
					_poses[other] = again
					_update_pose_row(other)
	_update_pose_row(pose)
	_refresh_preview()
	_set_status("")
	return ""


func _convert(pose: String, img: Image) -> Image:
	var scale := 0.0
	if pose != PackBuilder.REQUIRED_POSE:
		scale = PackBuilder.relative_scale(_poses.get(PackBuilder.REQUIRED_POSE), img)
	return PackBuilder.to_pixel_art(img, 80, scale)


func clear_pose(pose: String) -> void:
	_poses.erase(pose)
	_sources.erase(pose)
	_update_pose_row(pose)
	_refresh_preview()


func get_pose(pose: String) -> Image:
	return _poses.get(pose) as Image


func _update_pose_row(pose: String) -> void:
	var thumb: TextureRect = _pose_previews.get(pose)
	var note: Label = _pose_notes.get(pose)
	var clear: Button = _pose_clear.get(pose)
	if thumb == null:
		return
	var img := get_pose(pose)
	thumb.texture = ImageTexture.create_from_image(img) if img != null else null
	clear.disabled = img == null
	if img != null:
		note.text = Lang.t("%d×%d piksel") % [img.get_width(), img.get_height()]
	elif pose == PackBuilder.REQUIRED_POSE:
		note.text = "gerekli"
	else:
		note.text = "boş: oturuyor kullanılır"


func _refresh_preview() -> void:
	var frame: Image = PackBuilder.preview(_poses) if _poses.has(PackBuilder.REQUIRED_POSE) else null
	_preview.texture = ImageTexture.create_from_image(frame) if frame != null else null


func _info() -> Dictionary:
	var name := _name.text.strip_edges()
	return {
		"id": PackBuilder.slug(name),
		"name": name,
		"species": _species.text.strip_edges(),
		"personality": _personality.text.strip_edges(),
		"author": _author.text.strip_edges(),
	}


func _on_create_pressed() -> void:
	var r := create_pack(false)
	if bool(r.get("exists", false)):
		_confirm.dialog_text = Lang.t("'%s' klasöründe zaten bir karakter var. Üzerine yazılsın mı?") % str(r.id)
		_confirm.popup_centered()


## Paketi üretir ve kaydeder.
## Dönüş: {ok, id, dir} ya da {ok: false, error, exists?} (exists: klasör var, onay gerekli).
func create_pack(overwrite := false) -> Dictionary:
	var info := _info()
	if str(info.name).is_empty():
		return _fail("Karaktere bir ad ver.")
	if not _poses.has(PackBuilder.REQUIRED_POSE):
		return _fail("'Oturuyor' pozu zorunlu: onun için bir görsel seç.")
	var id: String = info.id
	if DirAccess.dir_exists_absolute("res://packs".path_join(id)):
		return _fail(Lang.t("'%s' yerleşik bir karakterin adı; başka bir ad seç.") % info.name)
	var dir := packs_dir.path_join(id)
	if not overwrite and DirAccess.dir_exists_absolute(dir):
		var r := _fail(Lang.t("'%s' adlı bir karakter zaten var.") % info.name)
		r["exists"] = true
		r["id"] = id
		r["dir"] = dir
		return r
	var result := PackBuilder.build(info, _poses)
	if not bool(result.ok):
		return _fail(str(result.error))
	var err := PackBuilder.save_pack(result, dir)
	if not err.is_empty():
		return _fail(err)
	if PackLoader.load_pack_from_dir(dir).is_empty():
		return _fail(Lang.t("Paket yazıldı ama yüklenemedi: %s") % ProjectSettings.globalize_path(dir))
	_set_status(Lang.t("%s hazır! Ayarlar → Karakter'den seçebilirsin.") % info.name, true)
	pack_created.emit(id)
	return {"ok": true, "id": id, "dir": dir}


func _fail(msg: String) -> Dictionary:
	_set_status(msg, false)
	return {"ok": false, "error": msg}


func _set_status(text: String, ok := true) -> void:
	_status.text = Lang.t(text)
	_status.add_theme_color_override("font_color", Color(0.55, 0.85, 0.6) if ok else Color(1.0, 0.55, 0.5))

class_name PetView
extends Node2D
## Karakter görüntüleyicilerinin ortak arayüzü.
##   SpritePetView → 2D piksel art (sprite sayfası)  — yerleşik karakterler
##   VoxelPetView  → 3D voxel model                  — examples/voxel paketleri
## Konumun (0, 0) noktası karakterin ayaklarıdır.

signal anim_finished(anim: StringName)

var anim: StringName = &"idle"
var speed_scale := 1.0
var fps := 12.0
var facing := 1
## İmlece bakış yönü (-1..1).
var look := Vector2.ZERO
var pixel_scale := 2
## Ayak noktasına göre karakterin kapladığı alan (ekran pikseli).
var content_rect := Rect2(-48, -96, 96, 96)


func setup(_pack: Dictionary, _scale: int, _pixel := 1, _outline := false) -> void:
	pass


func set_pixel_scale(_scale: int) -> void:
	pass


func play(_name: StringName) -> void:
	pass


## Başa aksesuar takar ("" = çıkar). Yalnızca 2D karakterlerde desteklenir.
func set_accessory(_id: String) -> void:
	pass


func has_anim(_name: StringName) -> bool:
	return false


func set_facing(f: int) -> void:
	facing = 1 if f >= 0 else -1

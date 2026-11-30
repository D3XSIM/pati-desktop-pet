class_name VoxelMesh
extends RefCounted
## Kutu (box) listesinden tek bir ArrayMesh üretir.
## Her kutu: [x, y, z, genişlik, yükseklik, derinlik, "renk_anahtarı"]
## Renkler köşe rengi (vertex color) olarak yazılır; tek malzeme yeterli olur.
##
## Godot'da ön yüzler SAAT YÖNÜNDE dizilir. Her yüzün köşeleri, yüze dışarıdan
## bakınca sol üst → sağ üst → sağ alt → sol alt sırasıyla verilir.


static func build(boxes: Array, palette: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boxes:
		var color: Color = palette.get(str(b[6]), Color.MAGENTA)
		add_box(st, Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), color)
	return st.commit()


static func add_box(st: SurfaceTool, pos: Vector3, size: Vector3, color: Color) -> void:
	var x0 := pos.x
	var y0 := pos.y
	var z0 := pos.z
	var x1 := pos.x + size.x
	var y1 := pos.y + size.y
	var z1 := pos.z + size.z
	# normal, sol üst, sağ üst, sağ alt, sol alt
	_face(st, Vector3.BACK, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), color)     # +Z
	_face(st, Vector3.FORWARD, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), color)  # -Z
	_face(st, Vector3.RIGHT, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), color)    # +X
	_face(st, Vector3.LEFT, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), color)     # -X
	_face(st, Vector3.UP, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), color)       # +Y
	_face(st, Vector3.DOWN, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), color)     # -Y


static func _face(st: SurfaceTool, normal: Vector3, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, color: Color) -> void:
	for v in [tl, tr, br, tl, br, bl]:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(v)


## 2B bir desenden ("..h.h." satırları) ince bir voxel levha üretir (kalp, Z, nota...).
static func from_pattern(rows: Array, palette: Dictionary) -> ArrayMesh:
	var boxes: Array = []
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, str(r).length())
	for y in h:
		var row := str(rows[y])
		for x in row.length():
			var ch := row[x]
			if ch != ".":
				boxes.append([x - w / 2.0, (h - 1 - y) - h / 2.0, -0.5, 1, 1, 1, ch])
	return build(boxes, palette)

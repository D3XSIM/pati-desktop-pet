class_name MouseRegion
extends RefCounted
## Pencerenin tıklanabilir (ve Windows'ta görünür) bölgesini birden fazla dikdörtgenden kurar.
## Tek bir çokgen gerektiği için dikdörtgenler sıfır genişlikli "köprülerle" bağlanır:
## köprü aynı yoldan gidip döndüğü için alanı sıfırdır, aradaki masaüstü tıklanabilir kalır.
## Üst üste binen dikdörtgenler önce birleştirilir (yoksa çakışan yerler delik olurdu).


static func merge_overlapping(rects: Array[Rect2]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in rects:
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		out.append(Rect2(r.position.floor(), r.size.ceil()))
	var merged := true
	while merged:
		merged = false
		for i in out.size():
			for j in range(i + 1, out.size()):
				if out[i].grow(1.0).intersects(out[j]):
					out[i] = out[i].merge(out[j])
					out.remove_at(j)
					merged = true
					break
			if merged:
				break
	return out


static func polygon(rects: Array[Rect2]) -> PackedVector2Array:
	var parts := merge_overlapping(rects)
	var poly := PackedVector2Array()
	if parts.is_empty():
		return poly
	var hub := parts[0].position
	for k in parts.size():
		var r := parts[k]
		if k > 0:
			poly.append(hub)               # köprü: merkeze dön
		poly.append(r.position)
		poly.append(Vector2(r.end.x, r.position.y))
		poly.append(r.end)
		poly.append(Vector2(r.position.x, r.end.y))
		poly.append(r.position)
	if parts.size() == 1:
		poly.resize(4)                     # tek dikdörtgen: eski davranış (4 köşe)
	else:
		poly.append(hub)
	return poly

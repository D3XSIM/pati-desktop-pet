// Düşük çözünürlüklü 3D görüntünün etrafına 1 piksellik koyu kontur çizer.
// Böylece voxel karakter klasik piksel art gibi görünür.
shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(0.17, 0.11, 0.18, 1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a > 0.5) {
		COLOR = vec4(c.rgb, 1.0);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float n = texture(TEXTURE, UV + vec2(px.x, 0.0)).a
			+ texture(TEXTURE, UV - vec2(px.x, 0.0)).a
			+ texture(TEXTURE, UV + vec2(0.0, px.y)).a
			+ texture(TEXTURE, UV - vec2(0.0, px.y)).a;
		COLOR = n > 0.5 ? outline_color : vec4(0.0);
	}
}

shader_type canvas_item;
render_mode unshaded;

uniform vec4 fill_bounds;
uniform float fraction : hint_range(0.0, 1.0) = 1.0;
uniform bool blue = false;
const float DISPLAY_FILL_HEIGHT = 0.32;
varying vec4 vertex_color;

void vertex() {
	vertex_color = COLOR;
}

void fragment() {
	float center = (fill_bounds.y + fill_bounds.w) * 0.5;
	float top = center - DISPLAY_FILL_HEIGHT * 0.5;
	float bottom = center + DISPLAY_FILL_HEIGHT * 0.5;
	float source_y;
	if (UV.y < top) {
		source_y = mix(0.0, fill_bounds.y, UV.y / top);
	} else if (UV.y > bottom) {
		source_y = mix(fill_bounds.w, 1.0, (UV.y - bottom) / (1.0 - bottom));
	} else {
		source_y = mix(fill_bounds.y, fill_bounds.w, (UV.y - top) / DISPLAY_FILL_HEIGHT);
	}
	vec4 art = texture(TEXTURE, vec2(UV.x, source_y));
	float edge = mix(fill_bounds.x, fill_bounds.z, fraction);
	bool inside = UV.x >= fill_bounds.x && UV.x <= fill_bounds.z && UV.y >= top && UV.y <= bottom;
	float chroma = blue ? art.b - art.r : art.r - max(art.g, art.b);
	float colored = smoothstep(0.015, 0.15, chroma);
	if (inside && fraction < 1.0 && UV.x >= edge) {
		float grey = dot(art.rgb, vec3(0.299, 0.587, 0.114));
		art.rgb = mix(art.rgb, vec3(grey * 0.18 + 0.016), colored);
	}
	COLOR = art * vertex_color;
}

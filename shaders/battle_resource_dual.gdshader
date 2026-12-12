shader_type canvas_item;
render_mode unshaded;
uniform vec4 health_bounds;
uniform vec4 energy_bounds;
uniform float fraction : hint_range(0.0, 1.0) = 1.0;
uniform float energy_fraction : hint_range(0.0, 1.0) = 0.0;
varying vec4 vertex_color;

void vertex() {
	vertex_color = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	bool hp = UV.x >= health_bounds.x && UV.x <= health_bounds.z && UV.y >= health_bounds.y && UV.y <= health_bounds.w;
	bool energy = UV.x >= energy_bounds.x && UV.x <= energy_bounds.z && UV.y >= energy_bounds.y && UV.y <= energy_bounds.w;
	float red = smoothstep(0.015, 0.15, art.r - max(art.g, art.b));
	float blue = smoothstep(0.015, 0.15, art.b - art.r);
	float mask = 0.0;
	if (hp && fraction < 1.0 && UV.x >= mix(health_bounds.x, health_bounds.z, fraction)) {
		mask = red;
	}
	if (energy && energy_fraction < 1.0 && UV.x >= mix(energy_bounds.x, energy_bounds.z, energy_fraction)) {
		mask = blue;
	}
	float grey = dot(art.rgb, vec3(0.299, 0.587, 0.114));
	art.rgb = mix(art.rgb, vec3(grey * 0.18 + 0.016), mask);
	COLOR = art * vertex_color;
}

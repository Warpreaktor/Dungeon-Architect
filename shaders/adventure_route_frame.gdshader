shader_type canvas_item;
render_mode unshaded;

uniform bool halo_pass = false;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 gold_color : source_color = vec4(1.0, 0.68, 0.22, 1.0);
uniform float flicker_speed : hint_range(0.0, 12.0) = 4.0;
uniform float flicker_amount : hint_range(0.0, 0.3) = 0.12;
uniform float corner_radius = 6.0;
uniform vec2 card_size = vec2(1.0);
uniform vec2 halo_size = vec2(1.0);

varying vec4 vertex_color;

void vertex() {
	vertex_color = COLOR;
}

void fragment() {
	float pulse = 1.0 + flicker_amount * (
		0.65 * sin(TIME * flicker_speed + UV.y * 5.0)
		+ 0.35 * sin(TIME * flicker_speed * 2.37 + UV.x * 7.0));
	float light = intensity * pulse;
	if (halo_pass) {
		vec2 pixel = (UV - vec2(0.5)) * halo_size;
		vec2 q = abs(pixel) - card_size * 0.5 + vec2(corner_radius);
		float distance_to_edge = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner_radius;
		vec2 margin = (halo_size - card_size) * 0.5;
		float radius = max(1.0, min(margin.x, margin.y));
		float outside = max(distance_to_edge, 0.0);
		float fade = exp(-outside / (radius * 0.42)) * (1.0 - smoothstep(radius * 0.65, radius, outside));
		float alpha = clamp(light * fade * smoothstep(-1.5, 1.0, distance_to_edge), 0.0, 1.0);
		COLOR = vec4(gold_color.rgb, alpha * gold_color.a * vertex_color.a);
	} else {
		vec4 art = texture(TEXTURE, UV) * vertex_color;
		float luminance = dot(art.rgb, vec3(0.2126, 0.7152, 0.0722));
		vec3 lit = gold_color.rgb * (0.25 + 1.48 * luminance);
		lit += vec3(0.16, 0.13, 0.07) * smoothstep(0.35, 0.85, luminance);
		COLOR = vec4(mix(art.rgb, lit, clamp(light, 0.0, 1.0)), art.a);
	}
}

shader_type canvas_item;

uniform sampler2D glyph_mask : filter_linear, repeat_disable;

uniform vec4 text_color : source_color = vec4(0.92, 0.97, 1.0, 1.0);
uniform vec4 glow_color : source_color = vec4(0.32, 0.68, 0.94, 1.0);
uniform float glyph_size = 24.0;
uniform float glow_radius = 0.25;
uniform float glow_strength = 0.85;
uniform float haze_strength = 0.35;
uniform float distortion = 0.025;
uniform vec2 flow = vec2(0.25, -0.5);
uniform float motion_speed = 0.8;
uniform float spark_strength = 0.0;
uniform float flame_strength = 0.0;
uniform float reveal : hint_range(0.0, 1.0) = 0.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), u.x), u.y);
}

float mask_at(vec2 uv) {
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return texture(glyph_mask, clamp(uv, vec2(0.0), vec2(1.0))).a * inside.x * inside.y;
}

float halo_at(vec2 uv, vec2 radius) {
	float halo = mask_at(uv);
	float total_weight = 1.0;
	for (int i = 0; i < 24; i++) {
		float distance_squared = (float(i) + 0.5) / 24.0;
		float angle = float(i) * 2.39996323;
		vec2 offset = vec2(cos(angle), sin(angle)) * sqrt(distance_squared);
		float weight = exp(-distance_squared * 2.0);
		halo += mask_at(uv + offset * radius) * weight;
		total_weight += weight;
	}
	halo /= total_weight;
	return halo;
}

void fragment() {
	vec2 em = max(glyph_size, 1.0) * TEXTURE_PIXEL_SIZE;
	vec2 p = UV / em;
	float t = TIME * motion_speed;
	vec2 moving = p * 3.0 - flow * t;
	float mist = noise(moving) * 0.65 + noise(moving * 2.3) * 0.35;
	vec2 drift = vec2(noise(moving + vec2(8.7)), mist) - 0.5;
	vec2 uv = UV + drift * em * distortion;
	float core = mask_at(uv);
	float halo = halo_at(uv, em * glow_radius);
	float threshold = mix(-0.2, 1.2, reveal);
	float opening = 1.0 - smoothstep(threshold - 0.18, threshold + 0.18, mist);
	float life = smoothstep(0.0, 0.15, reveal);
	float shimmer = 0.8 + 0.2 * sin(t * 2.0 + p.x * 2.0 + mist * 4.0);
	float light = clamp(halo * glow_strength * shimmer + halo * mist * haze_strength, 0.0, 1.0);
	float flames = 0.0;
	if (flame_strength > 0.0) {
		vec2 rise = vec2(drift.x * 0.12, 0.21 + mist * 0.16) * em;
		float source = mask_at(uv + rise) * 0.6 + mask_at(uv + rise * 0.5) * 0.4;
		flames = source * smoothstep(0.32, 0.85, mist) * flame_strength * (1.0 - core);
	}
	float sparks = 0.0;
	if (spark_strength > 0.0) {
		vec2 cells = (p - flow * t * 0.35) * vec2(5.0, 5.0);
		vec2 cell = floor(cells);
		float seed = hash(cell);
		vec2 center = vec2(hash(cell + vec2(3.0)), hash(cell + vec2(7.0))) * 0.65 + 0.175;
		float dot_mask = 1.0 - smoothstep(0.04, 0.24, length(fract(cells) - center));
		float vicinity = max(halo * 2.5, mask_at(uv + vec2(0.0, 0.24) * em));
		sparks = dot_mask * step(0.77, seed) * vicinity * spark_strength * (0.5 + 0.5 * sin(t * 3.0 + seed * 20.0));
	}
	light = clamp(light + flames + sparks, 0.0, 1.0);
	float core_alpha = core * text_color.a * opening * life;
	float glow_alpha = light * glow_color.a * life * mix(opening, sqrt(opening), haze_strength);
	float alpha = core_alpha + glow_alpha * (1.0 - core_alpha);
	vec3 rgb = mix(glow_color.rgb, text_color.rgb, core_alpha / max(alpha, 0.0001));
	COLOR = vec4(rgb, alpha) * tint;
}

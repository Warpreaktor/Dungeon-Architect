shader_type canvas_item;
render_mode unshaded;

uniform sampler2D noise_map : repeat_enable, filter_linear;
uniform vec4 fog_color : source_color = vec4(0.55, 0.63, 0.75, 1.0);
uniform float density = 0.25;
uniform vec2 drift = vec2(0.025, 0.004);
uniform vec2 noise_scale = vec2(3.0, 1.0);
uniform vec2 phase = vec2(0.0);
uniform vec2 region_origin = vec2(0.0);
uniform vec2 region_size = vec2(1.0);
uniform vec2 dispersion_center = vec2(0.5);
uniform vec2 dispersion_radius = vec2(0.22, 0.24);
uniform float dispersion = 0.0;

void fragment() {
	vec2 flow = drift * TIME;
	vec2 p = UV * noise_scale - flow + phase;
	float curl = texture(noise_map, p * 0.57 + vec2(0.31, 0.13)).r;
	float body = texture(noise_map, p + vec2(0.0, curl * 0.16)).r;
	float wisps = texture(noise_map, p * vec2(1.6, 2.1) + flow * 0.27).r;
	float clouds = smoothstep(0.24, 0.86, body * 0.86 + wisps * 0.14);
	float envelope = smoothstep(0.0, 0.24, UV.y) * (1.0 - smoothstep(0.62, 1.0, UV.y));
	float sides = smoothstep(0.0, 0.04, UV.x) * (1.0 - smoothstep(0.96, 1.0, UV.x));
	vec2 point = region_origin + UV * region_size;
	float distance_to_impact = length((point - dispersion_center) / max(dispersion_radius, vec2(0.001)));
	float opening = 1.0 - dispersion * (1.0 - smoothstep(0.12, 1.0, distance_to_impact));
	COLOR = vec4(fog_color.rgb, fog_color.a * density * clouds * envelope * sides * opening);
}

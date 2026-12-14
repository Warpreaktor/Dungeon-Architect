shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec4 base = COLOR;
	float left = exp(-7.0 * length(UV - vec2(0.13, 0.22)));
	float right = exp(-7.0 * length(UV - vec2(0.87, 0.28)));
	float pulse = left * (0.65 + 0.17 * sin(TIME * 2.1) + 0.1 * sin(TIME * 5.3));
	pulse += right * (0.65 + 0.16 * sin(TIME * 2.7 + 1.8) + 0.08 * sin(TIME * 6.1));
	base.rgb *= vec3(1.0) + vec3(0.16, 0.09, 0.025) * pulse;
	COLOR = base;
}

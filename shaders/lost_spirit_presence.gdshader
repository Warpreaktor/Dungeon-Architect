shader_type canvas_item;
render_mode unshaded;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 direction = vec2(0.0, -1.0);
uniform vec2 viewport_size = vec2(1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.48, 1.0, max(abs(p.x), abs(p.y)));
	vec2 screen_p = p * viewport_size;
	float facing = dot(screen_p / max(length(screen_p), 1.0), direction);
	float side = mix(0.32, 1.0, smoothstep(-0.35, 0.9, facing));
	float pulse = 0.84 + 0.16 * sin(TIME * 1.7);
	vec3 tint = mix(vec3(0.16, 0.09, 0.33), vec3(0.16, 0.43, 0.51), side);
	COLOR = vec4(tint, edge * side * intensity * pulse * 0.34);
}

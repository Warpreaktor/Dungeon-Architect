shader_type canvas_item;

uniform vec2 amplitude = vec2(0.0);
uniform float speed = 0.7;
uniform float cycles = 1.0;
uniform float phase = 0.0;
uniform bool pin_top = true;
uniform float pin_side = 0.0;

void vertex() {
	float weight = pin_top ? pow(UV.y, 1.5) : 1.0;
	if (pin_side < 0.0) {
		weight *= smoothstep(0.0, 0.5, UV.x);
	} else if (pin_side > 0.0) {
		weight *= smoothstep(0.0, 0.5, 1.0 - UV.x);
	}
	float t = TIME * speed + phase;
	float wave = t - UV.y * cycles * TAU + UV.x * 0.7;
	VERTEX.x += amplitude.x * weight * (sin(wave) * 0.75 + sin(t * 0.53 + UV.y * 3.0) * 0.25);
	VERTEX.y += amplitude.y * weight * sin(wave + 1.1);
}

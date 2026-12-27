shader_type canvas_item;
render_mode unshaded;

uniform bool gold_face = false;
uniform float highlight : hint_range(0.0, 1.0) = 0.0;
uniform float pressed : hint_range(0.0, 1.0) = 0.0;
uniform float disabled : hint_range(0.0, 1.0) = 0.0;
varying vec4 vertex_color;

void vertex() {
	vertex_color = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV) * vertex_color;
	float luminance = dot(art.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 gold = mix(vec3(0.32, 0.15, 0.035), vec3(1.0, 0.82, 0.46), clamp(0.40 + luminance * 1.05, 0.0, 1.0));
	vec3 surface_color = gold_face ? gold : art.rgb;
	float pulse = 0.94 + 0.06 * sin(TIME * 4.0 + UV.x * 8.0);
	surface_color += vec3(1.0, 0.65, 0.22) * highlight * pulse * (0.07 + luminance * 0.22);
	surface_color *= 1.0 - pressed * 0.16;
	surface_color = mix(surface_color, vec3(luminance * 0.75), disabled * 0.85);
	COLOR = vec4(surface_color, art.a * (1.0 - disabled * 0.24));
}

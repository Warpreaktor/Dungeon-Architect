shader_type canvas_item;
render_mode unshaded;

uniform float pearl_phase = 0.0;
uniform float ghost_opacity : hint_range(0.0, 1.0) = 0.8;

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float lightness = dot(art.rgb, vec3(0.2126, 0.7152, 0.0722));
	float band = sin(UV.y * 13.0 + UV.x * 6.0 - pearl_phase);
	vec3 pearl = mix(vec3(0.52, 0.89, 0.96), vec3(0.90, 0.73, 1.0), band * 0.5 + 0.5);
	pearl = mix(pearl, vec3(1.0, 0.94, 0.76), smoothstep(0.55, 1.0, lightness) * 0.55);
	COLOR = vec4(pearl * mix(0.38, 1.0, lightness), art.a * ghost_opacity);
}

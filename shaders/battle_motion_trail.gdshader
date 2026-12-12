shader_type canvas_item;
render_mode unshaded;

varying vec4 ghost_tint;

void vertex() {
	ghost_tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float lightness = dot(art.rgb, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(ghost_tint.rgb * mix(0.35, 1.0, lightness), art.a * ghost_tint.a);
}

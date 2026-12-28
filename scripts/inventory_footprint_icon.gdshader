shader_type canvas_item;

uniform vec2 grid_size = vec2(1.0);
uniform int cell_mask = 1;
uniform vec2 image_scale = vec2(1.0);
uniform float inset = 0.095;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	ivec2 cell = ivec2(clamp(floor(UV * grid_size), vec2(0.0), grid_size - vec2(1.0)));
	int bit = cell.y * int(grid_size.x) + cell.x;
	vec2 image_uv = (UV - vec2(0.5)) / image_scale + vec2(0.5);
	if ((cell_mask & (1 << bit)) == 0 || any(lessThan(image_uv, vec2(0.0))) || any(greaterThan(image_uv, vec2(1.0)))) {
		COLOR = vec4(0.0);
	} else {
		COLOR = texture(TEXTURE, mix(vec2(inset), vec2(1.0 - inset), image_uv)) * tint;
	}
}

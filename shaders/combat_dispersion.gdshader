shader_type canvas_item;

uniform float base_amount : hint_range(0.0, 1.0) = 0.08;
uniform float periodic_amount : hint_range(0.0, 1.0) = 0.65;
uniform float wave_period : hint_range(0.1, 10.0) = 3.3;
uniform float hit_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float magic_flash : hint_range(0.0, 1.0) = 0.0;
varying vec4 figure_tint;

void vertex() {
    figure_tint = COLOR;
}

float inside_uv(vec2 uv) {
    return step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
}

void fragment() {
    float wave = pow(max(0.0, sin(TIME * 6.2831853 / wave_period)), 10.0);
    float strength = clamp(base_amount + periodic_amount * wave + hit_pulse * 0.9, 0.0, 1.0);
    float jitter = sin(UV.y * 24.0 + TIME * 33.0) * hit_pulse * magic_flash * 0.018;
    float offset = (0.004 + 0.030 * strength) * (0.7 + 0.3 * sin(UV.y * 11.0 + TIME * 2.0));
    vec2 uv = UV + vec2(jitter, 0.0);
    vec2 left_uv = uv + vec2(offset, offset * 0.23);
    vec2 right_uv = uv - vec2(offset, offset * 0.33);
    vec2 outer_uv = uv + vec2(-offset * 1.8, offset * 0.5);
    vec4 middle = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0)));
    vec4 left = texture(TEXTURE, clamp(left_uv, vec2(0.0), vec2(1.0)));
    vec4 right = texture(TEXTURE, clamp(right_uv, vec2(0.0), vec2(1.0)));
    vec4 outer = texture(TEXTURE, clamp(outer_uv, vec2(0.0), vec2(1.0)));
    middle.a *= inside_uv(uv);
    left.a *= inside_uv(left_uv);
    right.a *= inside_uv(right_uv);
    outer.a *= inside_uv(outer_uv);
    float main_weight = 1.0 - strength * 0.45;
    float echo_weight = strength * 0.24;
    float far_weight = strength * 0.13;
    float alpha = middle.a * main_weight + (left.a + right.a) * echo_weight + outer.a * far_weight;
    vec3 rgb = middle.rgb * middle.a * main_weight + (left.rgb * left.a + right.rgb * right.a) * echo_weight + outer.rgb * outer.a * far_weight;
    rgb /= max(alpha, 0.0001);
    rgb = mix(rgb, vec3(0.84, 0.98, 1.0), hit_pulse * magic_flash * 0.60);
    COLOR = vec4(rgb, clamp(alpha, 0.0, 1.0)) * figure_tint;
}

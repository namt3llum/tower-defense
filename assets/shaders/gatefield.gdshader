shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The humming curtain of light in each spawn gate.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 col : source_color = vec3(0.2, 0.5, 1.0);
uniform float pulse = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = texture(detail, UV * vec2(0.5, 0.35) + vec2(0.0, TIME * 0.12)).r;
	float b = texture(detail, UV * vec2(0.9, 0.6) - vec2(TIME * 0.05, TIME * 0.2)).r;
	float edge = (1.0 - smoothstep(0.82, 1.0, max(abs(p.x), abs(p.y))));
	float v = smoothstep(0.35, 0.75, a * b * 1.9) + smoothstep(0.55, 1.0, abs(p.x)) * 0.5;
	ALBEDO = col * v * edge * (0.7 + pulse * 2.0) + vec3(pulse * edge * 0.4);
}

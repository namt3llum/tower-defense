shader_type spatial;
render_mode unshaded, depth_draw_never, blend_premul_alpha, shadows_disabled, cull_disabled;
// Flat marks on the ground. INSTANCE_CUSTOM.x picks the shape, .y is a
// 0..1 parameter, .z how additive it is (0 paint, 1 light), .w line width.
// Shapes: 0 soft glow, 1 ring, 2 range field, 3 scorch, 4 selection ticks,
// 5 frost patch, 6 blocked mark, 7 chevrons.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying flat vec4 k;
varying vec3 wp;

void vertex() { k = INSTANCE_CUSTOM; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float line(float d, float w) { float f = fwidth(d); return 1.0 - smoothstep(w - f, w + f, abs(d)); }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p), a = 0.0;
	float ang = atan(p.y, p.x) / TAU;
	int s = int(k.x + 0.5);
	if (s == 0) { a = pow(max(0.0, 1.0 - r), 2.0); }
	else if (s == 1) { a = line(r - (0.96 - k.w), k.w) + smoothstep(0.5, 0.95, r) * step(r, 0.95) * 0.18; }
	else if (s == 2) {
		float edge = line(r - 0.985, k.w);
		float dash = step(0.35, fract(ang * 60.0 + TIME * 0.25));
		a = edge * mix(0.45, 1.0, dash) + smoothstep(0.72, 0.99, r) * step(r, 0.985) * 0.20 + step(r, 0.985) * 0.055;
		a += line(r - fract(TIME * 0.35) * 0.985, 0.004) * 0.25 * (1.0 - fract(TIME * 0.35));
	}
	else if (s == 3) { float n = texture(detail, wp.xz * 0.12).r; a = (1.0 - smoothstep(0.25, 1.0, r + (n - 0.5) * 0.9)); }
	else if (s == 4) { a = line(r - 0.9, 0.05) * step(0.5, fract(ang * 4.0 + TIME * 0.12)); a += line(r - 0.74, 0.012) * 0.6; }
	else if (s == 5) { float n = texture(detail, wp.xz * 0.2).b; a = (1.0 - smoothstep(0.4, 1.0, r + (n - 0.5) * 0.7)) * (0.45 + 0.55 * n); }
	else if (s == 6) { a = line(r - 0.88, 0.06) + min(1.0, line(p.x - p.y, 0.09) + line(p.x + p.y, 0.09)) * step(r, 0.62); }
	else if (s == 7) { float q = fract((p.x - abs(p.y) * 0.6) * 1.5 - k.y); a = smoothstep(0.0, 0.08, q) * (1.0 - smoothstep(0.34, 0.42, q)) * (1.0 - smoothstep(0.5, 1.0, abs(p.x))) * step(abs(p.y), 0.8); }
	a = clamp(a, 0.0, 1.0) * COLOR.a;
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c * a * (1.0 + k.z * 0.6);
	ALPHA = a * (1.0 - k.z);
}

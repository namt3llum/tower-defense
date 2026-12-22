shader_type spatial;
render_mode unshaded, depth_draw_never, blend_premul_alpha, shadows_disabled, cull_disabled;
// Every particle. Instance basis: x column = axis to stretch along (world)
// or zero, y column length = width. INSTANCE_CUSTOM: shape, rotation or
// seed, how additive, brightness.
// Shapes: 0 soft dot, 1 smoke, 2 streak, 3 flash star, 4 flame, 5 beam, 6 leaf.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying flat vec4 k;
varying flat vec2 seed;

void vertex() {
	k = INSTANCE_CUSTOM;
	vec3 c = MODEL_MATRIX[3].xyz;
	seed = vec2(k.y * 3.1, k.y * 1.7);
	float w = length(MODEL_MATRIX[1].xyz);
	vec3 ax = MODEL_MATRIX[0].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz, up = INV_VIEW_MATRIX[1].xyz;
	vec2 q = VERTEX.xy;
	vec3 pos;
	if (k.x > 1.5 && k.x < 2.5 || k.x > 4.5 && k.x < 5.5) {
		vec3 view = normalize(CAMERA_POSITION_WORLD - c);
		vec3 side = normalize(cross(ax, view));
		pos = c + ax * q.x + side * q.y * w;
	} else {
		float s = sin(k.y), co = cos(k.y);
		q = vec2(co * q.x - s * q.y, s * q.x + co * q.y) * w;
		pos = c + right * q.x + up * q.y;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p), a = 0.0, hot = 0.0;
	int s = int(k.x + 0.5);
	if (s == 0) { a = pow(max(0.0, 1.0 - r), 1.6); hot = (1.0 - smoothstep(0.0, 0.5, r)); }
	else if (s == 1) {
		float n = texture(detail, UV * 0.33 + seed).r * 0.65 + texture(detail, UV * 0.8 + seed).r * 0.35;
		a = (1.0 - smoothstep(0.15, 1.0, r + (n - 0.45) * 0.9)) * 0.85;
		hot = (0.5 - p.y) * 0.3 * n;
	}
	else if (s == 2) { a = pow(max(0.0, 1.0 - abs(p.y)), 1.5) * smoothstep(-1.0, 0.7, p.x) * (1.0 - smoothstep(0.8, 1.0, p.x)); hot = a; }
	else if (s == 3) { float star = max(0.0, 1.0 - abs(p.x * p.y) * 26.0) * (1.0 - r); a = max(star, pow(max(0.0, 1.0 - r), 2.5)); hot = a; }
	else if (s == 4) {
		float n = texture(detail, UV * vec2(0.4, 0.3) + seed + vec2(0.0, TIME * 0.9)).r;
		a = (1.0 - smoothstep(0.1, 1.0, r + (n - 0.4) * 1.1)); hot = (1.0 - smoothstep(0.0, 0.8, r + (n - 0.5)));
	}
	else if (s == 5) { float e = abs(p.y); a = pow(max(0.0, 1.0 - e), 3.0) + (1.0 - smoothstep(0.05, 0.22, e)); hot = (1.0 - smoothstep(0.0, 0.3, e)); }
	else if (s == 6) { a = 1.0 - smoothstep(0.55, 0.7, length(p * vec2(1.0, 1.9))); }
	a = clamp(a, 0.0, 1.0) * COLOR.a;
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	c = mix(c, vec3(1.0, 0.97, 0.9), clamp(hot, 0.0, 1.0) * k.z * 0.75) + c * hot * (1.0 - k.z);
	ALBEDO = c * a * k.w;
	ALPHA = a * (1.0 - k.z);
}

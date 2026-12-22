shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, cull_disabled;
// Health bars: a camera-facing sliver. INSTANCE_CUSTOM = fill, width, height, trail.
varying flat vec4 k;
void vertex() {
	k = INSTANCE_CUSTOM;
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 pos = c + INV_VIEW_MATRIX[0].xyz * VERTEX.x * k.y + INV_VIEW_MATRIX[1].xyz * VERTEX.y * k.z;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}
void fragment() {
	vec2 e = min(UV, 1.0 - UV) * vec2(k.y, k.z);
	float inside = step(0.07, min(e.x, e.y));
	float x = clamp((UV.x * k.y - 0.07) / (k.y - 0.14), 0.0, 1.0);
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	vec3 fill = x < k.x ? c * (1.25 - UV.y * 0.6) : (x < k.w ? vec3(0.9) : vec3(0.02, 0.025, 0.035));
	ALBEDO = mix(vec3(0.008, 0.01, 0.015), fill, inside);
	ALPHA = 0.92 * COLOR.a;
}

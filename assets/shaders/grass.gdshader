shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
// Grass and flowers, leaning in gusts that roll across the field.
// Instance color tints the clump.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float wind = 1.0;
uniform float cloud = 0.35;
varying vec3 up_n;
varying vec3 wp;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = textureLod(detail, w.xz * 0.012 + vec2(TIME * 0.05, TIME * 0.02), 2.0).r;
	float k = VERTEX.y * VERTEX.y * wind;
	vec3 push = vec3(gust * 0.9 - 0.2 + 0.08 * sin(TIME * 4.0 + w.x * 2.0), 0.0, gust * 0.35) * k;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
	wp = w;
	up_n = (VIEW_MATRIX * vec4(normalize(vec3(push.x * 0.35, 1.0, push.z * 0.35)), 0.0)).xyz;
}

void fragment() {
	NORMAL = normalize(up_n);
	float cl = texture(detail, wp.xz * 0.0045 + vec2(TIME * 0.004, TIME * 0.0016)).r;
	ALBEDO = pow(COLOR.rgb, vec3(2.0)) * (1.0 - cloud * smoothstep(0.48, 0.72, cl));
	ROUGHNESS = 1.0;
}

void light() {
	// Blades glow from either side, whichever way the quad faces.
	DIFFUSE_LIGHT += (abs(dot(NORMAL, LIGHT)) * 0.85 + 0.15) * ATTENUATION * LIGHT_COLOR / PI;
}

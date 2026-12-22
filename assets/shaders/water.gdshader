shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// The river between the two sides. mode 0 water, 1 ice, 2 lava.

uniform sampler2D ctrl : filter_linear, repeat_disable;
uniform sampler2D water_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 half_size = vec2(130.0, 90.0);
uniform int mode = 0;
uniform vec3 shallow : source_color = vec3(0.25, 0.55, 0.55);
uniform vec3 deep : source_color = vec3(0.03, 0.16, 0.24);

varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float river = (texture(ctrl, wp.xz / (half_size * 2.0) + 0.5).g - 0.5) * 16.0;
	float depth = clamp((-river - 0.2) / 1.2, 0.0, 1.0);
	float t = TIME;
	if (mode == 0) {
		vec2 uv = wp.xz * vec2(0.09, 0.13);
		float a = texture(water_tex, uv + vec2(t * 0.035, t * 0.006)).r;
		float b = texture(water_tex, uv * 1.7 + vec2(t * 0.055, -t * 0.012)).g;
		float a2 = texture(water_tex, uv + vec2(t * 0.035 + 0.012, t * 0.006)).r;
		float b2 = texture(water_tex, uv * 1.7 + vec2(t * 0.055, -t * 0.012 + 0.012)).g;
		vec3 n = normalize(vec3((a - a2) * 5.0, 1.0, (b - b2) * 5.0));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		float web = texture(water_tex, wp.xz * 0.16 + vec2(t * 0.05, a * 0.08)).b;
		float foam = (1.0 - smoothstep(0.0, 0.10, depth + (a - 0.5) * 0.10)) * (0.35 + web * 0.8) + smoothstep(0.8, 1.0, web) * 0.16;
		vec3 col = mix(shallow, deep, smoothstep(0.1, 1.0, depth));
		ALBEDO = mix(col, vec3(0.9, 0.96, 0.98), clamp(foam, 0.0, 0.85));
		ROUGHNESS = mix(0.06, 0.6, clamp(foam, 0.0, 1.0));
		SPECULAR = 0.6;
		EMISSION = shallow * smoothstep(0.62, 0.95, a * b * 1.8) * 0.25;
		ALPHA = clamp(0.35 + depth * 1.1 + foam, 0.0, 0.97);
	} else if (mode == 1) {
		vec4 c = texture(water_tex, wp.xz * 0.075);
		float crack = smoothstep(0.72, 1.0, texture(water_tex, wp.xz * 0.055 + 0.3).b);
		float snow = (1.0 - smoothstep(0.0, 0.55, depth + (c.r - 0.5) * 0.7));
		ALBEDO = mix(mix(shallow, deep, c.g * 0.8) + crack * 0.4, vec3(0.88, 0.93, 0.98), snow);
		ROUGHNESS = mix(0.08, 0.8, max(snow, crack));
		SPECULAR = 0.6;
		EMISSION = shallow * crack * 0.12;
	} else {
		vec2 uv = wp.xz * 0.07;
		float w = texture(water_tex, uv + vec2(t * 0.012, 0.0)).r;
		float web = texture(water_tex, uv * 1.1 + vec2(t * 0.016, w * 0.18)).b;
		float hot = smoothstep(0.1, 0.95, web + (w - 0.5) * 0.7 + (1.0 - smoothstep(0.0, 0.35, depth)) * 0.4);
		ALBEDO = mix(vec3(0.03, 0.015, 0.012), vec3(0.25, 0.04, 0.0), hot);
		EMISSION = mix(vec3(0.30, 0.02, 0.0), vec3(2.6, 0.72, 0.10), hot * hot) * (0.35 + 0.85 * hot) * (0.9 + 0.15 * sin(t * 1.7 + wp.x * 0.4));
		ROUGHNESS = 0.85;
	}
}

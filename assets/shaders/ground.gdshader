shader_type spatial;
// The land: lawn, road and rock blended by the map's control image
// (tools/look/maps.py), wet banks along the river, drifting cloud shadows.

uniform sampler2D ctrl : filter_linear, repeat_disable;
uniform sampler2D ground_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 road_tint = vec3(1.0);
uniform sampler2D road_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec2 half_size = vec2(130.0, 90.0);
uniform vec3 ground_tint : source_color = vec3(1.0);
uniform vec3 bank_col : source_color = vec3(0.3, 0.24, 0.16);
uniform vec3 seam_glow : source_color = vec3(0.0);
uniform float ground_rough = 0.9;
uniform float cloud = 0.35;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}

void fragment() {
	vec4 c = texture(ctrl, wp.xz / (half_size * 2.0) + 0.5);
	float road = (c.r - 0.5) * 16.0;
	float river = (c.g - 0.5) * 16.0;
	vec4 g1 = texture(ground_tex, wp.xz * 0.085);
	vec4 g2 = texture(ground_tex, wp.zx * 0.031 + 0.37);
	vec3 g = mix(g1.rgb, g2.rgb, 0.35) * mix(0.72, 1.22, c.b) * ground_tint;
	float gh = g1.a;
	vec4 r = texture(road_tex, wp.xz * 0.11);
	// Wheel ruts, and loose stuff piled up along the edges.
	float mid = clamp(-road / 1.85, 0.0, 1.0);
	float rut = (1.0 - smoothstep(0.0, 0.16, abs(mid - 0.52))) * 0.32;
	r.rgb *= road_tint * (1.06 - rut) * mix(0.72, 1.0, smoothstep(0.0, 0.35, -road));
	float on_road = smoothstep(-0.12, 0.12, -road + (r.a - gh) * 0.55);
	vec3 col = mix(g, r.rgb, on_road);
	float h = mix(gh, r.a, on_road);
	float rough = mix(ground_rough, 0.92, on_road);

	float steep = (1.0 - smoothstep(0.70, 0.86, wn.y + (gh - 0.5) * 0.12)) * smoothstep(1.0, 2.5, abs(road) + step(0.6, road) * 3.0);
	if (steep > 0.01) {
		vec3 an = abs(wn);
		vec2 ruv = an.x > an.z ? wp.zy : wp.xy;
		vec4 k = texture(rock_tex, ruv * vec2(0.07, 0.09));
		col = mix(col, k.rgb, steep);
		h = mix(h, k.a, steep);
	}
	// River banks: bare, then wet.
	float bank = (1.0 - smoothstep(0.0, 0.9, river + (gh - 0.5) * 0.9));
	col = mix(col, bank_col * mix(0.6, 1.25, r.a), bank * 0.85);
	float wet = (1.0 - smoothstep(-0.25, 0.35, river));
	col *= mix(1.0, 0.5, wet);
	rough = mix(rough, 0.3, wet);

	// Worn, darker ground hugging the road; clouds passing over.
	col *= mix(0.8, 1.0, smoothstep(0.0, 0.9, abs(road)));
	float cl = texture(detail, wp.xz * 0.0045 + vec2(TIME * 0.004, TIME * 0.0016)).r;
	col *= 1.0 - cloud * smoothstep(0.48, 0.72, cl);

	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(py, n), r2 = cross(n, px);
	float det = dot(px, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * n - grad * mix(0.22, 0.14, on_road));

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.25, 0.5, wet);
	EMISSION = seam_glow * (1.0 - smoothstep(0.05, 0.17, g1.a)) * smoothstep(0.62, 0.95, c.b) * (1.0 - on_road) * (0.8 + 0.4 * sin(TIME * 1.3 + wp.x * 0.3));
}

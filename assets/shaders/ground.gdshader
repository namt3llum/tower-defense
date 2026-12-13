shader_type canvas_item;
// Battlefield ground: the painted lawn on both halves (enemy side warmer,
// yellower), a small river of painted water between the halves, and a
// light vignette beyond the 1280x720 world so wide and tall screens have no
// dead bands. Kept cheap for WebGL2 / GLES3: three texture reads at most.

uniform vec2 origin = vec2(0.0);          // World position of this rect's top-left.
uniform vec2 world = vec2(1280.0, 720.0);
uniform float split = 344.0;              // River center line (world y).
uniform vec3 foe_grass : source_color = vec3(0.455, 0.633, 0.28); // Renders about #729F45: a touch warmer than the player half, not brighter.
uniform vec3 me_grass : source_color = vec3(0.31, 0.54, 0.29);
uniform vec3 water : source_color = vec3(0.24, 0.50, 0.66);
uniform vec3 bank : source_color = vec3(0.42, 0.36, 0.25);
uniform vec3 wet_bank : source_color = vec3(0.184, 0.369, 0.165); // #2F5E2A
uniform float desaturate = 0.0;
uniform vec3 tint = vec3(1.0);            // Multiplied in last (the defeat grade; COLOR here drops the node's modulate).
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D water_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float grass_tile = 300.0;         // World px per lawn tile.
// Mean colors of the textures (after the lawn's desaturation), so each
// half's lawn averages exactly its grass color and the paint gives detail.
uniform vec3 grass_mean = vec3(0.31, 0.667, 0.278);
// Lawn calm, so towers and troops stay the most contrasty things. Tuned
// for lawn_j s3 (painted set 4: fine, even blades, no spots; retune these
// and grass_mean for a new tile):
//   lawn_contrast: share of the paint's value range kept (1 = raw paint).
//   lawn_flat: blend toward the flat half color (0 = all paint).
//   lawn_sat: paint saturation kept, before the tint to the half color.
uniform float lawn_contrast = 0.42;
uniform float lawn_flat = 0.3;
uniform float lawn_sat = 0.78;
uniform vec3 water_mean = vec3(0.256, 0.721, 0.787);
uniform int water_mode = 0;               // 0 river, 1 frozen river (still ice), 2 lava (slow, glowing).

varying vec2 wpos;

void vertex() {
	wpos = VERTEX + origin;
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 p = wpos;
	bool top = p.y < split;
	// Two reads of the painted lawn at different scales and turns, mixed by
	// broad noise, so the tile never shows as a repeat.
	vec2 q2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
	vec3 g1 = texture(grass_tex, p / grass_tile).rgb;
	vec3 g2 = texture(grass_tex, q2 / (grass_tile * 0.83) + vec2(0.37, 0.71)).rgb;
	float m = smoothstep(0.3, 0.7, noise(p / 210.0 + vec2(3.1, 7.7)));
	vec3 col = mix(g1, g2, m);
	// Each half's own lawn: tint toward its grass color, calmer than the
	// raw paint so towers and troops stay the most contrasty thing.
	vec3 base = top ? foe_grass : me_grass;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, lawn_sat);
	col = (grass_mean + (col - grass_mean) * lawn_contrast) / grass_mean * base;
	col = mix(col, base, lawn_flat);
	// Broad light and shade patches (120-200px), the light ones warmer.
	float lp = smoothstep(0.36, 0.64, noise(p / 170.0 + vec2(5.3, 1.7)));
	col *= mix(vec3(0.94, 0.94, 0.96), vec3(1.06, 1.07, 0.98), lp);
	// A faint 6% mid-scale value noise (about 40px) breaks the flat fill.
	col *= 0.97 + 0.06 * noise(p / 38.0 + vec2(11.3, 2.9));

	// River between the halves, with muddy banks and a soft shadow.
	float d = abs(p.y - split);
	float shadow = 1.0 - 0.3 * (1.0 - smoothstep(13.0, 26.0, d));
	col *= shadow;
	float wobble = sin(p.x * 0.045) * 0.8 + sin(p.x * 0.13 + 1.7) * 0.4;
	float bank_edge = 14.0 + wobble;
	if (d < bank_edge + 3.0) {
		// A darker wet edge where the lawn meets the bank.
		col = mix(col, wet_bank, 0.7);
	}
	if (d < bank_edge) {
		col = bank * (0.9 + 0.2 * noise(p / 4.0));
	}
	if (water_mode == 2 && d < bank_edge + 10.0) {
		// Heat glow on the banks beside the lava.
		float heat = 1.0 - smoothstep(bank_edge - 3.0, bank_edge + 10.0, d);
		col += vec3(0.55, 0.16, 0.02) * heat * (0.75 + 0.25 * sin(TIME * 1.3 + p.x * 0.02));
	}
	if (d < bank_edge - 3.0) {
		float edge_k = 1.0 - d / bank_edge;
		if (water_mode == 1) {
			// Frozen: the painted ice stands still, with slow glints.
			vec3 w = texture(water_tex, p / 170.0).rgb / water_mean * water;
			float glint = noise(vec2(p.x / 9.0 + floor(TIME * 0.7) * 13.1, p.y / 4.0));
			w += vec3(0.25) * smoothstep(0.93, 0.98, glint);
			w *= mix(0.86, 1.0, smoothstep(0.0, 5.0, bank_edge - 3.0 - d));
			col = w;
		} else if (water_mode == 2) {
			// Lava: crust plates drift slowly, the glow pulses, hotter mid-stream.
			vec3 w1 = texture(water_tex, vec2(p.x / 160.0 - TIME * 0.012, p.y / 160.0)).rgb;
			vec3 w2 = texture(water_tex, vec2(p.y / 120.0 + 0.3, p.x / 120.0 - TIME * 0.008)).rgb;
			vec3 w = mix(w1, w2, 0.35) / water_mean * water;
			float pulse = 0.85 + 0.15 * sin(TIME * 2.0 + p.x * 0.05 + noise(p / 30.0) * 4.0);
			w *= pulse;
			w += vec3(0.35, 0.18, 0.02) * (1.0 - smoothstep(0.0, 6.0, d));
			w *= mix(0.55, 1.0, smoothstep(0.0, 5.0, bank_edge - 3.0 - d));
			col = w;
		} else {
			// Painted water drifting downstream, a second layer slower and
			// turned, plus the old ripples and glints for motion.
			vec3 w1 = texture(water_tex, vec2(p.x / 150.0 - TIME * 0.035, p.y / 150.0)).rgb;
			vec3 w2 = texture(water_tex, vec2(p.y / 110.0 + 0.3, p.x / 110.0 - TIME * 0.02)).rgb;
			vec3 w = mix(w1, w2, 0.4) / water_mean * water;
			float ripple = sin(p.x * 0.09 - TIME * 1.6 + sin(p.y * 0.9) * 2.0);
			w += vec3(0.08, 0.10, 0.10) * smoothstep(0.85, 1.0, ripple) * edge_k;
			float glint = noise(vec2(p.x / 7.0 - TIME * 2.2, floor(p.y / 3.0) * 3.1));
			w += vec3(0.14, 0.16, 0.16) * smoothstep(0.86, 0.95, glint) * edge_k;
			// Darker toward the banks: depth.
			w *= mix(0.8, 1.0, smoothstep(0.0, 6.0, bank_edge - 3.0 - d));
			// A lighter channel down the middle.
			w += vec3(0.05, 0.07, 0.07) * (1.0 - smoothstep(0.0, 5.0, d));
			col = w;
		}
	}

	// Fade beyond the world rect.
	vec2 q = max(vec2(0.0), max(-p, p - world));
	float outside = length(q);
	col *= mix(1.0, 0.82, smoothstep(40.0, 320.0, outside));

	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(g), desaturate) * tint;
	COLOR = vec4(col, 1.0);
}

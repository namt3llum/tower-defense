shader_type canvas_item;
// Battlefield ground: soft noise grass on both halves (enemy side warmer,
// yellower), a small river between the halves, and a light vignette beyond
// the 1280x720 world so wide and tall screens have no dead bands. Kept cheap for WebGL2 / GLES3.

uniform vec2 origin = vec2(0.0);          // World position of this rect's top-left.
uniform vec2 world = vec2(1280.0, 720.0);
uniform float split = 344.0;              // River center line (world y).
uniform vec3 foe_grass : source_color = vec3(0.42, 0.55, 0.26);
uniform vec3 me_grass : source_color = vec3(0.32, 0.54, 0.29);
uniform vec3 water : source_color = vec3(0.24, 0.50, 0.66);
uniform vec3 bank : source_color = vec3(0.42, 0.36, 0.25);
uniform float desaturate = 0.0;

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
	float n = noise(p / 140.0) * 0.5 + noise(p / 46.0) * 0.32 + noise(p / 13.0) * 0.18;
	bool top = p.y < split;
	vec3 base = top ? foe_grass : me_grass;
	// The warm top lawn varies less on the dark side, so its shade never
	// turns into brown, dead-looking turf.
	vec3 col = base * (top ? 0.90 + 0.20 * n : 0.84 + 0.30 * n);
	// Broad light and shade patches (120-200px), about +-6% with the light
	// ones a touch warmer, so open lawns have depth without any detail
	// competing with the towers. On top the shade is a plain -4% (same hue)
	// and the light patches go a touch yellower, never browner.
	float lp = smoothstep(0.36, 0.64, noise(p / 170.0 + vec2(5.3, 1.7)));
	col *= top ? mix(vec3(0.96), vec3(1.06, 1.07, 1.0), lp)
		: mix(vec3(0.93, 0.93, 0.95), vec3(1.06, 1.08, 0.99), lp);
	// Grass blade speckles: a few lighter and darker 3px cells.
	float s = hash(floor(p / 3.0));
	col *= s > 0.965 ? 1.09 : (s < 0.03 ? 0.92 : 1.0);
	// Small clover patches.
	float patch = smoothstep(0.62, 0.70, noise(p / 22.0 + 17.0));
	col = mix(col, col * vec3(1.08, 1.12, 0.92), patch * 0.5);

	// River between the halves, with muddy banks and a soft shadow.
	float d = abs(p.y - split);
	float shadow = 1.0 - 0.3 * (1.0 - smoothstep(11.0, 24.0, d));
	col *= shadow;
	float wobble = sin(p.x * 0.045) * 0.8 + sin(p.x * 0.13 + 1.7) * 0.4;
	float bank_edge = 12.0 + wobble;
	if (d < bank_edge) {
		col = bank * (0.9 + 0.2 * noise(p / 4.0));
	}
	if (d < bank_edge - 3.0) {
		float ripple = sin(p.x * 0.09 - TIME * 1.6 + sin(p.y * 0.9) * 2.0);
		vec3 w = water * (0.92 + 0.12 * noise(vec2(p.x / 18.0 - TIME * 0.6, p.y / 3.0)));
		w += vec3(0.10, 0.12, 0.12) * smoothstep(0.85, 1.0, ripple) * (1.0 - d / bank_edge);
		// Drifting glints: short bright dashes that slide downstream.
		float glint = noise(vec2(p.x / 7.0 - TIME * 2.2, floor(p.y / 3.0) * 3.1));
		w += vec3(0.16, 0.18, 0.18) * smoothstep(0.86, 0.95, glint) * (1.0 - d / bank_edge);
		col = w;
	}

	// Fade beyond the world rect.
	vec2 q = max(vec2(0.0), max(-p, p - world));
	float outside = length(q);
	col *= mix(1.0, 0.82, smoothstep(40.0, 320.0, outside));

	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(g), desaturate);
	COLOR = vec4(col, 1.0);
}

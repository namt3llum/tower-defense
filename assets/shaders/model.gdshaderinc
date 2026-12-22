// Every tower, troop, monster, tree and rock. The mesh carries its paint in
// the vertices and up to two joints per vertex (tools/models/lib.py), so an
// animated crowd is one instanced draw per type.
//
// Per instance: INSTANCE_CUSTOM = (walk phase in turns, aim yaw relative to
// the instance, recoil 0..1, state), where state packs team + 4 * frost
// step (0..3) + hit flash (0..0.9), see View3D.state().

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 team_you : source_color = vec3(0.05, 0.36, 1.0);
uniform vec3 team_foe : source_color = vec3(1.0, 0.10, 0.08);
uniform float bump = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 rim : source_color = vec3(0.55, 0.7, 0.9);
uniform float glow_k = 1.0;
uniform float opacity = 1.0;

varying vec3 rest;
varying vec3 rest_n;
varying vec4 paint;
varying vec3 team;
varying float frost;
varying float flash;
varying vec3 view_n;

vec3 rot_z(vec3 p, float a) { float s = sin(a), c = cos(a); return vec3(c * p.x - s * p.y, s * p.x + c * p.y, p.z); }
vec3 rot_y(vec3 p, float a) { float s = sin(a), c = cos(a); return vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z); }
vec3 rot_x(vec3 p, float a) { float s = sin(a), c = cos(a); return vec3(p.x, c * p.y - s * p.z, s * p.y + c * p.z); }

void joint(vec4 j, vec2 k, vec4 inst, float seed, inout vec3 p, inout vec3 n) {
	int kind = int(j.w + 0.5);
	if (kind == 0) { return; }
	vec3 q = p - j.xyz;
	float w = TAU * (inst.x + k.y);
	float t = TIME + seed;
	if (kind == 1) { float a = k.x * sin(w); q = rot_z(q, a); n = rot_z(n, a); }
	else if (kind == 2) { float a = -k.x * (0.12 + max(0.0, cos(w))); q = rot_z(q, a); n = rot_z(n, a); }
	else if (kind == 3) { float a = -k.x * sin(TAU * ((abs(k.x) > 0.4 ? t * 2.6 : inst.x) + k.y)); q = rot_x(q, a); n = rot_x(n, a); }
	else if (kind == 4) { float a = k.x * t * 1.6; q = rot_y(q, a); n = rot_y(n, a); }
	else if (kind == 5) { q = rot_y(q, inst.y); n = rot_y(n, inst.y); }
	else if (kind == 6) { q.x -= k.x * inst.z; }
	else if (kind == 7) { float a = inst.x * TAU; q = rot_x(q, a); n = rot_x(n, a); }
	else if (kind == 8) { q.y += k.x * sin(t * 2.4 + k.y * TAU); }
	else if (kind == 9) {
		float h = max(0.0, sin(w));
		float sq = 1.0 + k.x * (h - 0.45) * 1.6 + 0.02 * sin(t * 5.0);
		q.y = q.y * sq + 0.55 * h * h;
		q.xz /= sqrt(max(sq, 0.2));
		q.x += 0.12 * sin(w) * q.y;
	}
	else if (kind == 10) { float a = k.x * sin(w * 2.0); q = rot_z(q, a); q.y += abs(sin(w)) * k.x * 1.6; n = rot_z(n, a); }
	else if (kind == 11) { float a = -TAU * inst.x * k.x; q = rot_z(q, a); n = rot_z(n, a); }
	else if (kind == 12) {
		float a = k.x * (k.x > 0.04 ? sin(w) : sin(t * 1.3) + 0.5 * sin(t * 3.1));
		if (k.x > 0.2) { q = rot_y(q, a); n = rot_y(n, a); } else { q = rot_x(q, a * min(1.0, 0.25 + q.y * 0.3)); }
	}
	else if (kind == 13) { q.x -= fract(inst.x * 5.0) * k.x; }
	p = q + j.xyz;
}

void vertex() {
	rest = VERTEX;
	rest_n = NORMAL;
	paint = vec4(UV, UV2);
	float st = floor(INSTANCE_CUSTOM.w + 0.001);
	flash = INSTANCE_CUSTOM.w - st;
	frost = floor(st / 4.0) / 3.0;
	team = mod(st, 4.0) < 0.5 ? team_you : team_foe;
	float seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9, 78.2))) * 43758.5) * 9.0;
	vec3 p = VERTEX, n = NORMAL;
	joint(CUSTOM1, CUSTOM2.zw, INSTANCE_CUSTOM, seed, p, n);
	joint(CUSTOM0, CUSTOM2.xy, INSTANCE_CUSTOM, seed, p, n);
	VERTEX = p;
	NORMAL = n;
	view_n = (MODELVIEW_MATRIX * vec4(n, 0.0)).xyz;
}


vec3 to_linear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }

void fragment() {
	// Wear and grain, projected along the surface's main axis.
	vec3 an = abs(rest_n);
	vec2 duv = an.y > an.x && an.y > an.z ? rest.xz : (an.x > an.z ? rest.zy : rest.xy);
	vec3 d = texture(detail, duv * 0.23).rgb;
	float ao = COLOR.a;
	float metal = paint.y, glow = paint.z;
	vec3 base = to_linear(COLOR.rgb);
	base = mix(base, base * team, paint.w) * tint;
	float grime = mix(0.78, 1.12, d.r) * mix(0.7, 1.0, ao);
	// Bare edges stay clean, crevices collect dirt.
	base *= mix(grime, 1.0, clamp(glow, 0.0, 1.0));
	base = mix(base, base * vec3(0.75, 0.66, 0.55), (1.0 - ao) * 0.35 * (1.0 - clamp(glow, 0.0, 1.0)));

	vec3 n = normalize(NORMAL_SRC);
	// Bump from the grain's slope across the screen.
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	float h = d.g;
	vec3 r1 = cross(py, n), r2 = cross(n, px);
	float det = dot(px, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	float amt = bump * mix(0.035, 0.004, clamp(metal * 3.0 + 0.0, 0.0, 1.0));
	n = normalize(abs(det) * n - grad * amt);
	NORMAL = n;

	ALBEDO = mix(base, vec3(0.55, 0.85, 1.0), frost * (0.35 + 0.35 * d.r));
	METALLIC = metal * (1.0 - frost);
	ROUGHNESS = clamp(paint.x + (d.b - 0.5) * 0.35 - frost * 0.25, 0.06, 1.0);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	SPECULAR = 0.45;
	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	EMISSION = to_linear(COLOR.rgb) * mix(vec3(1.0), team, paint.w) * glow * glow_k
		+ rim * fres * 0.10 * ao + vec3(1.0, 0.9, 0.8) * flash * 0.75 + vec3(0.1, 0.35, 0.5) * frost * (0.25 + fres);
#ifdef GHOST
	ALPHA = opacity;
#endif
}

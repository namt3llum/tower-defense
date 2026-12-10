shader_type canvas_item;
// Soft dark edge round the visible field (the screen down to the tray),
// so the eye settles on the lanes. Black at `strength` at the very edge,
// easing out over `edge` pixels.

uniform vec2 size = vec2(1280.0, 592.0);
uniform float edge = 80.0;
uniform float strength = 0.18;

void fragment() {
	vec2 p = UV * size;
	float d = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y));
	float t = 1.0 - clamp(d / edge, 0.0, 1.0);
	COLOR = vec4(0.0, 0.0, 0.0, strength * t * t);
}

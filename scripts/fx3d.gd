class_name Fx3D
extends Node3D
## Every short-lived effect in the 3D world: particles, light glows and
## marks on the ground, flying debris. All drawn as three batches.

enum {DOT, SMOKE, STREAK, STAR, FLAME, BEAM, LEAF}
enum {GLOW, RING, RANGE, SCORCH, TICKS, FROST, BLOCKED, CHEVRON}

const MAX := 700


class P:
	var pos: Vector3
	var vel: Vector3
	var t := 0.0
	var life := 1.0
	var size0 := 1.0
	var size1 := 1.0
	var col: Color
	var shape := 0
	var add := 1.0        ## 1 = light, 0 = paint.
	var bright := 1.0
	var rot := 0.0
	var spin := 0.0
	var gravity := 0.0
	var drag := 0.0
	var axis := Vector3.ZERO  ## Streaks and beams: full length vector. Zero follows vel.
	var bounce := false


class Mark:
	var pos: Vector3
	var t := 0.0
	var life := 1.0
	var r0 := 1.0
	var r1 := 1.0
	var col: Color
	var shape := 0
	var add := 0.0
	var width := 0.03
	var rot := 0.0


class Chunk:
	var pos: Vector3
	var vel: Vector3
	var rot := Vector3.ZERO
	var spin := Vector3.ZERO
	var t := 0.0
	var life := 1.0
	var size := 0.2
	var col: Color


var quality := 1.0    ## Fewer particles on slow devices (0.3..1).
var rng := RandomNumberGenerator.new()
var parts: Array[P] = []
var marks: Array[Mark] = []
var chunks: Array[Chunk] = []
var later: Array = []  ## [seconds left, Callable]
var sparks: Batch
var ground: Batch
var debris: Batch


func setup(detail: Texture2D) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/spark.gdshader")
	sm.set_shader_parameter("detail", detail)
	sm.render_priority = 4
	sparks = Batch.new(quad, sm, false, 128)
	add_child(sparks)
	var flat := PlaneMesh.new()
	flat.size = Vector2(2, 2)
	var gm := ShaderMaterial.new()
	gm.shader = load("res://assets/shaders/decal.gdshader")
	gm.set_shader_parameter("detail", detail)
	gm.render_priority = 1
	ground = Batch.new(flat, gm, false, 64)
	add_child(ground)
	var box := BoxMesh.new()
	box.size = Vector3(1, 0.6, 0.75)
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.vertex_color_is_srgb = true
	bm.roughness = 0.6
	debris = Batch.new(box, bm, true, 32)
	add_child(debris)


func clear() -> void:
	parts.clear()
	marks.clear()
	chunks.clear()
	later.clear()


func delay(seconds: float, what: Callable) -> void:
	later.append([seconds, what])


## `ground` marks for this frame may be put between begin() and update().
func begin() -> void:
	ground.begin()


func update(delta: float) -> void:
	for l in later:
		l[0] -= delta
	for l in later.filter(func(x): return x[0] <= 0.0):
		l[1].call()
	later = later.filter(func(x): return x[0] > 0.0)

	for m in marks:
		m.t += delta
		var u := m.t / m.life
		if u < 1.0:
			var r := lerpf(m.r0, m.r1, 1.0 - (1.0 - u) * (1.0 - u))
			var a := m.col.a * minf(1.0, (1.0 - u) * (1.2 if m.add > 0.5 else 3.0))
			mark(m.shape, m.pos, r, Color(m.col, a), m.add, m.width, u, m.rot)
	marks = marks.filter(func(m): return m.t < m.life)
	ground.flush()

	sparks.begin()
	for p in parts:
		p.t += delta
		if p.t >= p.life:
			continue
		p.vel.y -= p.gravity * delta
		if p.drag > 0.0:
			p.vel *= maxf(0.0, 1.0 - p.drag * delta)
		p.pos += p.vel * delta
		p.rot += p.spin * delta
		if p.bounce and p.pos.y < 0.05:
			p.pos.y = 0.05
			p.vel.y = -p.vel.y * 0.35
		var u := p.t / p.life
		var size := lerpf(p.size0, p.size1, 1.0 - (1.0 - u) * (1.0 - u))
		var a := p.col.a * minf(1.0, (1.0 - u) * 1.8)
		if p.shape == SMOKE:
			a *= minf(1.0, u * 8.0)
		var ax := p.axis
		if ax == Vector3.ZERO and p.shape == STREAK:
			ax = p.vel * 0.05 + p.vel.normalized() * size
		sparks.put(Basis(ax, Vector3(0, size, 0), Vector3(0, 0, 1)), p.pos, Color(p.col, a),
			Color(p.shape, p.rot, p.add, p.bright))
	parts = parts.filter(func(p): return p.t < p.life)
	sparks.flush()

	debris.begin()
	for c in chunks:
		c.t += delta
		c.vel.y -= 26.0 * delta
		c.pos += c.vel * delta
		if c.pos.y < 0.08:
			c.pos.y = 0.08
			c.vel = Vector3(c.vel.x * 0.5, -c.vel.y * 0.3, c.vel.z * 0.5)
			c.spin *= 0.5
		c.rot += c.spin * delta
		var k := c.size * clampf((c.life - c.t) * 3.0, 0.0, 1.0)
		debris.put(Basis.from_euler(c.rot).scaled(Vector3(k, k, k)), c.pos, c.col, Color())
	chunks = chunks.filter(func(c): return c.t < c.life)
	debris.flush()


## A flat mark on the ground for this frame only.
func mark(shape: int, pos: Vector3, r: float, col: Color, add := 0.0, width := 0.03, param := 0.0, rot := 0.0) -> void:
	var b := Basis(Vector3.UP, rot) if rot != 0.0 else Basis.IDENTITY
	ground.put(b.scaled(Vector3(r, 1, r)), pos, col, Color(shape, param, add, width))


func part(shape: int, pos: Vector3, vel: Vector3, col: Color, life: float, s0: float, s1: float,
		add := 1.0, bright := 1.0) -> P:
	var p := P.new()
	p.shape = shape
	p.pos = pos
	p.vel = vel
	p.col = col
	p.life = life
	p.size0 = s0
	p.size1 = s1
	p.add = add
	p.bright = bright
	if parts.size() < MAX:
		parts.append(p)
	return p


func leave(shape: int, pos: Vector3, r0: float, r1: float, col: Color, life: float, add := 0.0, width := 0.03) -> void:
	var m := Mark.new()
	m.shape = shape
	m.pos = Vector3(pos.x, 0.07 + rng.randf() * 0.03, pos.z)
	m.r0 = r0
	m.r1 = r1
	m.col = col
	m.life = life
	m.add = add
	m.width = width
	m.rot = rng.randf() * TAU
	if marks.size() < 90:
		marks.append(m)


func count(n: int) -> int:
	return maxi(1, roundi(n * quality))


func ball(spread := 1.0, up := 0.0) -> Vector3:
	return (Vector3(rng.randfn(), absf(rng.randfn()) + up, rng.randfn()).normalized()) * spread


# --- The effects ----------------------------------------------------------------

func burst_sparks(pos: Vector3, n: int, col: Color, force: float, size := 0.09) -> void:
	for i in count(n):
		var p := part(STREAK, pos, ball(force * rng.randf_range(0.4, 1.2), 0.3), col, rng.randf_range(0.18, 0.5), size, size * 0.4, 1.0, 1.8)
		p.gravity = 22.0


func smoke(pos: Vector3, n: int, col: Color, size: float, rise := 1.5, life := 1.1) -> void:
	for i in count(n):
		var p := part(SMOKE, pos + ball(size * 0.35), ball(size * 0.7) + Vector3(0, rise, 0), col,
			life * rng.randf_range(0.7, 1.3), size * 0.6, size * 1.7, 0.0)
		p.rot = rng.randf() * TAU
		p.spin = rng.randf_range(-0.8, 0.8)
		p.drag = 1.6


func throw_chunks(pos: Vector3, n: int, col: Color, force: float, size := 0.26) -> void:
	for i in count(n):
		if chunks.size() > 120:
			return
		var c := Chunk.new()
		c.pos = pos
		c.vel = ball(force * rng.randf_range(0.5, 1.2), 0.6)
		c.spin = Vector3(rng.randf_range(-14, 14), rng.randf_range(-14, 14), rng.randf_range(-14, 14))
		c.size = size * rng.randf_range(0.5, 1.2)
		c.life = rng.randf_range(0.8, 1.5)
		c.col = col.darkened(rng.randf() * 0.35)
		chunks.append(c)


func explosion(pos: Vector3, r: float, dirt: Color) -> void:
	leave(GLOW, pos, r * 1.3, r * 2.2, Color("ff9a3c", 0.95), 0.32, 1.0)
	leave(RING, pos, r * 0.3, r * 1.15, Color("ffd9a0", 0.8), 0.35, 1.0, 0.05)
	leave(SCORCH, pos, r * 0.62, r * 0.62, Color(0.02, 0.018, 0.015, 0.6), 6.0)
	part(STAR, pos + Vector3(0, 0.8, 0), Vector3.ZERO, Color("ffe2a8"), 0.14, r * 2.4, r * 1.2, 1.0, 1.6)
	for i in count(8):
		var p := part(FLAME, pos + ball(r * 0.25), ball(r * 1.7, 0.25), Color("ff7a22"), rng.randf_range(0.22, 0.42), r * 0.55, r * 1.0, 1.0, 1.7)
		p.rot = rng.randf() * TAU
		p.drag = 4.0
	smoke(pos + Vector3(0, 0.6, 0), 5, Color(0.13, 0.12, 0.12, 0.7), r * 0.6, 2.4, 1.2)
	burst_sparks(pos + Vector3(0, 0.4, 0), 9, Color("ffc56b"), 15.0)
	throw_chunks(pos + Vector3(0, 0.3, 0), 5, dirt, 9.0, 0.24)


func muzzle(pos: Vector3, dir: Vector3, col: Color, size: float) -> void:
	part(STAR, pos + dir * size * 0.3, Vector3.ZERO, col, 0.07, size * 1.5, size * 1.9, 1.0, 2.0).rot = rng.randf() * TAU
	var f := part(STREAK, pos + dir * size * 0.6, Vector3.ZERO, col, 0.06, size * 0.6, size * 0.3, 1.0, 2.0)
	f.axis = -dir * size * 1.8
	leave(GLOW, pos, size * 1.6, size * 2.0, Color(col, 0.35), 0.09, 1.0)


func tracer(from: Vector3, to: Vector3, col: Color, width := 0.12) -> void:
	var d := to - from
	var life := clampf(d.length() / 130.0, 0.03, 0.12)
	var p := part(STREAK, from + d.normalized() * 1.2, d / life * 0.86, col, life, width, width, 1.0, 2.6)
	p.axis = d.normalized() * minf(3.4, d.length() * 0.6)


func impact(pos: Vector3, col: Color) -> void:
	burst_sparks(pos, 3, col, 8.0, 0.07)
	part(DOT, pos, Vector3.ZERO, col, 0.09, 0.8, 0.5, 1.0, 1.4)


func rail(from: Vector3, to: Vector3) -> void:
	var d := to - from
	var b := part(BEAM, from + d * 0.5, Vector3.ZERO, Color("b86bff"), 0.26, 0.75, 0.1, 1.0, 2.0)
	b.axis = d
	for i in count(12):
		var u := rng.randf()
		var p := part(DOT, from + d * u + ball(0.2), ball(1.2), Color("c99bff"), rng.randf_range(0.25, 0.6), 0.3, 0.05, 1.0, 1.4)
		p.drag = 2.0
	leave(RING, to, 0.3, 2.0, Color("c79bff", 0.9), 0.3, 1.0, 0.06)
	leave(GLOW, to, 2.4, 3.0, Color("9a4dff", 0.8), 0.3, 1.0)
	burst_sparks(to, 10, Color("d9b8ff"), 13.0)


func frost_burst(pos: Vector3, r: float) -> void:
	leave(FROST, pos, r * 0.6, r, Color(0.75, 0.93, 1.0, 0.5), 1.5)
	leave(RING, pos, r * 0.3, r * 1.05, Color("8fe6ff", 0.9), 0.4, 1.0, 0.04)
	leave(GLOW, pos, r, r * 1.3, Color("4fc8ff", 0.6), 0.35, 1.0)
	for i in count(9):
		var p := part(SMOKE, pos + ball(r * 0.4), ball(r * 0.9), Color(0.75, 0.92, 1.0, 0.33), rng.randf_range(0.5, 0.9), r * 0.3, r * 0.75, 0.25)
		p.drag = 3.0
	for i in count(8):
		var s := part(STREAK, pos + Vector3(0, 0.5, 0), ball(9.0, 0.5), Color("cdf4ff"), rng.randf_range(0.25, 0.5), 0.12, 0.04, 1.0, 1.5)
		s.gravity = 18.0


func build_up(pos: Vector3, team: Color) -> void:
	leave(RING, pos, 0.6, 3.4, Color(team, 0.9), 0.5, 1.0, 0.05)
	leave(GLOW, pos, 3.0, 3.6, Color(team, 0.7), 0.5, 1.0)
	smoke(pos, 7, Color(0.5, 0.46, 0.4, 0.5), 1.1, 0.8, 0.8)
	for i in count(16):
		var a := rng.randf() * TAU
		var p := part(DOT, pos + Vector3(cos(a), 0.1, sin(a)) * 1.9, Vector3(0, rng.randf_range(4, 9), 0), team.lightened(0.3), rng.randf_range(0.3, 0.6), 0.22, 0.05, 1.0, 1.8)
		p.drag = 1.5


func level_up(pos: Vector3) -> void:
	leave(RING, pos, 0.8, 4.2, Color("ffd25a", 1.0), 0.6, 1.0, 0.05)
	leave(GLOW, pos, 3.4, 4.0, Color("ffb52e", 0.8), 0.6, 1.0)
	var b := part(BEAM, pos + Vector3(0, 4.5, 0), Vector3.ZERO, Color("ffcf5a"), 0.45, 2.6, 0.3, 1.0, 1.1)
	b.axis = Vector3(0, 9, 0)
	for i in count(20):
		var a := rng.randf() * TAU
		var p := part(DOT, pos + Vector3(cos(a), 0.2, sin(a)) * rng.randf_range(0.8, 2.0), Vector3(0, rng.randf_range(5, 12), 0), Color("ffe08a"), rng.randf_range(0.4, 0.8), 0.24, 0.04, 1.0, 1.8)
		p.drag = 1.2


func wreck(pos: Vector3, team: Color, size: float) -> void:
	part(STAR, pos, Vector3.ZERO, Color("ffd59a"), 0.13, size * 2.6, size, 1.0, 1.5)
	leave(GLOW, pos, size * 1.6, size * 2.4, Color("ff9a3c", 0.8), 0.3, 1.0)
	leave(SCORCH, pos, size * 0.7, size * 0.7, Color(0.02, 0.018, 0.016, 0.45), 4.0)
	for i in count(5):
		part(FLAME, pos + ball(size * 0.3), ball(size * 2.0, 0.4), Color("ff8a2e"), rng.randf_range(0.2, 0.38), size * 0.5, size * 0.9, 1.0, 1.6).drag = 4.0
	burst_sparks(pos, 10, Color("ffcf7a"), 12.0)
	smoke(pos, 3, Color(0.12, 0.12, 0.13, 0.6), size * 0.55, 2.0, 1.0)
	throw_chunks(pos, 5, team, 8.0, 0.2 * size)
	throw_chunks(pos, 4, Color("5a626c"), 8.0, 0.18 * size)


func splat(pos: Vector3, col: Color, size: float) -> void:
	leave(SCORCH, pos, size * 0.8, size * 1.15, Color(col.darkened(0.35), 0.8), 5.0)
	leave(GLOW, pos, size * 1.5, size * 2.0, Color(col, 0.45), 0.35, 1.0)
	for i in count(12):
		var p := part(DOT, pos + ball(size * 0.3), ball(rng.randf_range(4, 10), 0.6), col, rng.randf_range(0.35, 0.7), 0.42 * size, 0.12, 0.15, 1.2)
		p.gravity = 24.0
		p.bounce = true
	smoke(pos, 3, Color(col.darkened(0.3), 0.45), size * 0.6, 1.2, 0.8)


func heal(pos: Vector3, r: float) -> void:
	leave(RING, pos, r * 0.3, r, Color("5dff9a", 0.55), 0.55, 1.0, 0.03)
	for i in count(6):
		var a := rng.randf() * TAU
		var p := part(DOT, pos + Vector3(cos(a), 0.2, sin(a)) * r * rng.randf_range(0.2, 0.8), Vector3(0, rng.randf_range(2.5, 5), 0), Color("7dffb0"), rng.randf_range(0.4, 0.8), 0.26, 0.05, 1.0, 1.4)
		p.drag = 0.8


func step_dust(pos: Vector3, col: Color, size: float) -> void:
	var p := part(SMOKE, pos, Vector3(rng.randf_range(-0.5, 0.5), 0.5, rng.randf_range(-0.5, 0.5)), Color(col, 0.28), rng.randf_range(0.4, 0.8), size * 0.5, size * 1.4, 0.0)
	p.rot = rng.randf() * TAU

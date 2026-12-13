class_name Vfx
extends Node2D
## Visual-only particles: muzzle flashes, explosions, smoke, debris, ground
## marks, build and upgrade bursts, and the ambient life of each biome
## (leaves, snow, embers, butterflies, birds). Nothing here touches the game
## rules. Three layers:
##   GROUND  marks on the ground (scorch, frost, goo), drawn by main under units;
##   OVER    normal-blend particles over the units (smoke, debris), drawn by main;
##   GLOW    additive light (flashes, fire, sparks), drawn by this node itself,
##           which sits above main with an additive material.

const GROUND := 0
const OVER := 1
const GLOW := 2
const MAX_PARTS := 900
const MAX_MARKS := 70

var tex := {}
var parts: Array = []      ## OVER and GLOW particles.
var marks: Array = []      ## GROUND marks.
var prints: Array = []     ## Footprints in snow and sand (their own, smaller budget).
var flyers: Array = []     ## Butterflies and birds (ambient, live long).
var biome := "meadow"
var view := Rect2(0, 0, 1280, 720)
var amb_acc := 0.0
var fly_acc := 0.0
var quality := 1.0         ## Lowered when frames get slow (fewer particles).
var pending: Array = []    ## [seconds left, Callable]: effects that wait (a shot landing).


func _ready() -> void:
	for n in ["soft", "smoke1", "smoke2", "flame", "ring", "streak", "star", "shard", "chunk", "scorch",
			"frostmark", "goo", "leaf", "petal", "wing", "bird"]:
		tex[n] = load("res://assets/fx/%s.png" % n)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func clear() -> void:
	pending.clear()
	parts.clear()
	marks.clear()
	prints.clear()
	flyers.clear()


## One particle. `o` may hold: vel, acc (Vector2), drag, rot, spin, z, vz
## (height and its speed: falls with gravity and bounces, drawn with a
## shadow), stretch (x scale along the velocity), fade_in, c1 (end color).
func emit(layer: int, t: String, pos: Vector2, life: float, s0: float, s1: float, c0: Color, o := {}) -> void:
	if parts.size() >= MAX_PARTS * quality:
		return
	var p := {"layer": layer, "tex": tex[t], "pos": pos, "life": life, "t": 0.0, "s0": s0, "s1": s1,
		"c0": c0, "c1": o.get("c1", Color(c0, 0.0)), "vel": o.get("vel", Vector2.ZERO),
		"acc": o.get("acc", Vector2.ZERO), "drag": o.get("drag", 0.0), "rot": o.get("rot", randf() * TAU),
		"spin": o.get("spin", 0.0), "z": o.get("z", -1.0), "vz": o.get("vz", 0.0),
		"stretch": o.get("stretch", 1.0), "fade_in": o.get("fade_in", 0.0), "align": o.get("align", false),
		"ease": o.get("ease", 0.5)}
	parts.append(p)


func footprint(pos: Vector2, size: float, col: Color) -> void:
	if prints.size() >= 160:
		prints.pop_front()
	prints.append({"tex": tex.soft, "pos": pos, "size": size, "life": 6.0, "t": 0.0, "col": col, "rot": 0.0})


func mark(t: String, pos: Vector2, size: float, life: float, col: Color) -> void:
	if marks.size() >= MAX_MARKS:
		marks.pop_front()
	marks.append({"tex": tex[t], "pos": pos, "size": size, "life": life, "t": 0.0, "col": col,
		"rot": randf() * TAU})


func later(delay: float, f: Callable) -> void:
	pending.append([delay, f])


func update(delta: float) -> void:
	var due := []
	for d in pending:
		d[0] -= delta
		if d[0] <= 0.0:
			due.append(d)
	for d in due:
		pending.erase(d)
		d[1].call()
	for p in parts:
		p.t += delta
		p.vel += p.acc * delta
		if p.drag > 0.0:
			p.vel *= maxf(0.0, 1.0 - p.drag * delta)
		p.pos += p.vel * delta
		p.rot += p.spin * delta
		if p.z >= 0.0:
			p.vz -= 260.0 * delta
			p.z += p.vz * delta
			if p.z < 0.0:
				p.z = 0.0
				p.vz = -p.vz * 0.35
				p.vel *= 0.5
				p.spin *= 0.5
	parts = parts.filter(func(p): return p.t < p.life)
	for m in marks:
		m.t += delta
	marks = marks.filter(func(m): return m.t < m.life)
	for m in prints:
		m.t += delta
	prints = prints.filter(func(m): return m.t < m.life)
	_update_flyers(delta)
	queue_redraw()


func _draw() -> void:
	_draw_parts(self, GLOW)


## Main calls this inside its own _draw for the GROUND and OVER layers.
func draw_layer(ci: CanvasItem, layer: int) -> void:
	if layer == GROUND:
		for m in prints + marks:
			var k: float = m.t / m.life
			var a: float = minf(1.0, m.t * 12.0) * (1.0 - smoothstep(0.6, 1.0, k))
			_tex(ci, m.tex, m.pos, m.rot, Vector2(m.size, m.size), Color(m.col, m.col.a * a))
		return
	_draw_parts(ci, layer)
	if layer == OVER:
		_draw_flyers(ci)


func _draw_parts(ci: CanvasItem, layer: int) -> void:
	for p in parts:
		if p.layer != layer:
			continue
		var k: float = p.t / p.life
		var e: float = 1.0 - pow(1.0 - k, 1.0 + p.ease * 2.0)
		var s: float = lerpf(p.s0, p.s1, e)
		var c: Color = p.c0.lerp(p.c1, k)
		if p.fade_in > 0.0:
			c.a *= minf(1.0, p.t / p.fade_in)
		var rot: float = p.vel.angle() if p.align else p.rot
		var at: Vector2 = p.pos
		if p.z >= 0.0:
			# Debris in the air: its shadow on the ground, the chunk raised.
			_tex(ci, p.tex, at + Vector2(1, 2), rot, Vector2(s, s), Color(0, 0, 0, 0.25 * c.a))
			at += Vector2(0, -p.z)
		_tex(ci, p.tex, at, rot, Vector2(s * p.stretch, s), c)


func _tex(ci: CanvasItem, t: Texture2D, pos: Vector2, rot: float, size: Vector2, col: Color) -> void:
	ci.draw_set_transform(pos, rot, Vector2.ONE)
	ci.draw_texture_rect(t, Rect2(-size / 2.0, size), false, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- Presets -----------------------------------------------------------

func _rv(d: Vector2, spread: float, lo: float, hi: float) -> Vector2:
	return d.rotated(randf_range(-spread, spread)) * randf_range(lo, hi)


func _circ(lo: float, hi: float) -> Vector2:
	return Vector2.RIGHT.rotated(randf() * TAU) * randf_range(lo, hi)


## A tower fired: flash and smoke at the muzzle, by tower type and level.
func muzzle(type: String, tip: Vector2, dir: Vector2, level: int) -> void:
	var lk := 1.0 + 0.15 * (level - 1)
	match type:
		"gun":
			emit(GLOW, "star", tip + dir * 3.0, 0.07, 16.0 * lk, 10.0, Color(1.0, 0.85, 0.5, 0.9))
			emit(GLOW, "streak", tip + dir * 6.0, 0.06, 14.0 * lk, 10.0, Color(1.0, 0.8, 0.4, 0.8),
				{"rot": dir.angle(), "stretch": 2.2})
			emit(OVER, "smoke1", tip, 0.45, 5.0, 12.0, Color(0.9, 0.9, 0.88, 0.35),
				{"vel": _rv(dir, 0.4, 8, 18), "drag": 2.0, "spin": randf_range(-1, 1)})
		"cannon":
			emit(GLOW, "flame", tip + dir * 5.0, 0.12, 14.0 * lk, 22.0 * lk, Color(1.0, 0.8, 0.5, 1.0),
				{"rot": dir.angle()})
			emit(GLOW, "soft", tip, 0.18, 30.0 * lk, 44.0, Color(1.0, 0.6, 0.25, 0.5))
			for i in 5:
				emit(OVER, "smoke1" if i % 2 else "smoke2", tip + dir * 4.0, randf_range(0.6, 1.0), 7.0, 20.0 * lk,
					Color(0.82, 0.8, 0.76, 0.55), {"vel": _rv(dir, 0.9, 10, 34), "drag": 2.5,
					"spin": randf_range(-1.5, 1.5), "acc": Vector2(4, -6)})
		"frost":
			emit(GLOW, "star", tip, 0.12, 18.0 * lk, 8.0, Color(0.6, 0.9, 1.0, 0.9), {"spin": 3.0})
			emit(GLOW, "soft", tip, 0.25, 20.0 * lk, 30.0, Color(0.4, 0.75, 1.0, 0.45))
			for i in 4:
				emit(OVER, "shard", tip, 0.35, 5.0, 2.0, Color(1, 1, 1, 0.95),
					{"vel": _rv(dir, 0.8, 20, 45), "drag": 3.0, "align": true})
		"sniper":
			emit(GLOW, "streak", tip + dir * 10.0, 0.09, 18.0 * lk, 12.0, Color(1.0, 0.9, 0.6, 1.0),
				{"rot": dir.angle(), "stretch": 3.0})
			emit(GLOW, "star", tip, 0.1, 22.0 * lk, 10.0, Color(1.0, 0.95, 0.75, 0.9))
			emit(OVER, "smoke2", tip, 0.8, 6.0, 16.0, Color(0.85, 0.85, 0.85, 0.35),
				{"vel": dir * 8.0, "drag": 1.5, "acc": Vector2(3, -5)})


## A round in flight: a glowing streak from `from` to `to` over `time`.
func tracer(from: Vector2, to: Vector2, time: float, col: Color, size: float) -> void:
	var d := to - from
	emit(GLOW, "streak", from, maxf(time, 0.03), size, size, col, {"vel": d / maxf(time, 0.03), "align": true,
		"stretch": 3.0, "c1": col})


## A bullet or rifle round hit something: sparks and a puff.
func impact(pos: Vector2, dir: Vector2, big := false) -> void:
	var n := 5 if big else 3
	for i in n:
		emit(GLOW, "streak", pos, randf_range(0.12, 0.22), 7.0, 3.0, Color(1.0, 0.8, 0.4, 1.0),
			{"vel": _rv(-dir, 1.1, 60, 140), "drag": 6.0, "align": true, "stretch": 2.5})
	emit(GLOW, "soft", pos, 0.12, 10.0 if not big else 18.0, 4.0, Color(1.0, 0.85, 0.6, 0.7))
	emit(OVER, "smoke2", pos, 0.4, 4.0, 10.0, Color(0.85, 0.8, 0.7, 0.3), {"vel": _rv(-dir, 0.6, 5, 15)})


## Cannon shell burst: fireball, shockwave, debris, rising smoke, scorch.
func explosion(pos: Vector2, radius: float, ground: Color) -> void:
	var r := radius
	emit(GLOW, "soft", pos, 0.25, r * 1.6, r * 2.6, Color(1.0, 0.6, 0.25, 0.75))
	emit(GLOW, "ring", pos, 0.3, r * 0.6, r * 2.3, Color(1.0, 0.85, 0.6, 0.7), {"ease": 1.0})
	for i in 6:
		emit(GLOW, "flame", pos + _circ(0, r * 0.35), randf_range(0.22, 0.4), r * 0.5, r * randf_range(0.9, 1.3),
			Color(1.0, 0.85, 0.6, 1.0), {"vel": _circ(10, 40), "drag": 3.0, "spin": randf_range(-2, 2),
			"c1": Color(0.6, 0.15, 0.05, 0.0)})
	for i in 7:
		emit(GLOW, "streak", pos, randf_range(0.2, 0.35), 8.0, 3.0, Color(1.0, 0.75, 0.35, 1.0),
			{"vel": _circ(120, 220), "drag": 4.0, "align": true, "stretch": 2.5})
	for i in 6:
		emit(OVER, "chunk", pos, randf_range(0.7, 1.1), randf_range(4.0, 7.0), 4.0, ground,
			{"vel": _circ(30, 80), "z": 2.0, "vz": randf_range(60, 120), "spin": randf_range(-10, 10),
			"c1": Color(ground, 0.0)})
	for i in 5:
		emit(OVER, "smoke1" if i % 2 else "smoke2", pos + _circ(0, r * 0.4), randf_range(0.9, 1.5), r * 0.5,
			r * 1.3, Color(0.35, 0.32, 0.3, 0.6), {"vel": _circ(8, 25) + Vector2(0, -14), "drag": 1.2,
			"spin": randf_range(-1, 1), "fade_in": 0.08, "c1": Color(0.55, 0.53, 0.5, 0.0)})
	mark("scorch", pos, r * 1.6, 7.0, Color(1, 1, 1, 0.7))


## Frost shell burst: shards outward, icy mist, a frost patch on the ground.
func frost_burst(pos: Vector2, radius: float) -> void:
	var r := radius
	emit(GLOW, "soft", pos, 0.35, r * 1.2, r * 2.2, Color(0.35, 0.7, 1.0, 0.6))
	emit(GLOW, "ring", pos, 0.35, r * 0.5, r * 2.1, Color(0.7, 0.95, 1.0, 0.8), {"ease": 1.0})
	emit(GLOW, "star", pos, 0.2, r * 1.2, r * 0.6, Color(0.8, 0.95, 1.0, 0.9), {"spin": 2.0})
	for i in 10:
		emit(OVER, "shard", pos, randf_range(0.35, 0.6), randf_range(6.0, 10.0), 3.0, Color(1, 1, 1, 1),
			{"vel": _circ(60, 130), "drag": 4.0, "align": true})
	for i in 4:
		emit(OVER, "smoke2", pos + _circ(0, r * 0.5), randf_range(0.8, 1.2), r * 0.6, r * 1.2,
			Color(0.85, 0.95, 1.0, 0.45), {"vel": _circ(5, 15), "drag": 1.0, "spin": randf_range(-0.6, 0.6)})
	mark("frostmark", pos, r * 1.9, 5.0, Color(1, 1, 1, 0.75))


## Something died: dust (or a wisp of violet spirit for a wild monster,
## a goo splat for a Slime, a fireball for the Brute's tank).
func death(pos: Vector2, size: float, type: String, wild: bool, ground: Color) -> void:
	var fly := type in ["swarm", "bat"]
	if type == "slime":
		mark("goo", pos, size * 2.2, 6.0, Color(0.55, 0.85, 0.35, 0.8))
	elif type == "brute":
		explosion(pos, size * 1.1, ground)
		return
	elif not fly:
		for i in 6:
			emit(OVER, "smoke1" if i % 2 else "smoke2", pos + _circ(0, size * 0.4), randf_range(0.5, 0.8),
				size * 0.5, size * 1.1, Color(ground.lightened(0.35), 0.5), {"vel": _circ(15, 35), "drag": 3.0})
	if wild:
		for i in 5:
			emit(GLOW, "soft", pos + _circ(0, size * 0.3), randf_range(0.6, 1.0), 9.0, 2.0,
				Color(0.7, 0.45, 1.0, 0.7), {"vel": _circ(5, 15) + Vector2(0, -35), "drag": 1.0, "fade_in": 0.1})
	else:
		emit(GLOW, "star", pos, 0.15, size * 1.2, size * 0.4, Color(1, 0.95, 0.85, 0.6))


## A tower was built: dust ring, flying wood bits, sparkles rising.
func build(pos: Vector2, ground: Color) -> void:
	emit(GLOW, "ring", pos, 0.35, 20.0, 70.0, Color(1, 0.95, 0.8, 0.6), {"ease": 1.0})
	for i in 10:
		var d := Vector2.RIGHT.rotated(i * TAU / 10.0)
		emit(OVER, "smoke1" if i % 2 else "smoke2", pos + d * 18.0, randf_range(0.6, 0.9), 10.0, 22.0,
			Color(ground.lightened(0.45), 0.55), {"vel": d * randf_range(25, 45), "drag": 3.0})
	for i in 6:
		emit(OVER, "chunk", pos, randf_range(0.6, 0.9), randf_range(3.0, 5.0), 3.0, Color("a07a4f"),
			{"vel": _circ(30, 60), "z": 6.0, "vz": randf_range(70, 110), "spin": randf_range(-12, 12)})
	for i in 8:
		emit(GLOW, "star", pos + _circ(0, 20), randf_range(0.6, 1.0), 8.0, 2.0, Color(1, 0.9, 0.6, 0.9),
			{"vel": Vector2(0, -randf_range(20, 45)), "drag": 1.0, "fade_in": 0.1})


## A tower was upgraded: a column of golden light, rising sparkles, a ring.
func upgrade(pos: Vector2, level: int) -> void:
	var gold := Color(1.0, 0.85, 0.4)
	emit(GLOW, "soft", pos, 0.6, 50.0, 80.0, Color(gold, 0.6), {"fade_in": 0.08})
	emit(GLOW, "streak", pos + Vector2(0, -40), 0.6, 30.0, 60.0, Color(gold, 0.55),
		{"rot": PI / 2, "stretch": 3.5, "fade_in": 0.1})
	emit(GLOW, "ring", pos, 0.45, 24.0, 90.0, Color(gold, 0.8), {"ease": 1.0})
	for i in 14 + level * 4:
		emit(GLOW, "star", pos + _circ(4, 26), randf_range(0.7, 1.2), randf_range(6.0, 11.0), 2.0,
			Color(1, 0.9, 0.55, 1.0), {"vel": Vector2(randf_range(-8, 8), -randf_range(30, 70)), "drag": 0.8,
			"spin": randf_range(-3, 3)})


## A keep took a hit: stone chunks and dust off its walls.
func base_hit(pos: Vector2) -> void:
	for i in 7:
		emit(OVER, "chunk", pos + _circ(0, 14), randf_range(0.7, 1.0), randf_range(4.0, 7.0), 4.0, Color("9c958c"),
			{"vel": _circ(30, 80), "z": 16.0, "vz": randf_range(40, 100), "spin": randf_range(-10, 10)})
	for i in 4:
		emit(OVER, "smoke1", pos + _circ(0, 18), 0.9, 14.0, 30.0, Color(0.75, 0.72, 0.68, 0.5),
			{"vel": _circ(10, 25), "drag": 2.0})
	emit(GLOW, "soft", pos, 0.25, 50.0, 70.0, Color(1.0, 0.4, 0.3, 0.45))


## A damaged keep smokes (and burns when nearly lost), every frame.
func keep_smoke(pos: Vector2, hurt: float, delta: float) -> void:
	if hurt <= 0.0 or randf() > delta * (3.0 + 9.0 * hurt) * quality:
		return
	var at := pos + Vector2(randf_range(-14, 14), randf_range(-16, 4))
	emit(OVER, "smoke1" if randf() < 0.5 else "smoke2", at, randf_range(1.6, 2.4), 8.0, 26.0 + 14.0 * hurt,
		Color(0.22, 0.2, 0.2, 0.25 + 0.3 * hurt), {"vel": Vector2(randf_range(4, 10), -randf_range(16, 26)),
		"drag": 0.3, "spin": randf_range(-0.5, 0.5), "fade_in": 0.3, "c1": Color(0.5, 0.48, 0.46, 0.0)})
	if hurt > 0.5 and randf() < 0.5:
		emit(GLOW, "flame", at + Vector2(0, 6), randf_range(0.3, 0.5), 9.0, 4.0, Color(1.0, 0.7, 0.35, 0.9),
			{"vel": Vector2(0, -20)})


## Coin glints round the gold chip and drop dial.
func glint(pos: Vector2) -> void:
	emit(GLOW, "star", pos + _circ(0, 6), 0.35, 12.0, 2.0, Color(1, 0.9, 0.5, 1.0), {"spin": 4.0})


# --- Ambient biome life ------------------------------------------------

## Spawns this biome's drifting particles over `view` (world rect).
func ambient(delta: float) -> void:
	amb_acc += delta * quality
	var rate := 0.0
	match biome:
		"meadow": rate = 1.6
		"autumn": rate = 5.0
		"winter": rate = 26.0
		"desert": rate = 2.5
		"volcanic": rate = 7.0
	var step := 1.0 / maxf(rate, 0.01)
	while amb_acc > step:
		amb_acc -= step
		_amb_one()
	fly_acc += delta
	if fly_acc > 1.0:
		fly_acc = 0.0
		var want: int = {"meadow": 4, "autumn": 2, "winter": 0, "desert": 1, "volcanic": 0}.get(biome, 0)
		var butterflies := flyers.filter(func(f): return f.kind == "butterfly").size()
		if butterflies < want:
			_spawn_butterfly()
		var birds := flyers.filter(func(f): return f.kind == "bird").size()
		if birds == 0 and randf() < 0.08:
			_spawn_birds()


func _amb_one() -> void:
	var p := Vector2(randf_range(view.position.x - 60, view.end.x), randf_range(view.position.y - 40, view.end.y))
	match biome:
		"meadow":
			emit(OVER, "petal", p, 7.0, 4.0, 4.0, Color(1.0, 0.95, 0.97, 0.85).lerp(Color("ffc4dd"), randf()),
				{"vel": Vector2(randf_range(14, 26), randf_range(4, 10)), "spin": randf_range(-3, 3), "fade_in": 1.0,
				"c1": Color(1, 1, 1, 0.0)})
		"autumn":
			var c: Color = [Color("e8792d"), Color("d9472b"), Color("f0b33a"), Color("b5562a")][randi() % 4]
			emit(OVER, "leaf", p, 8.0, 9.0, 9.0, c, {"vel": Vector2(randf_range(16, 30), randf_range(8, 16)),
				"spin": randf_range(-2.5, 2.5), "fade_in": 1.0, "c1": Color(c, 0.0)})
		"winter":
			var s := randf_range(2.0, 5.0)
			emit(GLOW, "soft", p, 6.0, s, s, Color(0.85, 0.9, 1.0, 0.55), {"vel": Vector2(randf_range(6, 16),
				randf_range(18, 34)), "fade_in": 0.8, "c1": Color(0.85, 0.9, 1.0, 0.0)})
		"desert":
			emit(OVER, "smoke2", p, 5.0, 40.0, 80.0, Color(0.95, 0.85, 0.65, 0.09), {"vel": Vector2(randf_range(30, 50),
				randf_range(-4, 4)), "fade_in": 1.5, "spin": 0.2})
		"volcanic":
			emit(GLOW, "soft", p + Vector2(0, 60), 4.0, randf_range(3.0, 5.0), 1.5, Color(1.0, 0.55, 0.2, 0.9),
				{"vel": Vector2(randf_range(4, 14), -randf_range(14, 30)), "fade_in": 0.5,
				"c1": Color(1.0, 0.3, 0.1, 0.0)})
			if randf() < 0.15:
				emit(OVER, "smoke1", p, 6.0, 60.0, 110.0, Color(0.2, 0.18, 0.18, 0.08), {"vel": Vector2(10, -6),
					"fade_in": 2.0, "spin": 0.1})


func _spawn_butterfly() -> void:
	var cols := [Color("ffd84a"), Color("ff8f4a"), Color("8fd0ff"), Color("ffffff"), Color("e88aff")]
	var p := Vector2(randf_range(view.position.x, view.end.x), randf_range(view.position.y, view.end.y))
	flyers.append({"kind": "butterfly", "pos": p, "vel": _circ(10, 20), "t": 0.0, "life": randf_range(14, 24),
		"col": cols[randi() % cols.size()], "ph": randf() * TAU})


func _spawn_birds() -> void:
	var y := randf_range(view.position.y + 80, view.end.y - 80)
	var left := randf() < 0.5
	var x := view.position.x - 80 if left else view.end.x + 80
	var v := Vector2(70 if left else -70, randf_range(-12, 12))
	for i in randi_range(2, 4):
		flyers.append({"kind": "bird", "pos": Vector2(x, y) - v.normalized() * i * 26 + v.orthogonal().normalized()
			* (i % 2 * 2 - 1) * i * 16, "vel": v, "t": 0.0, "life": 30.0, "ph": randf() * TAU})


func _update_flyers(delta: float) -> void:
	for f in flyers:
		f.t += delta
		if f.kind == "butterfly":
			f.vel = (f.vel + _circ(0, 60) * delta).limit_length(26.0)
			if not view.grow(-20).has_point(f.pos):
				f.vel += (view.get_center() - f.pos).normalized() * 30.0 * delta
		f.pos += f.vel * delta
	flyers = flyers.filter(func(f): return f.t < f.life and view.grow(200).has_point(f.pos))


func _draw_flyers(ci: CanvasItem) -> void:
	for f in flyers:
		var a := minf(1.0, f.t) * minf(1.0, (f.life - f.t))
		if f.kind == "butterfly":
			var flap := absf(sin(f.t * 16.0 + f.ph))
			var ang: float = f.vel.angle() + PI / 2
			_tex(ci, tex.soft, f.pos + Vector2(6, 10), 0.0, Vector2(6, 6), Color(0, 0, 0, 0.18 * a))
			for side in [-1.0, 1.0]:
				var o := Vector2(side * 2.6 * (0.3 + flap), 0).rotated(ang)
				ci.draw_set_transform(f.pos + o, ang, Vector2(side * (0.25 + 0.75 * flap), 1.0))
				ci.draw_texture_rect(tex.wing, Rect2(Vector2(0, -4), Vector2(5, 8)), false, Color(f.col, a))
				ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			# Birds high up: a small pale bird, its shadow far off on the ground.
			var flap := 0.75 + 0.25 * sin(f.t * 7.0 + f.ph)
			var ang: float = f.vel.angle() + PI / 2
			ci.draw_set_transform(f.pos + Vector2(40, 70), ang, Vector2(flap, 1.0))
			ci.draw_texture_rect(tex.bird, Rect2(Vector2(-14, -7), Vector2(28, 14)), false, Color(0, 0, 0, 0.16 * a))
			ci.draw_set_transform(f.pos, ang, Vector2(flap, 1.0))
			ci.draw_texture_rect(tex.bird, Rect2(Vector2(-11, -5.5), Vector2(22, 11)), false,
				Color(0.97, 0.97, 0.95, 0.95 * a))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

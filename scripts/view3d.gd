class_name View3D
extends Node3D
## The battlefield in 3D: land, light, towers, units and effects, drawn from
## a Sim. It never changes the rules' state; it only hangs a little `vis`
## dictionary on towers and troops for smoothing. One unit here is 10 game
## pixels; game (x, y) is world (x, 0, y) around the middle of the field.

const PX := 0.1
const MID := Vector2(640, 344)
const TOWER_K := 1.02      ## Footprint; towers also stand TALL times higher.
const TALL := 1.22
const HQ_K := 1.0
const ROAD_Y := -0.3
const YOU := Color("2f8bff")
const FOE := Color("ff4436")
const WILD := Color("b46cff")
const FOV := 26.0
const PITCH := 58.0

const TOWERS := ["gun", "cannon", "frost", "sniper"]
const FLYERS := ["swarm", "bat"]
## Game pixels walked per step cycle, so feet grip the ground.
const STRIDE := {"runner": 46.0, "swarm": 60.0, "knight": 36.0, "medic": 40.0, "brute": 19.0,
	"slime": 34.0, "wolf": 52.0, "beetle": 30.0, "bat": 60.0, "ogre": 40.0, "troll": 46.0}
const SCALE := {"runner": 1.32, "swarm": 1.15, "knight": 1.3, "medic": 1.28, "brute": 1.3,
	"slime": 1.08, "wolf": 1.25, "beetle": 1.25, "bat": 1.05, "ogre": 1.2, "troll": 1.25}
## How far (units) each type may stray from the road's middle.
const STRAY := {"runner": 0.9, "swarm": 1.1, "knight": 0.5, "medic": 0.7, "brute": 0.0,
	"slime": 0.7, "wolf": 0.9, "beetle": 0.6, "bat": 1.3, "ogre": 0.2, "troll": 0.0}
const BLOOD := {"slime": Color("9be23a"), "wolf": Color("8b4dff"), "beetle": Color("a06bff"),
	"bat": Color("c0356a"), "ogre": Color("7fa03a"), "troll": Color("7f5cff")}

var sim: Sim
var biome := {}
var fx: Fx3D
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var marks := {}          ## Muzzles and tops per model.
var batches := {}        ## Moving models: name -> Batch.
var bars: Batch
var still: Node3D        ## Everything belonging to the current map.
var gates := []          ## Curtain material per side.
var gate_pulse := [0.0, 0.0]
var grass: MultiMesh
var grass_at := PackedVector3Array()
var ghost: MeshInstance3D
var ghost_mat: ShaderMaterial
var mat_unit: ShaderMaterial
var mat_leaf: ShaderMaterial
var detail: Texture2D
var corpses := []
var clock := 0.0
var hqs := {}  ## Side id -> its headquarters.
var shake := 0.0
var high := true         ## Graphics quality.

## Camera: `safe` is the part of the screen (0..1) the field must fit in.
var safe := Rect2(0.0, 0.08, 1.0, 0.76)
var zoom := 1.0
var pan := Vector2.ZERO  ## World offset of the view while zoomed in.
var orbit := 0.0         ## Menu: slow drift, 0 off .. 1 on.
var _base := Transform3D()
var _dist := 150.0
var _fit_for := []

## What the player is pointing at: {type, pos, ok, blocked} or empty.
var preview := {}
var selected = null


static func to3(p: Vector2, y := 0.0) -> Vector3:
	return Vector3((p.x - MID.x) * PX, y, (p.y - MID.y) * PX)


static func to2(p: Vector3) -> Vector2:
	return Vector2(p.x / PX + MID.x, p.z / PX + MID.y)


static func facing(d: Vector2) -> float:
	return atan2(-d.y, d.x)


## Packs the per-instance state the model shader reads.
static func state(team: int, frost := 0.0, flash := 0.0) -> float:
	return team + 4.0 * roundf(clampf(frost, 0.0, 1.0) * 3.0) + clampf(flash, 0.0, 1.0) * 0.9


func _ready() -> void:
	detail = load("res://assets/tex/detail.png")
	marks = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/marks.json"))
	mat_unit = _model_mat("unit")
	mat_leaf = _model_mat("leaf")
	mat_leaf.set_shader_parameter("rim", Color(0.4, 0.45, 0.3))

	var we := WorldEnvironment.new()
	env = Environment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.4
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	add_child(cam)

	for type in TOWERS:
		for lv in [1, 2, 3]:
			_batch("%s_%d" % [type, lv])
	for type in Balance.TROOPS.keys() + Balance.MONSTERS.keys():
		_batch(type)
	var bm := ShaderMaterial.new()
	bm.shader = load("res://assets/shaders/bar.gdshader")
	bm.render_priority = 10
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	bars = Batch.new(q, bm, false, 32)
	add_child(bars)

	ghost = MeshInstance3D.new()
	ghost_mat = _model_mat("ghost")
	ghost.material_override = ghost_mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.visible = false
	add_child(ghost)
	fx = Fx3D.new()
	add_child(fx)
	fx.setup(detail)


func _model_mat(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/%s.gdshader" % shader)
	m.set_shader_parameter("detail", detail)
	return m


static func model(name: String) -> Mesh:
	return load("res://assets/models/%s.res" % name)


func _batch(name: String) -> void:
	batches[name] = Batch.new(model(name), mat_unit)
	add_child(batches[name])


func set_high(on: bool) -> void:
	high = on
	fx.quality = 1.0 if on else 0.45
	RenderingServer.directional_shadow_atlas_set_size(4096 if on else 2048, true)
	env.glow_enabled = on
	get_viewport().msaa_3d = Viewport.MSAA_4X if on else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 1.0 if on else 0.8
	if grass != null:
		grass.visible_instance_count = -1 if on else grass.instance_count / 4


# --- Building a map ---------------------------------------------------------------

func setup(p_sim: Sim) -> void:
	var same := sim != null and sim.map_index == p_sim.map_index
	sim = p_sim
	corpses.clear()
	fx.clear()
	selected = null
	preview = {}
	if same:
		_regrow()
		return
	if still != null:
		still.queue_free()
	still = Node3D.new()
	add_child(still)
	biome = Biomes.DATA[Biomes.name_for(sim.map_index)]
	_light()
	_land()
	_bases()
	_plants()
	_grass()
	set_high(high)


func _light() -> void:
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = biome.sky
	sm.sky_horizon_color = biome.horizon
	sm.ground_horizon_color = biome.horizon.darkened(0.25)
	sm.ground_bottom_color = biome.haze.darkened(0.6)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = biome.haze
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = biome.ambient
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.86
	env.adjustment_contrast = 1.04
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = biome.haze
	env.fog_density = 0.6
	env.fog_sky_affect = 0.0
	sun.light_color = biome.sun
	sun.light_energy = biome.sun_e
	sun.rotation_degrees = biome.sun_dir


func _land() -> void:
	var b := Biomes.name_for(sim.map_index)
	var i := sim.map_index
	var ctrl: Texture2D = load("res://assets/maps/map_%d.png" % i)
	var gm := ShaderMaterial.new()
	gm.shader = load("res://assets/shaders/ground.gdshader")
	for k in ["ground", "road", "rock"]:
		gm.set_shader_parameter(k + "_tex", load("res://assets/tex/%s_%s.png" % [b, k]))
	gm.set_shader_parameter("ctrl", ctrl)
	gm.set_shader_parameter("detail", detail)
	gm.set_shader_parameter("ground_tint", biome.ground)
	gm.set_shader_parameter("ground_rough", biome.rough)
	gm.set_shader_parameter("road_tint", Vector3(biome.road.r, biome.road.g, biome.road.b))
	gm.set_shader_parameter("bank_col", biome.bank)
	gm.set_shader_parameter("seam_glow", biome.seam)
	gm.set_shader_parameter("cloud", biome.cloud)
	var land := MeshInstance3D.new()
	land.mesh = load("res://assets/maps/map_%d.res" % i)
	land.material_override = gm
	still.add_child(land)

	var wm := ShaderMaterial.new()
	wm.shader = load("res://assets/shaders/water.gdshader")
	wm.set_shader_parameter("ctrl", ctrl)
	wm.set_shader_parameter("water_tex", load("res://assets/tex/water.png"))
	wm.set_shader_parameter("mode", biome.water)
	wm.set_shader_parameter("shallow", biome.shallow)
	wm.set_shader_parameter("deep", biome.deep)
	var plane := PlaneMesh.new()
	plane.size = Vector2(260, 60)
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.material_override = wm
	water.position.y = -0.55
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	still.add_child(water)


func _one(name: String, at: Transform3D, team: int, leafy := false, shadows := true) -> Batch:
	return _many(name, [at], team, leafy, shadows)


func _many(name: String, at: Array, team: int, leafy := false, shadows := true, tints := []) -> Batch:
	var b := Batch.new(model(name), mat_leaf if leafy else mat_unit, shadows, at.size())
	for i in at.size():
		b.put(at[i].basis, at[i].origin, tints[i] if not tints.is_empty() else Color.WHITE, Color(0, 0, 0, state(team)))
	b.flush()
	still.add_child(b)
	return b


func _bases() -> void:
	gates.clear()
	for s in sim.sides:
		var pts := s.lane.points
		var last := pts.size() - 1
		var into := (pts[last - 1] - pts[last]).normalized()
		hqs[s.id] = _one("hq", Transform3D(Basis(Vector3.UP, facing(into)).scaled(Vector3(HQ_K, HQ_K * TALL, HQ_K)), Vector3.ZERO), s.id)
		hqs[s.id].position = to3(pts[last])
		# The gate belongs to whoever sends troops through it.
		var out := (pts[1] - pts[0]).normalized()
		var gb := Basis(Vector3.UP, facing(out)).scaled(Vector3.ONE * 0.78)
		_one("gate", Transform3D(gb, to3(pts[0], ROAD_Y + 0.2)), 1 - s.id)
		var gm := ShaderMaterial.new()
		gm.shader = load("res://assets/shaders/gatefield.gdshader")
		gm.set_shader_parameter("detail", detail)
		gm.set_shader_parameter("col", FOE if s.id == 0 else YOU)
		var q := QuadMesh.new()
		q.size = Vector2(4.6, 4.4)
		var curtain := MeshInstance3D.new()
		curtain.mesh = q
		curtain.material_override = gm
		curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		curtain.transform = Transform3D(Basis(Vector3.UP, facing(out) + PI / 2.0), to3(pts[0], 2.0))
		still.add_child(curtain)
		gates.append(gm)
		# Lights along the road, on alternating sides.
		var posts := []
		var d := 70.0
		var n := 0
		while d < s.lane.length - 60.0:
			var a := s.lane.position_at(d)
			var dir := (s.lane.position_at(d + 2.0) - s.lane.position_at(d - 2.0)).normalized()
			var p := a + dir.orthogonal() * (25.5 if n % 2 == 0 else -25.5)
			if s.lane.distance_to(p) > 23.0:
				posts.append(Transform3D(Basis(Vector3.UP, facing(dir)).scaled(Vector3.ONE * 0.8), to3(p)))
			d += 62.0
			n += 1
		_many("beacon", posts, s.id)


## Trees and rocks that block building sit exactly where the rules say;
## more of them grow around the field, thicker towards the hills.
func _plants() -> void:
	var b := Biomes.name_for(sim.map_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + sim.map_index
	var sets := {}
	var add := func(kind: String, p: Vector3, k: float) -> void:
		if not sets.has(kind):
			sets[kind] = []
		sets[kind].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * k), p))
	for s in sim.sides:
		for d in s.decor:
			var kind: String = {"tree_big": "tree_a", "tree_small": "tree_b", "tree_round": "tree_b",
				"bush": "bush", "rock_a": "rock_a", "rock_b": "rock_b", "rock_c": "rock_a"}[d.kind]
			add.call(kind, to3(d.pos), {"tree_a": 1.0, "tree_b": 0.95, "bush": 1.35, "rock_a": 1.15, "rock_b": 1.2}[kind])
			# Undergrowth, inside the same blocked circle.
			for i in 2:
				var a := rng.randf() * TAU
				add.call("bush" if i == 0 else "rock_a", to3(d.pos + Vector2(cos(a), sin(a)) * d.radius * 0.8), rng.randf_range(0.35, 0.55))
	# Shape of the land outside, for planting height.
	var land: Mesh = load("res://assets/maps/map_%d.res" % sim.map_index)
	var hv: PackedVector3Array = land.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var spots := []
	for v in hv:
		if absf(v.x) > 65.5 or absf(v.z) > 31.8:
			if v.y > -0.12 and v.x > -112 and v.x < 112 and v.z > -78 and v.z < 46:
				spots.append(v)
	var placed: Array[Vector3] = []
	var tries := 0
	var want := 190
	while placed.size() < want and tries < 2600:
		tries += 1
		var v: Vector3 = spots[rng.randi() % spots.size()] + Vector3(rng.randf_range(-0.5, 0.5), -0.1, rng.randf_range(-0.5, 0.5))
		var near := v.z > 31.0
		var kind: String = biome.mix[rng.randi() % biome.mix.size()]
		if near and kind in ["pine", "tree_a", "rock_b"]:
			kind = "bush"  # Nothing tall between the camera and the field.
		var gap := 1.6 if kind in ["bush", "rock_a"] else 3.0
		# Clear of gates and headquarters.
		if sim.sides.any(func(s): return to3(s.lane.points[0]).distance_to(v) < 7.0 or to3(s.base_pos()).distance_to(v) < 8.0):
			continue
		if placed.any(func(o): return o.distance_squared_to(v) < gap * gap):
			continue
		placed.append(v)
		add.call(kind, v, rng.randf_range(0.8, 1.35))
	for kind in sets:
		_many("%s_%s" % [b, kind], sets[kind], 2, not kind.contains("rock") and not kind.contains("crystal") and b != "volcanic")


func _grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + sim.map_index
	var img: Image = (load("res://assets/maps/map_%d.png" % sim.map_index) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var xs := []
	var cols := PackedColorArray()
	var fl := []
	var fl_cols := []
	grass_at.clear()
	var want := int(12000 * biome.grass_n)
	for i in int(want * 1.6):
		var x := rng.randf_range(-92, 92)
		var z := rng.randf_range(-58, 42)
		var c := img.get_pixel(int((x + 130.0) * 4.0), int((z + 90.0) * 4.0))
		var road := (c.r - 0.5) * 16.0
		var river := (c.g - 0.5) * 16.0
		if road < 0.25 or river < 0.5 or rng.randf() > 0.35 + c.b * 0.9:
			continue
		if xs.size() >= want:
			break
		var near := clampf(minf(road, river) / 1.6, 0.35, 1.0)
		var k: float = rng.randf_range(0.7, 1.2) * near * biome.grass_h * lerpf(0.8, 1.15, c.b)
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.4, k * 1.2, 1.4)), Vector3(x, maxf(0.0, c.a * 20.0 - 2.0) - 0.05, z))
		if rng.randf() < 0.02 and not biome.flowers.is_empty():
			at.basis = at.basis.scaled(Vector3.ONE * 0.62)
			fl.append(at)
			fl_cols.append(biome.flowers[int(c.b * 7.0 + rng.randf()) % biome.flowers.size()])
			continue
		xs.append(at)
		grass_at.append(at.origin)
		var g: Color = biome.grass[rng.randi() % biome.grass.size()]
		cols.append(g.darkened(rng.randf() * 0.15 + (1.0 - c.b) * 0.15).lightened(0.05))
	var mat := _model_mat("grass")
	mat.set_shader_parameter("cloud", biome.cloud)
	grass = _field("grass", xs, cols, mat)
	if not fl.is_empty():
		_field("flower", fl, fl_cols, mat)


func _field(name: String, xs: Array, cols, mat: Material) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = model(name)
	m.instance_count = xs.size()
	for i in xs.size():
		m.set_instance_transform(i, xs[i])
		m.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("cut", {})
	still.add_child(mi)
	return m


var _cut := {}  ## Grass index -> its transform, while a tower stands on it.


func _mow(p: Vector3, r: float) -> void:
	for i in grass_at.size():
		if not _cut.has(i) and grass_at[i].distance_squared_to(p) < r * r:
			_cut[i] = grass.get_instance_transform(i)
			grass.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -9, 0)))


func _regrow() -> void:
	for i in _cut:
		if i < grass.instance_count:
			grass.set_instance_transform(i, _cut[i])
	_cut.clear()


# --- Camera -----------------------------------------------------------------------

## Finds the closest view that keeps the whole field inside `safe`.
func fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var key := [vp, safe]
	if key == _fit_for:
		return
	_fit_for = key
	var corners := []
	for x in [-63.0, 63.0]:
		for z in [-29.0, 29.5]:
			corners.append(Vector3(x, 0, z))
	corners.append(Vector3(55, 5, -24))
	var pitch := deg_to_rad(PITCH)
	var rot := Basis(Vector3.RIGHT, -pitch)
	var aspect := vp.x / vp.y
	var th := tan(deg_to_rad(FOV) / 2.0)
	var target := Vector3.ZERO
	var lo := 40.0
	var hi := 500.0
	for step in 26:
		var dist := (lo + hi) / 2.0
		var box := Rect2()
		# Centre the field in the safe box, then see if it fits.
		for it in 4:
			var o := target + rot.z * dist
			box = Rect2()
			var first := true
			for c in corners:
				var v: Vector3 = rot.inverse() * (c - o)
				var s := Vector2(v.x / (-v.z * th * aspect), -v.y / (-v.z * th)) * 0.5 + Vector2(0.5, 0.5)
				if first:
					box = Rect2(s, Vector2.ZERO)
					first = false
				else:
					box = box.expand(s)
			var off := box.get_center() - safe.get_center()
			target.x += off.x * dist * th * 2.0 * aspect
			target.z += off.y * dist * th * 2.0 / sin(pitch)
		if box.size.x <= safe.size.x and box.size.y <= safe.size.y:
			hi = dist
		else:
			lo = dist
	_dist = hi
	_base = Transform3D(rot, target)


func _aim_camera(delta: float) -> void:
	fit()
	var rot := _base.basis
	var target := _base.origin
	var dist := _dist / zoom
	if orbit > 0.0:
		# Behind the menu: low, close and drifting.
		var a := sin(clock * 0.05) * 0.35
		rot = Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -deg_to_rad(33.0))
		target = Vector3(sin(clock * 0.037) * 14.0 - 14.0, 0, 5.0 + cos(clock * 0.03) * 4.0)
		dist = 76.0
	else:
		# Never look past the edge of the field.
		var room := Vector2(64.0, 31.0) * (1.0 - 1.0 / zoom)
		pan = pan.clamp(-room, room)
		target += Vector3(pan.x, 0, pan.y)
	shake = maxf(0.0, shake - delta)
	var j := Vector3.ZERO
	if shake > 0.0:
		j = Vector3(sin(clock * 71.0), sin(clock * 83.0), 0) * shake * 1.6
	cam.transform = Transform3D(rot, target + rot.z * dist + rot * j)
	cam.near = maxf(2.0, dist - 75.0)
	cam.far = dist + 220.0
	sun.directional_shadow_max_distance = dist + 62.0
	env.fog_depth_begin = dist + 32.0
	env.fog_depth_end = dist + 150.0


## Game position under a screen point (on flat ground).
func pick(screen: Vector2) -> Vector2:
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	if d.y > -0.01:
		return Vector2(-10000, -10000)
	return to2(o - d * (o.y / d.y))


func on_screen(p: Vector2, y := 0.0) -> Vector2:
	return cam.unproject_position(to3(p, y))


## Zooms by `k` keeping the ground under `at` in place.
func zoom_at(at: Vector2, k: float) -> void:
	var before := pick(at)
	zoom = clampf(zoom * k, 1.0, 3.2)
	_aim_camera(0.0)
	var after := pick(at)
	pan += (before - after) * PX
	if zoom <= 1.001:
		pan = Vector2.ZERO
	_aim_camera(0.0)


func drag(from: Vector2, to: Vector2) -> void:
	if zoom > 1.001:
		pan += (pick(from) - pick(to)) * PX


func reset_view() -> void:
	zoom = 1.0
	pan = Vector2.ZERO


# --- Every frame --------------------------------------------------------------------

## `dt` is game time gone by (0 while paused), `delta` real time.
func frame(delta: float, dt: float) -> void:
	clock += delta
	_aim_camera(delta)
	fx.begin()
	for b in batches.values():
		b.begin()
	bars.begin()
	_read_effects()
	for s in sim.sides:
		_towers(s, dt)
		_units(s, dt)
	_corpses(dt)
	_pointer()
	if dt > 0.0:
		_air(dt)
		for s in sim.sides:
			_burning(s, dt)
	for i in 2:
		gate_pulse[i] = maxf(0.0, gate_pulse[i] - delta * 3.0)
		gates[i].set_shader_parameter("pulse", gate_pulse[i])
	for b in batches.values():
		b.flush()
	bars.flush()
	fx.update(dt)


func _team(id: int) -> Color:
	return YOU if id == 0 else FOE


func _towers(s: Side, dt: float) -> void:
	for t in s.towers:
		if not t.has("vis"):
			t.vis = {"yaw": -PI / 2.0 if s.id == 0 else PI / 2.0, "rec": 0.0, "born": 0.0, "spin": 0.0, "look": 0.0,
				"want": -PI / 2.0 if s.id == 0 else PI / 2.0, "lv": t.level, "up": 1.0, "rate": 0.0}
			_mow(to3(t.pos), 2.2)
		var v: Dictionary = t.vis
		if v.lv != t.level:
			v.lv = t.level
			v.up = 0.0
		v.born += dt
		v.up = minf(1.0, v.up + dt * 3.0)
		v.rec = maxf(0.0, v.rec - dt * (3.2 if t.type != "gun" else 9.0))
		v.look -= dt
		if v.look <= 0.0:
			v.look = 0.12
			var target = sim._pick_target(s, t.pos, Balance.tower_stats(t.type, t.level).range,
				t.type == "frost", "medic" if t.type == "sniper" else "")
			if target != null:
				v.want = facing(target.pos - t.pos)
				v.rate = 1.0
			else:
				v.rate = 0.0
				v.want += sin(clock * 0.4 + t.pos.x) * 0.02
		v.yaw = rotate_toward(v.yaw, v.want, dt * (9.0 if v.rate > 0.0 else 0.8))
		v.spin = fposmod(v.spin + dt * (3.0 if v.rec > 0.0 else 0.25), 1.0)
		# Rises out of the ground when built, swells when upgraded.
		var u := clampf(v.born / 0.35, 0.0, 1.0)
		var k: float = TOWER_K * (1.0 + 0.16 * sin(v.up * PI) * (1.0 - v.up * 0.3))
		var y := lerpf(-3.2, 0.0, 1.0 - pow(1.0 - u, 3.0)) + 0.35 * sin(u * PI)
		batches["%s_%d" % [t.type, t.level]].put(Basis.IDENTITY.scaled(Vector3(k, k * TALL, k)), to3(t.pos, y), Color.WHITE,
			Color(v.spin, v.yaw, v.rec, state(s.id, 0.0, (1.0 - v.up) * 0.8)))
		fx.mark(Fx3D.GLOW, to3(t.pos, 0.05), 3.1, Color(_team(s.id), 0.22), 1.0)


func muzzle_of(t: Dictionary) -> Vector3:
	var m: Array = marks["%s_%d" % [t.type, t.level]].muzzle
	var p := Vector3(m[0], m[1], m[2])
	if t.type == "gun":
		t.vis.side = -t.vis.get("side", 1.0)
		p.z *= t.vis.side
	return to3(t.pos) + p.rotated(Vector3.UP, t.vis.yaw) * Vector3(TOWER_K, TOWER_K * TALL, TOWER_K)


## Centre of a unit's body, for shots to hit.
func body_of(pos: Vector2, type := "") -> Vector3:
	return to3(pos, 2.2 if type in FLYERS else 1.3)


func _units(s: Side, dt: float) -> void:
	var sent := 1 - s.id
	for t in s.troops:
		if not t.has("vis"):
			t.vis = {"off": fx.rng.randf_range(-1.0, 1.0) * STRAY[t.type], "yaw": 0.0, "phase": fx.rng.randf(),
				"hp": 1.0, "dist": t.dist, "age": 0.0, "dust": 0.0}
			t.vis.yaw = facing(s.lane.position_at(6.0) - s.lane.position_at(0.0))
			gate_pulse[s.id] = 1.0
			fx.leave(Fx3D.GLOW, to3(t.pos), 2.0, 3.0, Color(WILD if t.wild else _team(sent), 0.8), 0.35, 1.0)
		var v: Dictionary = t.vis
		# Round the corners a little, and keep to one line of march.
		var a := s.lane.position_at(maxf(0.0, t.dist - 9.0))
		var b := s.lane.position_at(t.dist)
		var c := s.lane.position_at(t.dist + 9.0)
		var dir := (c - a).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var p: Vector2 = (a + b * 2.0 + c) / 4.0 + dir.orthogonal() * v.off / PX
		v.yaw = lerp_angle(v.yaw, facing(dir), 1.0 - exp(-dt * 9.0))
		v.phase = fposmod(v.phase + (t.dist - v.dist) / STRIDE[t.type], 1.0)
		v.dist = t.dist
		v.age += dt
		v.pos = p
		var frost := clampf(t.slow_time * 1.5, 0.0, 1.0) if t.slow_time > 0.0 else 0.0
		var team := 2 if t.wild else sent
		var k: float = SCALE[t.type] * clampf(v.age / 0.25, 0.05, 1.0)
		var o := to3(p, ROAD_Y)
		batches[t.type].put(Basis(Vector3.UP, v.yaw).scaled(Vector3.ONE * k), o, Color.WHITE,
			Color(v.phase, 0, 0, state(team, frost, 0.3 if t.flash > 0.0 else 0.0)))
		var size: float = Balance.unit(t.type).size * 0.1
		if not t.wild:
			fx.mark(Fx3D.RING, Vector3(o.x, ROAD_Y + 0.12, o.z), size * 1.55, Color(_team(sent), 0.75), 0.6, 0.05)
		if t.type in FLYERS:
			fx.mark(Fx3D.GLOW, Vector3(o.x, ROAD_Y + 0.1, o.z), size * 1.6, Color(0, 0, 0, 0.45))
		# Dust behind the heavy and the fast.
		v.dust -= dt
		if dt > 0.0 and v.dust <= 0.0 and t.type in ["brute", "ogre", "troll", "wolf", "runner"]:
			v.dust = fx.rng.randf_range(0.18, 0.4) / fx.quality
			fx.step_dust(Vector3(o.x - dir.x * size, ROAD_Y + 0.2, o.z - dir.y * size), biome.dust, size)
		# Health, once hurt.
		var f: float = clampf(t.hp / t.max_hp, 0.0, 1.0)
		v.hp = maxf(f, v.hp - dt * 0.7)
		if f < 0.999:
			var w := 1.7 + size * 0.9
			bars.put(Basis.IDENTITY, o + Vector3(0, marks[t.type].top[1] * SCALE[t.type] + 0.5, 0),
				WILD if t.wild else _team(sent).lightened(0.15), Color(f, w, 0.42, v.hp))


func _corpses(dt: float) -> void:
	for c in corpses:
		c.t += dt
		var u: float = c.t / 0.55
		if u >= 1.0:
			continue
		var fall := Basis(Vector3.UP, c.yaw) * Basis(Vector3(0, 0, 1), u * u * 1.5 * c.way)
		var k: float = SCALE[c.type] * (1.0 - u * u * 0.6)
		batches[c.type].put(fall.scaled(Vector3.ONE * k), c.pos + Vector3(0, -u * u * 0.9, 0), Color.WHITE,
			Color(c.phase, 0, 0, state(c.team, 0.0, 0.7 * (1.0 - u))))
	corpses = corpses.filter(func(c): return c.t < 0.55)


## Turns what happened in the rules into light and noise, once each.
func _read_effects() -> void:
	for e in sim.effects:
		if e.has("_v"):
			continue
		e._v = true
		match e.kind:
			"build":
				fx.build_up(to3(e.pos), _team(0 if e.pos.y > MID.y else 1))
			"upgrade":
				fx.level_up(to3(e.pos))
			"shot", "boom", "frost":
				_shot(e)
			"death":
				_died(e)
			"hit_base":
				var p := to3(e.pos, 1.6)
				fx.explosion(p + fx.ball(1.4), 1.9, Color("8a8f96"))
				fx.leave(Fx3D.RING, p, 2.0, 6.0, Color("ff5a4a", 0.8), 0.5, 1.0, 0.04)
				if e.pos.y > MID.y:
					shake = 0.35
			"heal":
				fx.heal(to3(e.pos, 0.0), e.radius * PX)


func _shot(e: Dictionary) -> void:
	var tower = null
	for s in sim.sides:
		for t in s.towers:
			if t.pos == e.from:
				tower = t
	if tower == null or not tower.has("vis"):
		return
	var v: Dictionary = tower.vis
	v.want = facing(e.pos - e.from)
	v.yaw = v.want
	v.rec = 1.0
	var from := muzzle_of(tower)
	var to := body_of(e.pos)
	var dir := (to - from).normalized()
	match tower.type:
		"gun":
			fx.muzzle(from, dir, Color("ffc861"), 0.95)
			fx.tracer(from, to, Color("ffd27a"), 0.14)
			fx.impact(to, Color("ffcf7a"))
		"cannon":
			fx.muzzle(from, dir, Color("ff9a3c"), 2.2)
			fx.smoke(from + dir * 0.8, 4, Color(0.55, 0.53, 0.5, 0.5), 0.7, 0.8, 0.8)
			fx.tracer(from, to3(e.pos, 0.4), Color("ffb35a"), 0.34)
			fx.delay(0.05, fx.explosion.bind(to3(e.pos, 0.1), e.radius * PX * 0.72, biome.dust))
		"frost":
			fx.part(Fx3D.STAR, from, Vector3.ZERO, Color("a5ecff"), 0.16, 3.4, 1.0, 1.0, 1.5)
			var b := fx.part(Fx3D.BEAM, (from + to) * 0.5, Vector3.ZERO, Color("6fdcff"), 0.2, 0.8, 0.1, 1.0, 1.4)
			b.axis = to - from
			fx.frost_burst(to3(e.pos, 0.0), e.radius * PX)
		"sniper":
			fx.muzzle(from, dir, Color("c08aff"), 1.8)
			fx.rail(from, to)


func _died(e: Dictionary) -> void:
	var v: Dictionary = e.get("vis", {})
	var p: Vector2 = v.get("pos", e.pos)
	var mon := Balance.is_monster(e.type)
	var at := to3(p, 2.3 if e.type in FLYERS else 1.0)
	corpses.append({"type": e.type, "pos": to3(p, ROAD_Y), "yaw": v.get("yaw", 0.0), "phase": v.get("phase", 0.0),
		"t": 0.0, "team": 2 if mon else 1 - e.side, "way": 1.0 if fx.rng.randf() < 0.5 else -1.0})
	var size: float = e.size * 0.13
	if mon:
		fx.splat(at, BLOOD[e.type], size)
	else:
		fx.wreck(at, _team(1 - e.side), size)


## Smoke and fire from a headquarters that has lost most of its lives.
func _burning(s: Side, dt: float) -> void:
	var hurt := clampf(1.0 - s.lives / 13.0, 0.0, 1.0)
	if hurt <= 0.0 or fx.rng.randf() > dt * 14.0 * hurt:
		return
	var p := to3(s.base_pos(), 2.6) + Vector3(fx.rng.randf_range(-1.6, 1.6), 0, fx.rng.randf_range(-1.6, 1.6))
	fx.smoke(p, 1, Color(0.09, 0.085, 0.085, 0.7), 1.2, 4.0, 1.8)
	if hurt > 0.45:
		fx.part(Fx3D.FLAME, p, Vector3(0, 2.4, 0), Color("ff7a22"), 0.5, 1.1, 0.4, 1.0, 1.6)


## Pollen, falling leaves, snow, blown sand or embers.
func _air(dt: float) -> void:
	var rate: float = {"pollen": 7.0, "leaves": 7.0, "snow": 42.0, "sand": 12.0, "embers": 16.0}[biome.air]
	if fx.rng.randf() > rate * dt * fx.quality:
		return
	var r := fx.rng
	var at := Vector3(r.randf_range(-75, 65), 0, r.randf_range(-38, 32))
	match biome.air:
		"pollen":
			fx.part(Fx3D.DOT, at + Vector3(0, r.randf_range(1, 6), 0), Vector3(1.6, r.randf_range(-0.1, 0.5), 0.5), Color("fff2b8", 0.6), 6.0, 0.2, 0.2, 1.0)
		"leaves":
			var p := fx.part(Fx3D.LEAF, at + Vector3(0, r.randf_range(5, 10), 0), Vector3(3.2, -1.3, 0.9), biome.flowers[r.randi() % 3], 6.0, 0.42, 0.42, 0.0)
			p.spin = r.randf_range(-3, 3)
		"snow":
			fx.part(Fx3D.DOT, at + Vector3(0, 12, 0), Vector3(1.8, r.randf_range(-3.0, -2.0), 0.6), Color(1, 1, 1, 0.85), 5.0, 0.26, 0.26, 0.1)
		"sand":
			var p := fx.part(Fx3D.SMOKE, at + Vector3(0, 0.6, 0), Vector3(9, 0.2, 2), Color(biome.dust, 0.12), 3.0, 2.5, 5.0, 0.0)
			p.rot = r.randf() * TAU
		"embers":
			fx.part(Fx3D.DOT, at + Vector3(0, r.randf_range(0, 2), 0), Vector3(1.2, r.randf_range(1.2, 2.8), 0.3), Color("ff7a2a"), 3.5, 0.2, 0.05, 1.0, 1.9)


## Build preview, range rings and the selected tower's marker.
func _pointer() -> void:
	ghost.visible = false
	# Snow and sand are bright: draw the marks as paint there, not as light.
	var pale: bool = biome.title in ["Frozen pass", "Red canyon"]
	var lit := 0.0 if pale else 0.5
	if selected != null:
		var spec := Balance.tower_stats(selected.type, selected.level)
		var at := to3(selected.pos, 0.1)
		fx.mark(Fx3D.RANGE, at, spec.range * PX, Color("1668c8" if pale else "8fd0ff", 0.9), lit, 0.007)
		if selected.level < Balance.MAX_LEVEL:
			var next := Balance.tower_stats(selected.type, selected.level + 1)
			fx.mark(Fx3D.RING, at, next.range * PX * 1.02, Color("0c8a4c" if pale else "7dffb0", 0.45), lit, 0.003)
		fx.mark(Fx3D.TICKS, at, 3.0, Color("ffffff", 0.95), lit)
	if preview.is_empty():
		return
	var p := to3(preview.pos, 0.1)
	if preview.blocked:
		fx.mark(Fx3D.BLOCKED, p, 2.0, Color("ff5146", 0.95), 0.3)
		return
	var col := Color("0c8a4c" if pale else "6dffb0") if preview.ok else Color("5c6876" if pale else "b9c4d0")
	fx.mark(Fx3D.RANGE, p, Balance.TOWERS[preview.type].range * PX, Color(col, 0.9), lit, 0.007)
	fx.mark(Fx3D.TICKS, p, 2.8, Color(col, 1.0), lit)
	ghost.mesh = model(preview.type + "_1")
	ghost.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(TOWER_K, TOWER_K * TALL, TOWER_K)), to3(preview.pos))
	ghost_mat.set_shader_parameter("opacity", 0.75 if preview.ok else 0.35)
	ghost.visible = true


## The losing headquarters goes up in a string of explosions and slumps.
func fall(s: Side) -> void:
	shake = 0.9
	for i in 10:
		var p := to3(s.base_pos(), 0.5) + Vector3(fx.rng.randf_range(-3.0, 3.0), fx.rng.randf_range(0, 4), fx.rng.randf_range(-3.0, 3.0))
		fx.delay(i * 0.14, fx.explosion.bind(p, fx.rng.randf_range(3.4, 5.5), Color("8a8f96")))
	var hq: Node3D = hqs[s.id]
	var tilted := hq.transform.rotated_local(Vector3.RIGHT, 0.22).rotated_local(Vector3.BACK, 0.16)
	tilted.origin.y -= 1.3
	var tw := hq.create_tween()
	tw.tween_property(hq, "transform", tilted, 0.9).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT).set_delay(0.5)

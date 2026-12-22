extends SceneTree
## Renders the interface's pictures from the game's own 3D: a portrait of
## every tower, troop and monster, and a view of each map.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 --audio-driver Dummy \
##        --resolution 960x540 -s res://tests/bake_icons.gd

const SIZE := 192
var frame := 0
var jobs := []
var holder: Node3D
var cam: Camera3D
var sub: SubViewport
var marks := {}
var view: View3D
var map := -1


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/ui")
	marks = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/marks.json"))
	for t in Balance.TOWERS:
		for lv in [1, 2, 3]:
			jobs.append([t if lv == 1 else "%s_%d" % [t, lv], "%s_%d" % [t, lv], 0])
	for t in Balance.TROOPS:
		jobs.append([t, t, 0])
	for t in Balance.MONSTERS:
		jobs.append([t, t, 2])
	sub = SubViewport.new()
	sub.size = Vector2i(SIZE, SIZE) * 2
	sub.transparent_bg = true
	sub.own_world_3d = true
	sub.msaa_3d = Viewport.MSAA_4X
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sub)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("8fb4dc")
	sm.sky_horizon_color = Color("e8eef6")
	sm.ground_horizon_color = Color("8a94a4")
	sm.ground_bottom_color = Color("39424e")
	sky.sky_material = sm
	e.sky = sky
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 5.0
	we.environment = e
	sub.add_child(we)
	for l in [[Vector3(-42, -35, 0), Color("fff0dc"), 1.7], [Vector3(-15, 150, 0), Color("8cc4ff"), 1.1]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		sub.add_child(d)
	cam = Camera3D.new()
	cam.fov = 24
	sub.add_child(cam)


func _process(_d: float) -> bool:
	frame += 1
	var i := frame / 3 - 2  # The first frames only warm up.
	var step := frame % 3
	if i < 0:
		return false
	if i < jobs.size():
		if step == 0:
			_pose(jobs[i])
		elif step == 2:
			var img := sub.get_texture().get_image()
			img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
			img.save_png("res://assets/ui/%s.png" % jobs[i][0])
		return false
	return _maps()


func _pose(job: Array) -> void:
	if holder != null:
		holder.queue_free()
	holder = Node3D.new()
	sub.add_child(holder)
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/unit.gdshader")
	m.set_shader_parameter("detail", load("res://assets/tex/detail.png"))
	m.set_shader_parameter("bump", 0.5)
	var b := Batch.new(View3D.model(job[1]), m, false, 1)
	var yaw := deg_to_rad(-52.0 if job[0] != "bat" else -78.0)
	b.begin()
	b.put(Basis(Vector3.UP, yaw), Vector3.ZERO, Color.WHITE, Color(0.12, 0.0, 0.0, View3D.state(job[2])))
	b.flush()
	holder.add_child(b)
	# Frame the whole model.
	var box := b.multimesh.mesh.get_aabb()
	var c := box.get_center()
	var r := box.size.length() / 2.0 * (0.9 if job[2] == 0 else 0.86)
	var at := c.rotated(Vector3.UP, yaw)
	var pitch := deg_to_rad(28.0 if job[0] != "bat" else 42.0)
	cam.look_at_from_position(at + Vector3(0, sin(pitch), cos(pitch)) * r / tan(deg_to_rad(12.0)), at)


## A slice of every map from the menu's camera height, with a battle on.
func _maps() -> bool:
	var f := frame - jobs.size() * 3 - 9
	if f < 0:
		return false
	var per := 14
	var n := f / per
	if n >= Maps.LIST.size():
		quit()
		return true
	if n != map:
		map = n
		if view == null:
			view = View3D.new()
			root.add_child(view)
		var sim := Sim.new(n)
		var a := AIPlayer.new(sim, sim.sides[0], 3)
		var b := AIPlayer.new(sim, sim.sides[1], 4)
		for i in 1500:
			a.update(0.1)
			b.update(0.1)
			sim.step(0.1)
			if sim.winner >= 0:
				break
		sim.effects.clear()
		view.setup(sim)
		view.set_high(true)
	view.orbit = 1.0
	view.clock = 12.0
	view.frame(0.04, 0.04)
	if f % per == per - 1:
		var img := root.get_texture().get_image()
		img.resize(480, 270, Image.INTERPOLATE_LANCZOS)
		img.save_jpg("res://assets/ui/map_%d.jpg" % n, 0.88)
	return false

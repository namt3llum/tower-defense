extends SceneTree
## Saves pictures of every screen on one map for visual review: menu,
## settings, build preview, mid game, upgrade panel, wave banner, pause and
## result. With MOVIE=1 it saves a frame sequence of a live battle instead.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 --audio-driver Dummy \
##        --fixed-fps 30 --resolution 1280x720 -s res://tests/shots.gd
## Env: OUT (folder, default /tmp/shots), MAP (index, default 0), ZOOM (movie).

var main
var bot: AIPlayer
var frame := 0
var out := "/tmp/shots"
var steps := []


func _initialize() -> void:
	if OS.get_environment("OUT") != "":
		out = OS.get_environment("OUT")
	DirAccess.make_dir_recursive_absolute(out)
	seed(7)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	steps = [
		["menu", func(): main._demo()],
		["settings", func(): main._on_settings("menu")],
		["preview", func(): _start(); main.hover = Vector2(470, 560); main.show_hover = true],
		["battle", func(): main.show_hover = false; _run(150.0)],
		["panel", func(): main._tap(main.me.towers[main.me.towers.size() / 2].pos)],
		["wave", func(): main.selected_tower = null; main.hud.show_wave(4)],
		["pause", func(): main._on_pause()],
		["result", func(): main._on_pause(); _run(2000.0); main.over_time = 3.0],
	]
	if OS.get_environment("MOVIE") == "1":
		steps = []


func _start() -> void:
	main.hints_done = true
	main._new_game("Hard")
	bot = AIPlayer.new(main.sim, main.me, 5)


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds and main.sim.winner < 0:
		bot.update(0.05)
		main.ai.update(0.05)
		main.sim.step(0.05)
		t += 0.05
	main.sim.effects.clear()
	main.sim.events.clear()


func _process(delta: float) -> bool:
	frame += 1
	if frame == 2 and OS.get_environment("MAP") != "":
		main.map_index = int(OS.get_environment("MAP"))
	if OS.get_environment("MOVIE") == "1":
		return _movie(delta)
	if frame < 3:
		return false
	var i := (frame - 3) / 14
	if i >= steps.size():
		quit()
		return true
	match (frame - 3) % 14:
		0: steps[i][1].call()
		13: root.get_texture().get_image().save_png("%s/%d_%s.png" % [out, i + 1, steps[i][0]])
	return false


func _movie(delta: float) -> bool:
	if frame == 3:
		_start()
		_run(155.0)
		if OS.get_environment("ZOOM") != "":
			main.view.zoom = float(OS.get_environment("ZOOM"))
	if frame > 3 and main.sim.winner < 0:
		bot.update(delta)
	if frame > 10:
		root.get_texture().get_image().save_jpg("%s/f_%04d.jpg" % [out, frame - 11], 0.92)
	return frame > 190

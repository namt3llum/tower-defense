extends SceneTree
## One mid-game screenshot per map (each map has its own biome), with a
## second of live play so particles and ambient life show.
## Run: xvfb-run -a godot --path . --audio-driver Dummy --resolution 1280x720 \
##        --fixed-fps 30 -s res://tests/biome_shots.gd
## Env: OUT (folder, default /tmp/biomes), MAPS (e.g. "0,2", default all),
## AT (sim seconds to play first, default 70).

var main
var bot: AIPlayer
var frame := 0
var out := "/tmp/biomes"
var maps := []
var at := 70.0
var start := -1


func _initialize() -> void:
	if OS.get_environment("OUT") != "":
		out = OS.get_environment("OUT")
	if OS.get_environment("AT") != "":
		at = float(OS.get_environment("AT"))
	var m := OS.get_environment("MAPS")
	maps = Array(m.split(",")).map(func(x): return int(x)) if m != "" else range(Maps.LIST.size())
	DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame < 4:
		return false
	if start < 0:
		if maps.is_empty():
			return true
		main.map_index = maps.pop_front()
		main.hints_done = true
		main._new_game("Normal")
		bot = AIPlayer.new(main.sim, main.me, 3)
		while main.sim.time < at and main.sim.winner < 0:
			bot.update(0.05)
			main.ai.update(0.05)
			main.sim.step(0.05)
		for e in main.sim.effects:
			e._v = true
		main.paused = false
		main._show_screen("")
		start = frame
	else:
		bot.update(1.0 / 30.0)
		if frame - start == 75:
			root.get_texture().get_image().save_png("%s/map%d_%s.png" % [out, main.map_index, main.biome_name])
			start = -1
	return false

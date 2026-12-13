extends SceneTree
## Records frame sequences of the animations for review (turned into GIFs
## by hand, e.g. with ffmpeg). Run with a fixed frame rate:
##   xvfb-run -a godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --fixed-fps 30 -s res://tests/anim_shots.gd
## Env: OUT (folder, default /tmp/anim), MODE:
##   battle  a real game near a wave (towers tracking, firing, deaths)
##   lineup  one of every troop and monster walking our lane, no towers,
##           then each one dies in turn (death animations)
## FRAMES: how many frames to save (default 150).

var main
var bot: AIPlayer
var frame := 0
var out := "/tmp/anim"
var mode := "battle"
var frames := 150
var start := 0


func _initialize() -> void:
	if OS.get_environment("OUT") != "":
		out = OS.get_environment("OUT")
	if OS.get_environment("MODE") != "":
		mode = OS.get_environment("MODE")
	if OS.get_environment("FRAMES") != "":
		frames = int(OS.get_environment("FRAMES"))
	DirAccess.make_dir_recursive_absolute(out)
	seed(11)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 5:
		main.map_index = int(OS.get_environment("MAP")) if OS.get_environment("MAP") != "" else 0
		main.hints_done = true
		main._new_game("Normal")
		bot = AIPlayer.new(main.sim, main.me, 3)
		if mode == "battle":
			# Play to just before wave 5 (the first Ogre), then watch.
			var target := Balance.WAVE_FIRST + Balance.WAVE_INTERVAL * 3.0 - 1.5
			while main.sim.time < target and main.sim.winner < 0:
				bot.update(0.05)
				main.ai.update(0.05)
				main.sim.step(0.05)
		else:
			_lineup()
		main.sim.events.clear()
		for e in main.sim.effects:
			e._v = true  # Already played out: no particles for them.
		main.paused = false
		main._show_screen("")
		start = frame + 3
	if start > 0 and frame >= start:
		if mode == "battle":
			bot.update(1.0 / 30.0)
		else:
			_lineup_deaths(frame - start)
		var n := frame - start
		root.get_texture().get_image().save_png("%s/f_%04d.png" % [out, n])
		if n + 1 >= frames:
			return true
	return false


## One of each unit on our lane, spread along it, and nothing to stop
## them. Waves and the computer stay out of it.
func _lineup() -> void:
	var sim: Sim = main.sim
	sim.waves_enabled = false
	main.ai.think_interval = 9999.0
	var lane: Side = sim.sides[0]
	var types := ["runner", "knight", "medic", "brute", "swarm", "slime", "wolf", "beetle", "bat", "ogre", "troll"]
	# Slowest at the back, so nobody catches up while we watch.
	types.sort_custom(func(a, b): return Balance.unit(a).speed < Balance.unit(b).speed)
	var d := 30.0
	for type in types:
		var spec := Balance.unit(type)
		var u: Dictionary = sim._new_unit(lane, {"type": type, "hp": spec.hp * 50.0})
		u.dist = d
		u.pos = lane.lane.position_at(d)
		lane.troops.append(u)
		d += 62.0


## Every unit dies in turn, one every 8 frames, after a second of walking.
func _lineup_deaths(n: int) -> void:
	var lane: Side = main.sim.sides[0]
	if n >= 45 and (n - 45) % 8 == 0 and not lane.troops.is_empty():
		lane.troops[0].hp = 0.0

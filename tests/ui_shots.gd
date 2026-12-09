extends SceneTree
## Saves a full set of UI screenshots for visual review: menu, first-game
## hint, build preview, mid game, upgrade panel, late game, pause, win, loss.
## Run: xvfb-run -a godot --path . --audio-driver Dummy --resolution 1280x720 \
##        -s res://tests/ui_shots.gd
## Env: OUT (folder, default /tmp/shots), MAP (index, default 0), TAG (file prefix).

var main
var bot: AIPlayer
var frame := 0
var out := "/tmp/shots"
var tag := ""
var bot_for = null


func _initialize() -> void:
	if OS.get_environment("OUT") != "":
		out = OS.get_environment("OUT")
	tag = OS.get_environment("TAG")
	DirAccess.make_dir_recursive_absolute(out)
	seed(7)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds and main.sim.winner < 0:
		bot.update(0.05)
		main.ai.update(0.05)
		main.sim.step(0.05)
		t += 0.05


func _process(delta: float) -> bool:
	frame += 1
	match frame:
		6:
			_shot("01_menu")
		7:
			main.map_index = int(OS.get_environment("MAP")) if OS.get_environment("MAP") != "" else 0
			main.hints_done = false
			main._new_game("Normal")
			bot = AIPlayer.new(main.sim, main.me, 3)
			bot_for = main.sim
		12:
			_shot("02_hint")
		13:
			_run(40.0)
			main.hover = Vector2(470, 500)
			main.show_hover = true
		20:
			_shot("03_midgame")
		21:
			_run(25.0)
			if not main.me.towers.is_empty():
				main.selected_tower = main.me.towers[0]
				main.show_hover = false
		26:
			_shot("04_upgrade_panel")
			main.selected_tower = null
		27:
			_run(35.0)
		32:
			_shot("05_lategame")
			main._on_pause()
		36:
			_shot("06_paused")
			main._on_pause()
		37:
			_run(400.0)
			main.over_time = 3.0  # Skip the count-up so the shot shows final numbers.
		42:
			_shot("07_gameover_" + ("win" if main.sim.winner == 0 else "loss"))
			# Force the other outcome for a second game-over shot.
			# Second game where we only build towers early, so the computer wins.
			main._new_game("Hard")
			main.floaters.clear()
			var t := 0.0
			while main.sim.winner < 0 and t < 900.0:
				if t < 30.0:
					if bot_for != main.sim:
						bot = AIPlayer.new(main.sim, main.me, 3)
						bot_for = main.sim
					bot.update(0.05)
				main.ai.update(0.05)
				main.sim.step(0.05)
				t += 0.05
			main.over_time = 3.0
		47:
			_shot("08_gameover_loss")
			return true
	return false


func _shot(name: String) -> void:
	var path := "%s/%s%s.png" % [out, tag, name]
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

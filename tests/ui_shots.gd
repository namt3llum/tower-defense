extends SceneTree
## Saves a full set of UI screenshots for visual review: menu, first-game
## hint, build preview, mid game, upgrade panel, late game, pause, then a
## win and a loss (always both: see _play_out).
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
	# The tablet set stands for a touch device (no keyboard hints).
	if tag.begins_with("tablet"):
		main.set_touch_input(true)


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds and main.sim.winner < 0:
		bot.update(0.05)
		main.ai.update(0.05)
		main.sim.step(0.05)
		t += 0.05


func _process(delta: float) -> bool:
	frame += 1
	# (The X server's pointer may count as a mouse: keep the tablet on touch.)
	if tag.begins_with("tablet") and not main.touch_input:
		main.set_touch_input(true)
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
			if main.sim.winner != 0:
				# The natural game didn't end in our win: replay until it does.
				_play_out(true)
			main.over_time = 3.0  # Skip the count-up so the shot shows final numbers.
		42:
			_shot("07_gameover_win")
			# Then the other outcome, for the second game-over shot.
			_play_out(false)
			main.over_time = 3.0
		47:
			_shot("08_gameover_loss")
			return true
	return false


## A fresh game played out to the wanted result, the same every run. For a
## win our bot plays and the computer sits out the first minute; for a loss
## our bot stops after 90 seconds and the computer (Hard) plays on. If the game is
## still running after 15 minutes the losing base falls, so the shot is
## always made.
func _play_out(win: bool) -> void:
	main._new_game("Normal" if win else "Hard")
	main.floaters.clear()
	bot = AIPlayer.new(main.sim, main.me, 3)
	bot_for = main.sim
	var t := 0.0
	while main.sim.winner < 0 and t < 900.0:
		if win or t < 90.0:
			bot.update(0.05)
		if not win or t > 60.0:
			main.ai.update(0.05)
		main.sim.step(0.05)
		t += 0.05
	if main.sim.winner < 0:
		(main.foe if win else main.me).lives = 0
		main.sim.step(0.05)


func _shot(name: String) -> void:
	var path := "%s/%s%s.png" % [out, tag, name]
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

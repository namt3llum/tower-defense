extends SceneTree
## Renders the real game for a quick visual check (needs a display, e.g.
## xvfb-run). Plays the human side with the AI and saves PNGs to /tmp.
## Run: xvfb-run godot --path . -s res://tests/screenshot.gd

var main
var bot: AIPlayer
var frame := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 5:
		_shot("start")
		main.map_index = int(OS.get_environment("MAP")) if OS.get_environment("MAP") != "" else 0
		main.hints_done = false
		main._new_game("Normal")
		bot = AIPlayer.new(main.sim, main.me, 3)
	elif frame < 9:
		if frame == 8:
			_shot("hint")
	elif frame > 8 and main.sim.winner < 0:
		for i in 20:
			bot.update(0.05)
			main.ai.update(0.05)
			main.sim.step(0.05)
		main.hover = Vector2(470, 500)
		main.show_hover = true
		if frame == 60:
			_shot("mid")
		if frame == 80 and not main.me.towers.is_empty():
			main.selected_tower = main.me.towers[0]
			main.show_hover = false
		if frame == 82:
			_shot("panel")
			main.selected_tower = null
			main.show_hover = true
		if frame == 110:
			_shot("late")
	elif frame > 8:
		if frame % 1 == 0 and not has_meta("end"):
			set_meta("end", frame)
		if frame == int(get_meta("end")) + 3:
			_shot("end")
			return true
	return false


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shot_%s.png" % name)
	print("saved ", name, " t=", main.sim.time if main.sim else 0)

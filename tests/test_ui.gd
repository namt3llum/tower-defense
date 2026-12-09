extends SceneTree
## Headless checks for input handling in the real game scene.
## Run: godot --headless --path . -s res://tests/test_ui.gd

var failures := 0
var main
var frame := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame < 3:
		return false
	main._new_game("Normal")
	var me: Side = main.me
	me.gold = 1000
	var spot := Vector2(560, 500)

	# Mouse: one click builds.
	main._tap(spot, false)
	check(me.towers.size() == 1, "mouse click builds at once")

	# Touch: first tap previews, second tap on the same spot builds.
	var spot2 := Vector2(560, 610)
	check(main.sim.is_valid_spot(me, spot2), "second test spot is valid")
	main._tap(spot2, true)
	check(me.towers.size() == 1, "first touch only previews")
	check(main.pending_spot == spot2, "preview remembered")
	main._tap(spot2 + Vector2(6, 4), true)
	check(me.towers.size() == 2, "second touch builds")
	check(me.towers[1].pos == spot2, "builds where the preview was")

	# Touch elsewhere moves the preview instead of building.
	main._tap(Vector2(700, 500), true)
	main._tap(Vector2(900, 500), true)
	check(me.towers.size() == 2, "moving the preview doesn't build")

	# Tapping a tower opens the panel; upgrade and sell work.
	main.pending_spot = null
	main._tap(spot, true)
	check(main.selected_tower == me.towers[0], "tap selects tower")
	main._on_upgrade()
	check(me.towers[0].level == 2, "upgrade from panel")
	main._on_sell()
	check(me.towers.size() == 1, "sell from panel")

	# Keyboard: summon and tower pick.
	var sent := me.troops_sent
	var ev := InputEventKey.new()
	ev.keycode = KEY_Q
	ev.pressed = true
	main._shortcut(ev)
	check(me.troops_sent == sent + 1, "Q summons")
	ev.keycode = KEY_3
	main._shortcut(ev)
	check(main.build_type == "frost", "3 picks frost")

	# Pause screen opens and closes; Enter resumes too.
	main._on_pause()
	check(main.paused and main.screen == "pause", "pause opens the pause screen")
	main._on_pause()
	check(not main.paused and main.screen == "", "pause again resumes")
	main._on_pause()
	ev.keycode = KEY_ENTER
	main._shortcut(ev)
	check(not main.paused and main.screen == "", "Enter resumes from pause")

	# Gold drops close together merge into one floating label.
	main.floaters.clear()
	main._on_drop(10)
	main._on_drop(12)
	var hud_floats: Array = main.floaters.filter(func(f): return f.hud)
	check(hud_floats.size() == 1 and hud_floats[0].amount == 22, "close drops merge")

	# Every tray button sits inside the world rect and is touch sized.
	for b in main.tower_buttons.values() + main.troop_buttons.values():
		check(b.size.y >= 56.0, "tray buttons are at least 56px tall")
		check(Rect2(Vector2.ZERO, Sim.WORLD).encloses(Rect2(b.position, b.size)), "tray button inside world")

	print("ui tests done, failures: ", failures)
	quit(1 if failures > 0 else 0)
	return true

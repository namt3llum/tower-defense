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

	# The "+N" gold label shows the drop that just landed (one label, never
	# a running total), and only once the coins have arrived.
	main.floaters.clear()
	main._on_drop(10)
	main._on_drop(12)
	var hud_floats: Array = main.floaters.filter(func(f): return f.hud)
	check(hud_floats.size() == 1 and hud_floats[0].amount == 12, "gold label shows the last drop")
	check(hud_floats[0].wait > 0.0, "gold label waits for the coins")
	main._juice(5.0)
	check(main.floaters.is_empty() or main.floaters.all(func(f): return f.wait > 0.0 or f.ttl > 0.0),
		"floaters expire")
	main._juice(5.0)
	check(main.floaters.is_empty() and main.coins.is_empty(), "nothing lingers after a drop")

	# Hints are hidden while the upgrade panel is open.
	main.hints_done = false
	main.hint_step = 0
	main.hint_seen_step = 0
	main.hint_age = 1.0
	main.paused = false
	check(main._hint_alpha() > 0.0, "hint shows")
	main.selected_tower = me.towers[0]
	check(main._hint_alpha() == 0.0, "hint hidden while the upgrade panel is open")
	main.selected_tower = null

	# Layout at phone/desktop 16:9, a 1024x768 tablet (logical 1280x960 at
	# 0.8 scale) and a 1600x720 wide screen.
	var cases := [[Vector2(1280, 720), 1.0, "16:9"], [Vector2(1280, 960), 0.8, "tablet"],
		[Vector2(1600, 720), 1.0, "wide"]]
	for c in cases:
		var vp: Vector2 = c[0]
		var s: float = c[1]
		main._layout_for(vp, s)
		var k: float = main.ui_k
		var ui := Rect2(Vector2.ZERO, main.ui_size)
		var rects: Array[Rect2] = []
		for b in main.tower_buttons.values() + main.troop_buttons.values() + [main.btn_speed, main.btn_pause]:
			var r := Rect2(b.position, b.size)
			check(b.size.y * k * s >= 56.0, "%s: tray buttons at least 56px tall on screen" % c[2])
			check(ui.encloses(r), "%s: tray button inside the screen" % c[2])
			for o in rects:
				check(not o.intersects(r), "%s: tray buttons don't overlap" % c[2])
			rects.append(r)
		if main.two_rows:
			# The two-row tray uses most of the width, no wide empty sides.
			check(main.tray_groups[1].size.x >= main.ui_size.x * 0.75,
				"%s: two-row tray spans most of the width" % c[2])
		# Text keeps at least its design size in physical pixels.
		check(k * s >= 0.99, "%s: UI text not shrunk (k*s = %.2f)" % [c[2], k * s])
		# The playing field sits between the HUD band and the tray.
		var field_top: float = main.base_offset.y + main.FIELD_TOP
		var field_bottom: float = main.base_offset.y + main.FIELD_BOTTOM
		check(field_top >= main.HUD_H * k - 0.5, "%s: HUD clear of the field" % c[2])
		check(field_bottom <= vp.y - main.TRAY1_H * k + 0.5 or main.two_rows,
			"%s: tray clear of the field" % c[2])
		if main.two_rows:
			check(field_bottom <= main._tray_top() * k + 0.5, "%s: two-row tray clear of the field" % c[2])
		# The tray has its own band and the field never runs under it.
		var band: Rect2 = main._tray_band()
		var field: Rect2 = main._field_ui()
		check(not band.intersects(field), "%s: tray band doesn't overlap the field" % c[2])
		for g in main.tray_groups:
			check(band.encloses(g), "%s: tray groups sit in the band" % c[2])
		# Hints sit on the river, clear of both lanes on every map.
		var pill: Rect2 = main._pill_rect(400.0)
		var w_top: float = pill.position.y * k - main.base_offset.y
		var w_bot: float = pill.end.y * k - main.base_offset.y
		for m in Maps.LIST:
			var lo := 0.0
			for p in m.points:
				lo = maxf(lo, p.y)
			var edge: float = Balance.PATH_WIDTH / 2.0 + 3.0
			check(w_top >= lo + edge - 0.5 and w_bot <= 688.0 - lo - edge + 0.5,
				"%s: hint pill clear of the lanes on %s" % [c[2], m.name])
		# A touch at a world point builds right there (two taps).
		var wspot := Vector2(880, 520) if c[2] == "16:9" else (Vector2(760, 470) if c[2] == "tablet" else Vector2(900, 470))
		check(main.sim.is_valid_spot(me, wspot), "%s: test spot is valid" % c[2])
		main.pending_spot = null
		main.selected_tower = null
		var n: int = me.towers.size()
		for i in 2:
			var tap := InputEventScreenTouch.new()
			tap.pressed = true
			tap.device = 0
			tap.position = wspot + main.base_offset  # Logical screen point.
			main._unhandled_input(tap)
		check(me.towers.size() == n + 1 and me.towers[-1].pos.distance_to(wspot) < 0.01,
			"%s: a tap at a world point builds there" % c[2])
		print(c[2], " k=", k, " ui=", main.ui_size, " two_rows=", main.two_rows, " offset=", main.base_offset)
	# On wide screens the tray groups go to the corners.
	check(main.tray_groups[0].position.x <= 10.0 and main.tray_groups[2].end.x >= main.ui_size.x - 10.0,
		"wide: tray groups spread to the screen edges")
	main._layout()

	print("ui tests done, failures: ", failures)
	quit(1 if failures > 0 else 0)
	return true

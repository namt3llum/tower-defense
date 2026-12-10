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

	_check_pad_layout()

	print("ui tests done, failures: ", failures)
	quit(1 if failures > 0 else 0)
	return true


## A tight cluster of towers packed round each bend of the road, on every
## map: the drawn pads (see main._pad_layout) never overlap each other or
## the road's dirt, and stay within PAD_SHIFT of their towers.
## Two clusters: one row of towers at the closest legal spacing hugging
## the road round every bend (strict: a 2 px gap, all clear of the road),
## and a pocket packed solid (no pad over another, rings at most resting
## on the road's dark edge, under 2 px onto the dirt).
func _check_pad_layout() -> void:
	_check_pads(true)
	_check_pads(false)
	# A lone tower out on the lawn is drawn whole, where it stands.
	main.sim = Sim.new(0)
	var me: Side = main.sim.sides[0]
	me.gold = 1000
	for x in range(100, 1200, 20):
		var p := Vector2(x, 500)
		if me.towers.is_empty() and me.lane.distance_to(p) > 90.0 and main.sim.is_valid_spot(me, p):
			main.sim.build(me, "gun", p)
	check(me.towers.size() == 1, "pads: a lone lawn tower was built")
	var f: Dictionary = main._pad_fit(me.towers[0])
	check(f.k == 1.0 and f.c == me.towers[0].pos, "pads: a lone lawn tower is drawn whole where it stands")


func _check_pads(row: bool) -> void:
	var tag := "row" if row else "packed"
	var road_ok := 0.0 if row else -2.0
	for m in Maps.LIST.size():
		main.sim = Sim.new(m)
		main.clip_pads = true
		var me: Side = main.sim.sides[0]
		me.gold = 1000000
		var pts := me.lane.points
		for b in range(1, pts.size() - 1):
			var spots := []
			for x in range(-110, 111, 3):
				for y in range(-110, 111, 3):
					spots.append(pts[b] + Vector2(x, y))
			spots.sort_custom(func(a, c): return a.distance_to(pts[b]) < c.distance_to(pts[b]))
			for p in spots:
				if row and me.lane.distance_to(p) > Balance.PATH_WIDTH / 2.0 + Balance.TOWER_RADIUS + 4.0:
					continue
				if main.sim.is_valid_spot(me, p):
					main.sim.build(me, "gun", p)
		var fits: Array = main._pad_layout()
		var n: int = me.towers.size()
		check(n >= 6, "%s map %d: a tight cluster was built (%d towers)" % [tag, m, n])
		var short := 0
		var worst_pair := INF
		var worst_road := INF
		var min_k := 1.0
		var hist := {}
		for i in n:
			var a: Dictionary = fits[i]
			var t: Dictionary = main._pad_towers[i]
			check(a.c.distance_to(t.pos) <= main.PAD_SHIFT + 0.01, "%s map %d: pad within PAD_SHIFT" % [tag, m])
			min_k = minf(min_k, a.k)
			if OS.has_environment("PADDBG"):
				hist[int(a.k * 20.0)] = hist.get(int(a.k * 20.0), 0) + 1
			# Off the road's dirt (2 px inside its dark edge). A tower in the
			# square pocket off an outer bend (the sim measures round
			# corners) may rest on the edge, but never deeper than it stands.
			var road: float = main._road_gap(a.c) + 2.0 - main._pad_r(a.k)
			var pocket: float = main._road_gap(t.pos) - (Balance.TOWER_RADIUS - 3.0)
			if pocket < -0.5:
				road -= pocket
			worst_road = minf(worst_road, road)
			if road < 0.0 and OS.has_environment("PADDBG"):
				print("  road %.2f at %s pad %s k %.2f" % [road, t.pos, a.c, a.k])
			for j in range(i + 1, n):
				var b: Dictionary = fits[j]
				var gap: float = a.c.distance_to(b.c) - main._pad_r(a.k) - main._pad_r(b.k)
				worst_pair = minf(worst_pair, gap)
				# Towers far enough apart for two PAD_MIN pads and the gap
				# always keep that gap.
				if t.pos.distance_to(main._pad_towers[j].pos) >= main._pad_r(main.PAD_MIN) * 2.0 + main.PAD_GAP \
						and gap < main.PAD_GAP - 0.05:
					short += 1
		check(min_k >= main.PAD_JAM - 0.001, "%s map %d: no pad below PAD_JAM (%.2f)" % [tag, m, min_k])
		check(worst_pair >= 0.0, "%s map %d: no two drawn pads overlap (worst gap %.2f)" % [tag, m, worst_pair])
		check(short == 0, "%s map %d: pads with room keep a %.0f px gap (%d short)" % [tag, m, main.PAD_GAP, short])
		check(worst_road >= road_ok, "%s map %d: no drawn pad reaches the road's dirt (worst %.2f)" % [tag, m, worst_road])
		if OS.has_environment("PADDBG"):
			print(hist)
		print("pads %s map %d: %d towers, min k %.2f, worst pair gap %.2f, worst road clearance %.2f" % [tag, m, n, min_k, worst_pair, worst_road])

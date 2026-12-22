extends SceneTree
## Headless checks for input, the interface and the 3D view in the real game.
## Run: godot --headless --path . -s res://tests/test_ui.gd

const HEAD := ["16:9", "tablet", "wide", "small phone"]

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
	main.hints_done = false
	check(main.screen == "menu" and main.demo_ai != null, "starts on the menu with a demo battle")
	check(main.hud.pages.menu.visible and not main.hud.play.visible, "the menu covers the game controls")
	main._new_game("Normal")
	main.set_process(false)
	main.view.orbit = 0.0
	_taps()
	_keys_and_screens()
	_messages()
	_layouts()
	_fingers()
	_every_map()
	print("ui tests done, failures: ", failures)
	quit(1 if failures > 0 else 0)
	return true


func _taps() -> void:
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
	check(main._preview().ok and main._preview().pos == spot2, "the view is told to show the preview")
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
	main.hud.refresh()
	check(main.hud.panel.visible, "the panel opens")
	main._on_upgrade()
	check(me.towers[0].level == 2, "upgrade from panel")
	main._on_sell()
	check(me.towers.size() == 1, "sell from panel")
	main.hud.refresh()
	check(not main.hud.panel.visible, "the panel closes after a sale")

	# The road and the computer's half are refused with a reason.
	var n := me.towers.size()
	main._tap(me.lane.points[1], false)
	check(me.towers.size() == n and main.toast.contains("path"), "building on the path is refused")
	main._tap(Vector2(640, 200), false)
	check(me.towers.size() == n and main.toast.contains("your side"), "building on their half is refused")


func _keys_and_screens() -> void:
	var me: Side = main.me
	var sent := me.troops_sent
	_key(KEY_Q)
	check(me.troops_sent == sent + 1, "Q summons")
	_key(KEY_3)
	check(main.build_type == "frost", "3 picks frost")
	_key(KEY_F)
	check(main.speed == 2, "F speeds up")
	_key(KEY_F)

	main._on_pause()
	check(main.paused and main.screen == "pause", "pause opens the pause screen")
	sent = me.troops_sent
	_key(KEY_Q)
	check(me.troops_sent == sent, "no summoning while paused")
	main._on_settings("pause")
	check(main.hud.pages.settings.visible and not main.hud.pages.pause.visible, "settings replace the pause screen")
	_key(KEY_ESCAPE)
	check(main.screen == "pause", "Esc goes back from settings")
	_key(KEY_ENTER)
	check(not main.paused and main.screen == "", "Enter resumes from pause")

	for q in [false, true]:
		main.view.set_high(q)
		main.view.frame(0.016, 0.016)


func _messages() -> void:
	# The gold label shows the drop that just landed: one label, no total.
	main.hud.clear()
	main.hud.on_drop(10)
	main.hud.on_drop(12)
	check(main.hud.gains.size() == 1 and main.hud.gains[0].text == "+12", "gold label shows the last drop")
	main.hud.update(5.0)
	check(main.hud.gains.is_empty() and main.hud.coins.is_empty(), "nothing lingers after a drop")

	# Hints wait while anything else needs the player's eyes.
	main.hints_done = false
	main.hint_step = 0
	main.hint_seen_step = 0
	main.hint_age = 1.0
	main.toast_time = 0.0
	main.pending_spot = null
	check(main._hint_alpha() > 0.0, "hint shows")
	main.selected_tower = main.me.towers[0]
	check(main._hint_alpha() == 0.0, "hint hidden while the upgrade panel is open")
	main.selected_tower = null
	main.hints_done = true


## Cards fit, don't overlap, stay thumb-sized and leave the field in view.
func _layouts() -> void:
	var cases := [[Vector2(1280, 720), 1.0], [Vector2(1280, 960), 0.8], [Vector2(1600, 720), 1.0], [Vector2(1560, 720), 0.55]]
	for i in cases.size():
		var vp: Vector2 = cases[i][0]
		var phys: float = cases[i][1]
		var tag: String = HEAD[i]
		root.size = Vector2i(vp)
		main._layout_for(vp, phys)
		var hud = main.hud
		var all := Rect2(Vector2.ZERO, hud.size)
		var seen: Array[Rect2] = []
		for b in hud.tower_cards.values() + hud.troop_cards.values() + [hud.btn_speed, hud.btn_menu]:
			var r := Rect2(b.position, b.size)
			check(all.encloses(r), "%s: button inside the screen (%s in %s)" % [tag, r, all])
			check(r.size.x * hud.k * phys >= 44.0 and r.size.y * hud.k * phys >= 24.0, "%s: button big enough to touch" % tag)
			for o in seen:
				check(not o.intersects(r), "%s: buttons don't overlap" % tag)
			seen.append(r)
		seen.clear()
		for b in hud.map_cards + hud.diff_buttons.values() + [hud._menu_play, hud._menu_settings]:
			var r := Rect2(b.position, b.size)
			check(all.encloses(r), "%s: menu button inside the screen" % tag)
			for o in seen:
				check(not o.intersects(r), "%s: menu buttons don't overlap" % tag)
			seen.append(r)
		main.view.reset_view()
		main.view.frame(0.016, 0.0)
		var area: Rect2 = hud.field_area()
		area = Rect2(area.position * vp, area.size * vp).grow(14.0)
		for s in main.sim.sides:
			for p in [s.field.position, s.field.end, s.base_pos()]:
				var at: Vector2 = main.view.on_screen(p)
				check(area.has_point(at), "%s: the field is in view (%s at %s, area %s)" % [tag, p, at, area])
		# Every point on screen maps back to the same game spot.
		for p in [Vector2(200, 420), Vector2(640, 600), Vector2(1100, 480)]:
			check(main.view.pick(main.view.on_screen(p)).distance_to(p) < 1.0, "%s: picking matches drawing" % tag)


## Real touch events: tap, zoom with two fingers, drag, then tap again.
func _fingers() -> void:
	var me: Side = main.me
	me.gold = 100000
	main.toast_time = 0.0
	main.selected_tower = null
	main.pending_spot = null
	var spot := _free_spot()
	var n := me.towers.size()
	for i in 2:
		_touch(0, main.view.on_screen(spot), true)
		_touch(0, main.view.on_screen(spot), false)
	check(me.towers.size() == n + 1 and me.towers[-1].pos.distance_to(spot) < 1.5, "two taps build where the finger was")

	n = me.towers.size()
	main.pending_spot = null
	_touch(0, Vector2(500, 300), true)
	_touch(1, Vector2(700, 300), true)
	_move(1, Vector2(900, 300))
	_touch(0, Vector2(500, 300), false)
	_touch(1, Vector2(900, 300), false)
	main.view.frame(0.016, 0.0)
	check(main.view.zoom > 1.5, "pinching out zooms in")
	check(main.pending_spot == null and me.towers.size() == n, "a pinch is not a tap")
	main.hud.refresh()
	check(main.hud.btn_view.visible, "a button brings the full view back")

	var before: Vector2 = main.view.on_screen(Vector2(640, 344))
	_touch(0, Vector2(600, 300), true)
	_move(0, Vector2(640, 300))
	_move(0, Vector2(700, 300))
	_touch(0, Vector2(700, 300), false)
	main.view.frame(0.016, 0.0)
	check(main.view.on_screen(Vector2(640, 344)).x > before.x + 20.0, "dragging moves the zoomed view")
	check(main.pending_spot == null, "a drag is not a tap")
	main.view.reset_view()
	main.view.frame(0.016, 0.0)
	main.view.frame(1.0, 0.0)


func _free_spot() -> Vector2:
	for y in range(420, 640, 15):
		for x in range(150, 1150, 15):
			var p := Vector2(x, y)
			if main.sim.is_valid_spot(main.me, p) and main.me.lane.distance_to(p) > 60.0:
				return p
	return Vector2.ZERO


## Each map builds, plays and ends without errors, with everything drawn.
func _every_map() -> void:
	for m in Maps.LIST.size():
		main.map_index = m
		main._new_game("Hard")
		var bot := AIPlayer.new(main.sim, main.me, 5)
		var steps := 0
		while main.sim.winner < 0 and steps < 9000:
			bot.update(0.1)
			main.ai.update(0.1)
			main.sim.step(0.1)
			steps += 1
			if steps % 4 == 0:
				main._process(0.016)
		check(main.sim.winner >= 0 and main.screen == "over", "map %d: the game ends on the result screen" % m)
		for i in 40:
			main._process(0.05)
		check(main.hud.pages.over.visible, "map %d: results show after the explosions" % m)
	main._on_quit_to_menu()
	check(main.screen == "menu" and main.demo_ai != null, "quitting returns to the menu")


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	main._unhandled_input(ev)


func _touch(finger: int, at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = finger
	ev.position = at
	ev.pressed = down
	main._input(ev)
	main._unhandled_input(ev)


func _move(finger: int, at: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = finger
	ev.position = at
	main._input(ev)
	main._unhandled_input(ev)

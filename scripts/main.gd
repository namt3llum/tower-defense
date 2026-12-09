extends Node2D
## Draws the game, handles touch/mouse input and builds the HUD.
## All rules live in Sim (scripts/sim.gd); the computer is AIPlayer.

const DIFFICULTIES := {
	"Easy": 2.5,    # Seconds between AI decisions.
	"Normal": 1.2,
	"Hard": 0.6,
}

var sim: Sim
var ai: AIPlayer
var me: Side
var foe: Side

var build_type := "gun"
var speed := 1
var paused := true
var hover := Vector2(-1000, -1000)   ## Pointer position in world space.
var show_hover := false
var selected_tower = null            ## Tower whose range is shown.
var toast := ""
var toast_time := 0.0
var bad_spot := Vector2.ZERO
var bad_spot_time := 0.0

var font: Font
var ui: CanvasLayer
var lbl_me: Label
var lbl_drop: Label
var lbl_foe: Label
var tower_buttons := {}
var troop_buttons := {}
var btn_speed: Button
var btn_pause: Button
var overlay: Control
var overlay_title: Label
var overlay_text: Label


func _ready() -> void:
	font = ThemeDB.fallback_font
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_new_game("Normal")
	paused = true
	_show_overlay("Tower Defense",
		"Build towers on your side (bottom) to stop the computer's troops.\n"
		+ "Summon troops to attack the computer's base (top).\n"
		+ "Every troop you summon raises your gold per drop for good.\n"
		+ "Pick a difficulty to start.")


func _new_game(difficulty: String) -> void:
	sim = Sim.new()
	me = sim.sides[0]
	foe = sim.sides[1]
	ai = AIPlayer.new(sim, foe)
	ai.think_interval = DIFFICULTIES[difficulty]
	sim.game_over.connect(_on_game_over)
	selected_tower = null
	speed = 1
	paused = false
	overlay.visible = false
	_refresh_ui()


# --- Loop ------------------------------------------------------------------

func _process(delta: float) -> void:
	if not paused and sim.winner < 0:
		# Fixed small steps keep the simulation stable at any frame rate.
		var remaining := minf(delta, 0.1) * speed
		while remaining > 0.0:
			var dt := minf(remaining, 1.0 / 60.0)
			ai.update(dt)
			sim.step(dt)
			remaining -= dt
	toast_time -= delta
	bad_spot_time -= delta
	_refresh_ui()
	queue_redraw()


func _layout() -> void:
	# Keep the 1280x720 world centered on screens with other aspect ratios.
	var size := get_viewport_rect().size
	position = ((size - Sim.WORLD) / 2.0).floor()


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover = to_local(event.position)
		show_hover = true
	# Mouse clicks also arrive as touches (emulate_touch_from_mouse), so this
	# one branch covers phones, browsers and desktop.
	if event is InputEventScreenTouch and event.pressed:
		_tap(to_local(event.position))


func _tap(pos: Vector2) -> void:
	if paused or sim.winner >= 0:
		return
	hover = pos
	# Tapping one of your towers shows its range.
	for t in me.towers:
		if t.pos.distance_to(pos) <= Balance.TOWER_RADIUS + 4.0:
			selected_tower = null if selected_tower == t else t
			return
	selected_tower = null
	if not me.field.has_point(pos):
		if foe.field.has_point(pos):
			_flash(pos, "You can only build on your side (bottom).")
		return
	if not sim.is_valid_spot(me, pos):
		_flash(pos, "Towers can't go on the path or on other towers.")
	elif me.gold < sim.tower_cost(me, build_type):
		_flash(pos, "Not enough gold.")
	else:
		sim.build(me, build_type, pos)


func _flash(pos: Vector2, msg: String) -> void:
	bad_spot = pos
	bad_spot_time = 0.5
	toast = msg
	toast_time = 2.0


func _on_tower_button(type: String) -> void:
	build_type = type
	_refresh_ui()


func _on_troop_button(type: String) -> void:
	if not paused and not sim.summon(me, type):
		toast = "Not enough gold."
		toast_time = 1.5


func _on_speed() -> void:
	speed = 2 if speed == 1 else 1


func _on_pause() -> void:
	if sim.winner >= 0:
		return
	paused = not paused
	if paused:
		_show_overlay("Paused", "Pick a difficulty to start a new game, or resume.", true)
	else:
		overlay.visible = false


func _on_game_over(winner: int) -> void:
	var minutes := int(sim.time) / 60
	var seconds := int(sim.time) % 60
	var stats := "Time %d:%02d. You summoned %d troops and built %d towers.\nPlay again?" % [
		minutes, seconds, me.troops_sent, me.towers_built]
	_show_overlay("You win!" if winner == me.id else "You lose", stats)


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(-position, vp), Color("1b222c"))
	draw_rect(foe.field, Color("3a2a2e"))
	draw_rect(me.field, Color("26344a"))
	_text(Vector2(12, foe.field.position.y + 22), "COMPUTER'S SIDE", Color(1, 1, 1, 0.25), 16)
	_text(Vector2(12, me.field.end.y - 10), "YOUR SIDE", Color(1, 1, 1, 0.25), 16)

	for s in sim.sides:
		_draw_lane(s)
	for s in sim.sides:
		for t in s.towers:
			_draw_tower(s, t)
		for t in s.troops:
			_draw_troop(s, t)
	_draw_effects()
	_draw_hover()

	if bad_spot_time > 0.0:
		var c := Color(1, 0.3, 0.3, bad_spot_time * 2.0)
		draw_line(bad_spot + Vector2(-10, -10), bad_spot + Vector2(10, 10), c, 4)
		draw_line(bad_spot + Vector2(-10, 10), bad_spot + Vector2(10, -10), c, 4)


func _draw_lane(s: Side) -> void:
	var w := Balance.PATH_WIDTH
	var path_color := Color("8a7350")
	draw_polyline(s.lane.points, path_color, w)
	for p in s.lane.points:
		draw_circle(p, w / 2.0, path_color)
	# Spawn point, with how many troops are waiting to enter.
	var spawn := s.spawn_pos()
	draw_circle(spawn, 14, Color("111111"))
	if not s.queue.is_empty():
		_text(spawn + Vector2(-8, -20), "+%d" % s.queue.size(), Color.WHITE, 16)
	# Base: a square in the owner's color with lives inside.
	var b := s.base_pos()
	var r := Rect2(b - Vector2(26, 26), Vector2(52, 52))
	draw_rect(r, s.color.darkened(0.3))
	draw_rect(r, Color.WHITE, false, 2)
	_text(b + Vector2(-12, 7), str(s.lives), Color.WHITE, 20)


func _draw_tower(s: Side, t: Dictionary) -> void:
	var spec: Dictionary = Balance.TOWERS[t.type]
	var r := Balance.TOWER_RADIUS
	var c: Color = spec.color
	if s != me:
		c = c.lerp(foe.color, 0.5)
	if t == selected_tower:
		draw_circle(t.pos, spec.range, Color(1, 1, 1, 0.08))
		draw_arc(t.pos, spec.range, 0, TAU, 64, Color(1, 1, 1, 0.4), 1.5)
	if t.type == "cannon":
		draw_rect(Rect2(t.pos - Vector2(r, r), Vector2(r, r) * 2), c)
		draw_line(t.pos, t.pos + t.aim * (r + 6), Color("333333"), 8)
	else:
		draw_circle(t.pos, r, c)
		draw_line(t.pos, t.pos + t.aim * (r + 6), Color("333333"), 4)
	draw_circle(t.pos, 4, Color("222222"))


func _draw_troop(s: Side, t: Dictionary) -> void:
	var spec: Dictionary = Balance.TROOPS[t.type]
	var owner := sim.opponent(s)  # Troops on a lane belong to the other side.
	var size: float = spec.size
	draw_circle(t.pos, size, owner.color)
	draw_arc(t.pos, size, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.5)
	if t.hp < t.max_hp:
		var w := size * 2
		var top: Vector2 = t.pos + Vector2(-size, -size - 7)
		draw_rect(Rect2(top, Vector2(w, 4)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(top, Vector2(w * t.hp / t.max_hp, 4)), Color("93c47d"))


func _draw_effects() -> void:
	for e in sim.effects:
		var k: float = e.ttl / e.max
		match e.kind:
			"shot":
				draw_line(e.from, e.pos, Color(1, 0.95, 0.5, k), 2)
			"boom":
				draw_line(e.from, e.pos, Color(1, 0.7, 0.3, k * 0.6), 3)
				draw_circle(e.pos, e.radius * (1.2 - k * 0.5), Color(1, 0.6, 0.2, k * 0.5))
			"bounty":
				var c := Color(1, 0.85, 0.2, k) if e.side == me.id else Color(1, 1, 1, k * 0.4)
				_text(e.pos + Vector2(-8, -14 - (1.0 - k) * 20), "+%d" % e.amount, c, 14)
			"hit_base":
				draw_arc(e.pos, 30 + (1.0 - k) * 30, 0, TAU, 32, Color(1, 0.2, 0.2, k), 4)


func _draw_hover() -> void:
	if not show_hover or paused or sim.winner >= 0 or not me.field.has_point(hover):
		return
	var spec: Dictionary = Balance.TOWERS[build_type]
	var ok := sim.can_build(me, build_type, hover)
	var c := Color(0.5, 1, 0.5) if ok else Color(1, 0.4, 0.4)
	draw_circle(hover, spec.range, Color(c, 0.08))
	draw_arc(hover, spec.range, 0, TAU, 64, Color(c, 0.5), 1.5)
	draw_circle(hover, Balance.TOWER_RADIUS, Color(c, 0.5))


func _text(pos: Vector2, s: String, c: Color, size: int) -> void:
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


# --- HUD -----------------------------------------------------------------------

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)

	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 46
	top.offset_left = 12
	top.offset_right = -12
	ui.add_child(top)
	lbl_me = _label(22)
	lbl_drop = _label(20)
	lbl_drop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_foe = _label(22)
	lbl_foe.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for l in [lbl_me, lbl_drop, lbl_foe]:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(l)

	var bottom := HBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -76
	bottom.offset_bottom = -6
	bottom.offset_left = 8
	bottom.offset_right = -8
	bottom.add_theme_constant_override("separation", 8)
	ui.add_child(bottom)

	var group := ButtonGroup.new()
	for type in Balance.TOWERS:
		var b := _button(bottom)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = type == build_type
		b.pressed.connect(_on_tower_button.bind(type))
		tower_buttons[type] = b
	_spacer(bottom)
	for type in Balance.TROOPS:
		var b := _button(bottom)
		b.pressed.connect(_on_troop_button.bind(type))
		troop_buttons[type] = b
	_spacer(bottom)
	btn_speed = _button(bottom)
	btn_speed.custom_minimum_size.x = 90
	btn_speed.pressed.connect(_on_speed)
	btn_pause = _button(bottom)
	btn_pause.custom_minimum_size.x = 90
	btn_pause.text = "Pause"
	btn_pause.pressed.connect(_on_pause)

	# Start / pause / game over screen.
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.7)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 16)
	overlay.add_child(box)
	overlay_title = _label(44)
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(overlay_title)
	overlay_text = _label(20)
	overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(overlay_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for d in DIFFICULTIES:
		var b := _button(row)
		b.text = d
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size = Vector2(150, 64)
		b.pressed.connect(_new_game.bind(d))
	var resume := _button(row)
	resume.text = "Resume"
	resume.name = "Resume"
	resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume.custom_minimum_size = Vector2(150, 64)
	resume.pressed.connect(_on_pause)


func _show_overlay(title: String, text: String, can_resume := false) -> void:
	overlay_title.text = title
	overlay_text.text = text
	overlay.find_child("Resume", true, false).visible = can_resume
	overlay.visible = true


func _refresh_ui() -> void:
	if sim == null:
		return
	lbl_me.text = "You: %d lives   %d gold   +%d per drop" % [me.lives, me.gold, me.income]
	lbl_drop.text = "Next gold drop: %.0fs" % ceilf(sim.drop_timer)
	if toast_time > 0.0:
		lbl_drop.text = toast
	lbl_foe.text = "Computer: %d lives   +%d per drop" % [foe.lives, foe.income]
	for type in tower_buttons:
		var cost := sim.tower_cost(me, type)
		var b: Button = tower_buttons[type]
		b.text = "%s\n%d gold" % [Balance.TOWERS[type].name, cost]
		b.modulate = Color.WHITE if me.gold >= cost else Color(1, 1, 1, 0.55)
	for type in troop_buttons:
		var spec: Dictionary = Balance.TROOPS[type]
		var b: Button = troop_buttons[type]
		b.text = "%s\n%d gold, +%d/drop" % [spec.name, spec.cost, spec.income]
		b.modulate = Color.WHITE if me.gold >= spec.cost else Color(1, 1, 1, 0.55)
	btn_speed.text = "%dx" % speed


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	return l


func _button(parent: Control) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 0)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


func _spacer(parent: Control) -> void:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)

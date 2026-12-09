extends Node2D
## Draws the game, handles touch/mouse input, sound and the HUD.
## All rules live in Sim (scripts/sim.gd); the computer is AIPlayer.
## Art, sounds and fonts are Kenney CC0 packs; see CREDITS.md.

## Seconds between AI decisions, and how well it plays (0..1).
const DIFFICULTIES := {
	"Easy": {"think": 2.2, "skill": 0.3},
	"Normal": {"think": 1.2, "skill": 0.7},
	"Hard": {"think": 0.6, "skill": 1.0},
}

const PLAYER_TINT := Color("7fb2ff")
const FOE_TINT := Color("ff8a80")

## Troop sprites and how big to draw them. `turn` is added to the movement
## angle because some sprites face up instead of right.
const TROOP_ART := {
	"runner": {"tex": "runner", "scale": 1.0, "turn": 0.0},
	"swarm": {"tex": "plane", "scale": 0.5, "turn": 0.0},
	"knight": {"tex": "knight", "scale": 1.15, "turn": 0.0},
	"medic": {"tex": "medic", "scale": 1.0, "turn": 0.0},
	"brute": {"tex": "brute_body", "scale": 0.7, "turn": PI / 2.0},
}

var sim: Sim
var ai: AIPlayer
var me: Side
var foe: Side
var map_index := 0

var build_type := "gun"
var speed := 1
var paused := true
var muted := false
var hover := Vector2(-1000, -1000)   ## Pointer position in world space.
var show_hover := false
var selected_tower = null            ## Our tower with the upgrade panel open.
var toast := ""
var toast_time := 0.0
var bad_spot := Vector2.ZERO
var bad_spot_time := 0.0
var shake := 0.0            ## Seconds of screen shake left (our base was hit).
var base_offset := Vector2.ZERO
var hurt_time := 0.0        ## Lives label glows red after a hit.
## Text that floats up and fades: {text, pos, ttl, max, color, size}.
var floaters: Array = []
var pending_spot = null     ## Touch: where the first tap previewed a tower.

const SETTINGS_PATH := "user://settings.cfg"
var music_volume := 0.6     ## 0..1
var sfx_volume := 0.8       ## 0..1
var hints_done := false     ## First-game hints were finished once.
var hint_step := 0
var hint_label: Label
var hint_panel: PanelContainer
var music_slider: HSlider
var sfx_slider: HSlider

var tex := {}
var sfx := {}
var sfx_cooldown := {}
var players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer

var font: Font
var ui: CanvasLayer
var lbl_me: Label
var lbl_drop: Label
var lbl_foe: Label
var tower_buttons := {}
var troop_buttons := {}
var btn_speed: Button
var btn_pause: Button
var btn_mute: Button
var tower_panel: PanelContainer
var lbl_tower: Label
var btn_upgrade: Button
var btn_sell: Button
var overlay: Control
var overlay_title: Label
var overlay_text: Label
var map_buttons := []


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_load_settings()
	_load_assets()
	font = load("res://assets/fonts/kenney_future_narrow.ttf")
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_new_game("Normal")
	paused = true
	_show_overlay("Tower Defense",
		"Build towers on your side (bottom) to stop the computer's troops.\n"
		+ "Summon troops to attack the computer's base (top).\n"
		+ "Every troop you summon raises your gold per drop for good.\n"
		+ "Tap one of your towers to upgrade or sell it.\n"
		+ "Pick a map and a difficulty to start.")


func _load_assets() -> void:
	for name in ["grass", "dirt", "sand", "base_tile", "tower_base", "gun", "cannon",
			"frost", "sniper", "runner", "knight", "swarm", "brute_body", "plane",
			"bullet", "rocket", "crater", "debris", "blast", "spark", "fire", "medic",
			"tree_big", "tree_small", "bush", "rock_a", "rock_b", "rock_c"]:
		tex[name] = load("res://assets/sprites/%s.png" % name)
	for name in ["shot_gun", "shot_cannon", "shot_frost", "shot_sniper", "base_hit",
			"build", "click", "error", "summon", "upgrade", "sell", "win", "lose", "coin"]:
		sfx[name] = load("res://assets/sfx/%s.ogg" % name)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	music = AudioStreamPlayer.new()
	var stream: AudioStreamOggVorbis = load("res://assets/music/battle_loop.ogg")
	stream.loop = true
	music.stream = stream
	music.volume_db = _music_db()
	add_child(music)


## Pause when the app or browser tab goes to the background (phone call,
## switching apps), so nobody comes back to a lost game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if sim != null and not paused and sim.winner < 0:
			_on_pause()


func _new_game(difficulty: String) -> void:
	sim = Sim.new(map_index)
	me = sim.sides[0]
	foe = sim.sides[1]
	ai = AIPlayer.new(sim, foe)
	ai.think_interval = DIFFICULTIES[difficulty].think
	ai.skill = DIFFICULTIES[difficulty].skill
	sim.game_over.connect(_on_game_over)
	selected_tower = null
	speed = 1
	paused = false
	overlay.visible = false
	if not music.playing and not muted and music_volume > 0.01:
		music.play()
	_play("click")
	hint_step = 0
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
	_sounds_from_events(delta)
	_juice(delta)
	_update_hints()
	if selected_tower != null and not me.towers.has(selected_tower):
		selected_tower = null
	toast_time -= delta
	bad_spot_time -= delta
	_refresh_ui()
	queue_redraw()


func _layout() -> void:
	# Keep the 1280x720 world centered on screens with other aspect ratios.
	var size := get_viewport_rect().size
	base_offset = ((size - Sim.WORLD) / 2.0).floor()
	position = base_offset


func _juice(delta: float) -> void:
	shake = maxf(0.0, shake - delta)
	position = base_offset
	if shake > 0.0:
		position += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 24.0
	hurt_time -= delta
	for f in floaters:
		f.ttl -= delta
	floaters = floaters.filter(func(f): return f.ttl > 0.0)


func _float_text(text: String, pos: Vector2, color: Color, size := 18, ttl := 1.0) -> void:
	floaters.append({"text": text, "pos": pos, "ttl": ttl, "max": ttl,
		"color": color, "size": size})


# --- Settings and first-game hints -------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		music_volume = cfg.get_value("audio", "music", music_volume)
		sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
		muted = cfg.get_value("audio", "muted", false)
		hints_done = cfg.get_value("help", "hints_done", false)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("help", "hints_done", hints_done)
	cfg.save(SETTINGS_PATH)


func _music_db() -> float:
	return linear_to_db(maxf(music_volume, 0.001)) - 10.0


func _on_music_volume(v: float) -> void:
	music_volume = v
	music.volume_db = _music_db()
	if v <= 0.01:
		music.stop()
	elif not music.playing and not muted:
		music.play()
	_save_settings()


func _on_sfx_volume(v: float) -> void:
	sfx_volume = v
	_save_settings()
	_play("click")


## Hints walk a new player through the first game, one step at a time.
const HINTS := [
	"Tap a spot on your side (bottom) to build the selected tower.",
	"Now attack! Blue buttons summon troops. Each one raises your gold per drop for good.",
	"Tap one of your towers to upgrade or sell it.",
	"Try other towers: Cannon for groups, Frost to slow, Sniper for range and armor.",
]


func _update_hints() -> void:
	if hints_done or paused or sim.winner >= 0:
		hint_panel.visible = false
		return
	var advance := false
	match hint_step:
		0: advance = me.towers_built >= 1
		1: advance = me.troops_sent >= 1
		2: advance = selected_tower != null or sim.time > 60.0
		3: advance = sim.time > 90.0 or me.towers.any(func(t): return t.type != "gun")
	if advance:
		hint_step += 1
		if hint_step >= HINTS.size():
			hints_done = true
			_save_settings()
			hint_panel.visible = false
			return
	hint_label.text = HINTS[hint_step]
	hint_panel.visible = true
	hint_panel.reset_size()
	var vp := get_viewport_rect().size
	hint_panel.position = Vector2((vp.x - hint_panel.size.x) / 2.0, vp.y - 80 - hint_panel.size.y - 6)


# --- Sound -------------------------------------------------------------------

func _play(name: String, volume_db := 0.0, min_gap := 0.0) -> void:
	if muted or sfx_volume <= 0.01:
		return
	if min_gap > 0.0:
		if sfx_cooldown.get(name, 0.0) > 0.0:
			return
		sfx_cooldown[name] = min_gap
	for p in players:
		if not p.playing:
			p.stream = sfx[name]
			p.volume_db = volume_db + linear_to_db(maxf(sfx_volume, 0.001))
			p.pitch_scale = randf_range(0.93, 1.07)
			p.play()
			return


func _sounds_from_events(delta: float) -> void:
	for k in sfx_cooldown:
		sfx_cooldown[k] -= delta
	for e in sim.events:
		var ours: bool = e.side == me.id
		match e.kind:
			"shot":
				# The computer's towers are quieter so the player's stand out.
				_play("shot_" + e.tower, -8.0 if ours else -17.0, 0.07)
			"base_hit":
				_play("base_hit", -2.0 if ours else -8.0, 0.15)
				if ours:
					shake = 0.25
					hurt_time = 0.6
			"drop":
				if ours:
					_float_text("+%d gold" % e.amount, Vector2(150, 62) - base_offset, Color("ffd34d"), 18)
			"kill":
				if ours:
					_play("coin", -10.0, 0.08)
	sim.events.clear()


func _on_mute() -> void:
	muted = not muted
	if muted:
		music.stop()
		for p in players:
			p.stop()
	elif music_volume > 0.01:
		music.play()
	_save_settings()


# --- Input -------------------------------------------------------------------

## Desktop shortcuts: 1-4 pick a tower, Q W E R T summon troops,
## U upgrades and S sells the selected tower, F toggles fast, M mutes,
## Space or Esc opens the menu.
func _shortcut(event: InputEventKey) -> void:
	# On the start and game-over screens only the menu buttons work.
	if overlay.visible and not overlay.find_child("Resume", true, false).visible:
		return
	var towers := Balance.TOWERS.keys()
	var troops := Balance.TROOPS.keys()
	match event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			var i: int = event.keycode - KEY_1
			tower_buttons[towers[i]].button_pressed = true
			_on_tower_button(towers[i])
		KEY_Q: _on_troop_button(troops[0])
		KEY_W: _on_troop_button(troops[1])
		KEY_E: _on_troop_button(troops[2])
		KEY_R: _on_troop_button(troops[3])
		KEY_T: _on_troop_button(troops[4])
		KEY_U: _on_upgrade()
		KEY_S: _on_sell()
		KEY_F: _on_speed()
		KEY_M: _on_mute()
		KEY_SPACE, KEY_ESCAPE: _on_pause()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_shortcut(event)
		return
	if event is InputEventMouseMotion:
		hover = to_local(event.position)
		show_hover = true
	# Mouse clicks also arrive as touches (emulate_touch_from_mouse), so this
	# one branch covers phones, browsers and desktop.
	if event is InputEventScreenTouch and event.pressed:
		# Touches made up from mouse clicks carry the emulation device id.
		_tap(to_local(event.position), event.device != InputEvent.DEVICE_ID_EMULATION)


## On a touch screen there is no hover preview, so the first tap on an
## empty spot shows the tower and its range, and a second tap builds it.
func _tap(pos: Vector2, is_touch := false) -> void:
	if paused or sim.winner >= 0:
		return
	hover = pos
	if is_touch:
		show_hover = true
	# Tapping one of your towers opens its upgrade panel.
	for t in me.towers:
		if t.pos.distance_to(pos) <= Balance.TOWER_RADIUS + 6.0:
			selected_tower = null if selected_tower == t else t
			_play("click", -6.0)
			return
	if selected_tower != null:
		# First tap elsewhere just closes the panel.
		selected_tower = null
		return
	if not me.field.has_point(pos):
		if foe.field.has_point(pos):
			_flash(pos, "You can only build on your side (bottom).")
		return
	if not sim.is_valid_spot(me, pos):
		_flash(pos, "Towers can't go on the path, trees, rocks or other towers.")
		pending_spot = null
	elif me.gold < sim.tower_cost(me, build_type):
		_flash(pos, "Not enough gold.")
		pending_spot = null
	elif is_touch and (pending_spot == null or pending_spot.distance_to(pos) > 28.0):
		pending_spot = pos
		toast = "Tap again to build here."
		toast_time = 2.0
		_play("click", -8.0)
	else:
		if pending_spot != null and is_touch:
			pos = pending_spot
		sim.build(me, build_type, pos)
		_play("build", -4.0)
		pending_spot = null
		if is_touch:
			show_hover = false


func _flash(pos: Vector2, msg: String) -> void:
	bad_spot = pos
	bad_spot_time = 0.5
	toast = msg
	toast_time = 2.0
	_play("error", -6.0)


func _on_tower_button(type: String) -> void:
	build_type = type
	pending_spot = null
	selected_tower = null
	_play("click", -6.0)
	var spec: Dictionary = Balance.TOWERS[type]
	toast = "%s: %s" % [spec.name, spec.blurb]
	toast_time = 2.5
	_refresh_ui()


func _on_troop_button(type: String) -> void:
	if paused:
		return
	if sim.summon(me, type):
		_play("summon", -6.0)
		toast = "%s sent: %s" % [Balance.TROOPS[type].name, Balance.TROOPS[type].blurb]
		toast_time = 1.5
		_float_text("+%d per drop" % Balance.TROOPS[type].income,
			Vector2(260, 62) - base_offset, Color("8fe388"), 16, 0.9)
	else:
		toast = "Not enough gold."
		toast_time = 1.5
		_play("error", -6.0)


func _on_upgrade() -> void:
	if selected_tower != null and sim.upgrade(me, selected_tower):
		_play("upgrade", -4.0)
		_float_text("Level %d!" % selected_tower.level, selected_tower.pos + Vector2(-26, -24),
			Color("ffd34d"), 16, 0.8)
	else:
		_play("error", -6.0)


func _on_sell() -> void:
	if selected_tower != null and sim.sell(me, selected_tower):
		_play("sell", -4.0)
		selected_tower = null


func _on_speed() -> void:
	speed = 2 if speed == 1 else 1
	_play("click", -6.0)


func _on_pause() -> void:
	if sim.winner >= 0:
		return
	paused = not paused
	_play("click", -6.0)
	if paused:
		_show_overlay("Paused", "Pick a map and a difficulty to start a new game, or resume.", true)
	else:
		overlay.visible = false


func _on_map_button(index: int) -> void:
	map_index = index
	_play("click", -6.0)
	# Show the picked map behind the menu, unless a game is paused mid-way.
	if sim.time == 0.0 or sim.winner >= 0:
		sim = Sim.new(map_index)
		me = sim.sides[0]
		foe = sim.sides[1]
		queue_redraw()


func _on_game_over(winner: int) -> void:
	var minutes := int(sim.time) / 60
	var seconds := int(sim.time) % 60
	var stats := "Time %d:%02d against the %s AI.\n" % [minutes, seconds, ai.style.capitalize()]
	stats += "You: %d troops sent, %d towers built, %d kills, %d gold earned.\n" % [
		me.troops_sent, me.towers_built, me.kills, me.gold_earned]
	stats += "Computer: %d troops sent, %d towers built, %d kills, %d gold earned.\n" % [
		foe.troops_sent, foe.towers_built, foe.kills, foe.gold_earned]
	stats += "Play again?"
	_play("win" if winner == me.id else "lose")
	_show_overlay("You win!" if winner == me.id else "You lose", stats)


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(-position, vp), Color("1d2b1f"))
	# Grass fields; the computer's side is tinted warmer.
	draw_texture_rect(tex.grass, foe.field, true, Color(0.95, 0.8, 0.62))
	draw_texture_rect(tex.grass, me.field, true, Color(0.8, 0.95, 1.0))
	var gap := Rect2(0, foe.field.end.y, Sim.WORLD.x, me.field.position.y - foe.field.end.y)
	draw_texture_rect(tex.sand, gap, true, Color(0.8, 0.75, 0.65))
	_text(Vector2(12, foe.field.position.y + 22), "COMPUTER", Color(1, 1, 1, 0.45), 18)
	_text(Vector2(12, me.field.end.y - 10), "YOU", Color(1, 1, 1, 0.45), 18)

	for s in sim.sides:
		_draw_lane(s)
	for s in sim.sides:
		for d in s.decor:
			_sprite(tex[d.kind], d.pos, d.angle, d.scale)
	for s in sim.sides:
		for t in s.towers:
			_draw_tower(s, t)
	for s in sim.sides:
		for t in s.troops:
			_draw_troop(s, t)
	_draw_effects()
	_draw_hover()
	for f in floaters:
		var k: float = f.ttl / f.max
		var c: Color = f.color
		c.a = minf(1.0, k * 2.0)
		_text(f.pos + Vector2(0, -(1.0 - k) * 26.0), f.text, c, f.size)

	if bad_spot_time > 0.0:
		var c := Color(1, 0.3, 0.3, bad_spot_time * 2.0)
		draw_line(bad_spot + Vector2(-10, -10), bad_spot + Vector2(10, 10), c, 4)
		draw_line(bad_spot + Vector2(-10, 10), bad_spot + Vector2(10, -10), c, 4)


func _draw_lane(s: Side) -> void:
	var w := Balance.PATH_WIDTH
	var pts := s.lane.points
	# Lanes are made of straight horizontal and vertical pieces, so each is
	# a tiled dirt rectangle with a darker edge underneath.
	for pass_i in 2:
		var grow := 3.0 if pass_i == 0 else 0.0
		for i in pts.size() - 1:
			var r := Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1]).grow(w / 2.0 + grow)
			if pass_i == 0:
				draw_rect(r, Color(0.33, 0.22, 0.12, 0.8))
			else:
				draw_texture_rect(tex.dirt, r, true)
	# Spawn point, with how many troops are waiting to enter.
	var spawn := s.spawn_pos()
	_sprite(tex.crater, spawn, 0.0, 0.8, Color(0.6, 0.5, 0.5))
	if not s.queue.is_empty():
		_text(spawn + Vector2(-10, -24), "+%d" % s.queue.size(), Color.WHITE, 18)
	# Base: a stone pad in the owner's color with lives on it.
	var b := s.base_pos()
	var tint := PLAYER_TINT if s == me else FOE_TINT
	_sprite(tex.base_tile, b, 0.0, 1.0, tint)
	var lives := str(s.lives)
	_text(b + Vector2(-6 * lives.length(), 8), lives, Color.WHITE, 22)


func _draw_tower(s: Side, t: Dictionary) -> void:
	var spec := Balance.tower_stats(t.type, t.level)
	var tint := PLAYER_TINT if s == me else FOE_TINT
	if t == selected_tower:
		draw_circle(t.pos, spec.range, Color(1, 1, 1, 0.1))
		draw_arc(t.pos, spec.range, 0, TAU, 64, Color(1, 1, 1, 0.6), 2.0)
	# Recoil: the turret shrinks a touch right after firing.
	var spec_cd: float = spec.cooldown
	var recoil := clampf((t.cooldown - spec_cd + 0.12) / 0.12, 0.0, 1.0)
	_sprite(tex.tower_base, t.pos, 0.0, 0.62, tint)
	var turret_tint := Color(0.75, 0.95, 1.0) if t.type == "frost" else Color.WHITE
	_sprite(tex[t.type], t.pos - t.aim * recoil * 3.0, t.aim.angle() + PI / 2.0,
		0.7 - recoil * 0.05, turret_tint)
	# Level pips under the tower.
	for i in t.level:
		var p: Vector2 = t.pos + Vector2((i - (t.level - 1) / 2.0) * 8.0, 17)
		draw_circle(p, 3.0, Color("ffd34d"))
		draw_arc(p, 3.0, 0, TAU, 8, Color(0, 0, 0, 0.6), 1.0)


func _draw_troop(s: Side, t: Dictionary) -> void:
	var art: Dictionary = TROOP_ART[t.type]
	var owner := sim.opponent(s)  # Troops on a lane belong to the other side.
	var tint := PLAYER_TINT if owner == me else FOE_TINT
	var ahead := s.lane.position_at(t.dist + 4.0)
	var angle: float = (ahead - t.pos).angle() + art.turn
	var size: float = Balance.TROOPS[t.type].size
	# A colored ring under each troop shows whose it is.
	draw_circle(t.pos, size + 3.0, Color(tint, 0.55))
	var c := Color.WHITE
	if t.slow_time > 0.0:
		c = Color(0.6, 0.9, 1.0)
	if t.get("flash", 0.0) > 0.0:
		c = Color(2.2, 2.2, 2.2)
	_sprite(tex[art.tex], t.pos, angle, art.scale, c)
	if t.hp < t.max_hp:
		var w := size * 2 + 4
		var top: Vector2 = t.pos + Vector2(-w / 2.0, -size - 9)
		draw_rect(Rect2(top, Vector2(w, 4)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(top, Vector2(w * t.hp / t.max_hp, 4)), Color("7ddc5a"))


func _draw_effects() -> void:
	for e in sim.effects:
		var k: float = e.ttl / e.max
		match e.kind:
			"shot":
				var p: Vector2 = e.pos.lerp(e.from, clampf(k, 0.0, 1.0))
				if e.tower == "sniper":
					var ang: float = (e.pos - e.from).angle() + PI / 2.0
					_sprite(tex.rocket, p, ang, 0.5)
				else:
					_sprite(tex.bullet, p, 0.0, 0.25)
			"boom":
				_sprite(tex.blast, e.pos, k * 2.0, e.radius / 32.0 * (1.2 - k * 0.4),
					Color(1, 0.75, 0.4, k))
				_sprite(tex.fire, e.pos, 0.0, 0.5, Color(1, 1, 1, k))
			"frost":
				draw_circle(e.pos, e.radius * (1.1 - k * 0.3), Color(0.6, 0.9, 1.0, k * 0.35))
				_sprite(tex.spark, e.pos, k * 3.0, 0.6, Color(0.8, 0.95, 1.0, k))
			"bounty":
				var c := Color(1, 0.85, 0.2, k) if e.side == me.id else Color(1, 1, 1, k * 0.4)
				_text(e.pos + Vector2(-8, -14 - (1.0 - k) * 20), "+%d" % e.amount, c, 16)
			"hit_base":
				draw_arc(e.pos, 30 + (1.0 - k) * 30, 0, TAU, 32, Color(1, 0.2, 0.2, k), 4)
			"heal":
				draw_arc(e.pos, e.radius * (1.0 - k * 0.4), 0, TAU, 32, Color(0.5, 1, 0.5, k * 0.6), 2.0)
				_text(e.pos + Vector2(-5, -12 - (1.0 - k) * 12), "+", Color(0.5, 1, 0.5, k), 18)
			"death":
				_sprite(tex.debris, e.pos, k, (e.size / 14.0) * (1.4 - k * 0.6),
					Color(0.35, 0.3, 0.25, k))
			"build":
				draw_arc(e.pos, 14.0 + (1.0 - k) * 22.0, 0, TAU, 24, Color(1, 1, 1, k), 3.0)
			"upgrade":
				_sprite(tex.spark, e.pos + Vector2(0, -10 - (1.0 - k) * 14), 0.0, 0.8,
					Color(1, 0.9, 0.4, k))


func _draw_hover() -> void:
	if not show_hover or paused or sim.winner >= 0 or selected_tower != null:
		return
	if pending_spot != null:
		hover = pending_spot
	if not me.field.has_point(hover):
		return
	var spec: Dictionary = Balance.TOWERS[build_type]
	var ok := sim.can_build(me, build_type, hover)
	var c := Color(0.5, 1, 0.5) if ok else Color(1, 0.4, 0.4)
	draw_circle(hover, spec.range, Color(c, 0.08))
	draw_arc(hover, spec.range, 0, TAU, 64, Color(c, 0.5), 1.5)
	_sprite(tex.tower_base, hover, 0.0, 0.6, Color(c, 0.5))
	_sprite(tex[build_type], hover, 0.0, 0.7, Color(1, 1, 1, 0.5))


func _sprite(t: Texture2D, pos: Vector2, angle: float, scale: float,
		modulate := Color.WHITE) -> void:
	draw_set_transform(pos, angle, Vector2(scale, scale))
	draw_texture(t, -t.get_size() / 2.0, modulate)
	draw_set_transform(Vector2.ZERO)


func _text(pos: Vector2, s: String, c: Color, size: int) -> void:
	# Dark outline keeps text readable over grass and dirt.
	draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4,
		Color(0, 0, 0, c.a * 0.7))
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


# --- HUD -----------------------------------------------------------------------

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 16
	var normal := _box("button_grey")
	var hover_box := _box("button_grey")
	hover_box.modulate_color = Color(1.08, 1.08, 1.08)
	var pressed := _box("button_yellow_pressed", 4)
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover_box)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("hover_pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", normal)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		th.set_color(state, "Button", Color("333333"))
	th.set_color("font_pressed_color", "Button", Color("3a2a00"))
	th.set_color("font_hover_pressed_color", "Button", Color("3a2a00"))
	th.set_color("font_color", "Label", Color.WHITE)
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	th.set_constant("outline_size", "Label", 5)
	var panel := _box("panel")
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 10
	panel.content_margin_bottom = 12
	th.set_stylebox("panel", "PanelContainer", panel)
	return th


## A 9-slice box from a Kenney UI button image.
func _box(name: String, top_pad := 0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/%s.png" % name)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		sb.set_texture_margin(side, 12)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4 + top_pad
	sb.content_margin_bottom = 8 - top_pad
	return sb


func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	ui.add_child(root)

	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 46
	top.offset_left = 12
	top.offset_right = -12
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	lbl_me = _label(19)
	lbl_drop = _label(17)
	lbl_drop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_foe = _label(19)
	lbl_foe.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for l in [lbl_me, lbl_drop, lbl_foe]:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(l)

	var bottom := HBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -76
	bottom.offset_bottom = -4
	bottom.offset_left = 6
	bottom.offset_right = -6
	bottom.add_theme_constant_override("separation", 5)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)

	var group := ButtonGroup.new()
	for type in Balance.TOWERS:
		var b := _button(bottom, 106)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = type == build_type
		b.icon = load("res://assets/sprites/%s.png" % type)
		b.pressed.connect(_on_tower_button.bind(type))
		tower_buttons[type] = b
	_spacer(bottom)
	for type in Balance.TROOPS:
		var b := _button(bottom, 106)
		b.icon = tex[TROOP_ART[type].tex]
		b.add_theme_stylebox_override("normal", _box("button_blue"))
		b.add_theme_stylebox_override("hover", _box("button_blue"))
		b.add_theme_stylebox_override("pressed", _box("button_blue_pressed", 4))
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.pressed.connect(_on_troop_button.bind(type))
		troop_buttons[type] = b
	_spacer(bottom)
	btn_speed = _button(bottom, 62)
	btn_speed.pressed.connect(_on_speed)
	btn_pause = _button(bottom, 62)
	btn_pause.text = "Menu"
	btn_pause.pressed.connect(_on_pause)

	# Upgrade / sell panel for the selected tower.
	tower_panel = PanelContainer.new()
	tower_panel.visible = false
	root.add_child(tower_panel)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	tower_panel.add_child(tv)
	lbl_tower = Label.new()
	lbl_tower.add_theme_color_override("font_color", Color("333333"))
	lbl_tower.add_theme_constant_override("outline_size", 0)
	lbl_tower.add_theme_font_size_override("font_size", 15)
	tv.add_child(lbl_tower)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	tv.add_child(th)
	btn_upgrade = _button(th, 120)
	btn_upgrade.custom_minimum_size.y = 52
	btn_upgrade.add_theme_stylebox_override("normal", _box("button_green"))
	btn_upgrade.add_theme_stylebox_override("hover", _box("button_green"))
	btn_upgrade.pressed.connect(_on_upgrade)
	btn_sell = _button(th, 100)
	btn_sell.custom_minimum_size.y = 52
	btn_sell.add_theme_stylebox_override("normal", _box("button_red"))
	btn_sell.add_theme_stylebox_override("hover", _box("button_red"))
	btn_sell.add_theme_color_override("font_color", Color.WHITE)
	btn_sell.add_theme_color_override("font_hover_color", Color.WHITE)
	btn_sell.pressed.connect(_on_sell)

	# First-game hint banner above the bottom bar.
	hint_panel = PanelContainer.new()
	hint_panel.visible = false
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hint_box := _box("button_yellow")
	hint_box.content_margin_left = 18
	hint_box.content_margin_right = 18
	hint_box.content_margin_top = 8
	hint_box.content_margin_bottom = 12
	hint_panel.add_theme_stylebox_override("panel", hint_box)
	root.add_child(hint_panel)
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_label.add_theme_color_override("font_color", Color("3a2a00"))
	hint_label.add_theme_constant_override("outline_size", 0)
	hint_panel.add_child(hint_label)

	# Start / pause / game over screen.
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.72)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 16)
	overlay.add_child(box)
	overlay_title = _label(48)
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(overlay_title)
	overlay_text = _label(20)
	overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(overlay_text)

	var map_row := HBoxContainer.new()
	map_row.alignment = BoxContainer.ALIGNMENT_CENTER
	map_row.add_theme_constant_override("separation", 12)
	box.add_child(map_row)
	var map_label := _label(20)
	map_label.text = "Map:"
	map_row.add_child(map_label)
	var map_group := ButtonGroup.new()
	for i in Maps.LIST.size():
		var b := _button(map_row, 150)
		b.custom_minimum_size.y = 56
		b.text = Maps.LIST[i].name
		b.toggle_mode = true
		b.button_group = map_group
		b.button_pressed = i == map_index
		b.pressed.connect(_on_map_button.bind(i))
		map_buttons.append(b)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for d in DIFFICULTIES:
		var b := _button(row, 150)
		b.custom_minimum_size.y = 64
		b.text = d
		b.add_theme_font_size_override("font_size", 22)
		b.add_theme_stylebox_override("normal", _box("button_green"))
		b.add_theme_stylebox_override("hover", _box("button_green"))
		b.pressed.connect(_new_game.bind(d))
	var settings := HBoxContainer.new()
	settings.alignment = BoxContainer.ALIGNMENT_CENTER
	settings.add_theme_constant_override("separation", 14)
	box.add_child(settings)
	music_slider = _slider(settings, "Music", music_volume)
	music_slider.value_changed.connect(_on_music_volume)
	sfx_slider = _slider(settings, "Sounds", sfx_volume)
	sfx_slider.value_changed.connect(_on_sfx_volume)
	btn_mute = _button(settings, 110)
	btn_mute.custom_minimum_size.y = 44
	btn_mute.pressed.connect(_on_mute)
	var help := _button(settings, 150)
	help.text = "Show hints"
	help.custom_minimum_size.y = 44
	help.pressed.connect(func():
		hints_done = false
		hint_step = 0
		_save_settings()
		_play("click"))

	var resume := _button(row, 150)
	resume.custom_minimum_size.y = 64
	resume.text = "Resume"
	resume.name = "Resume"
	resume.add_theme_font_size_override("font_size", 22)
	resume.pressed.connect(_on_pause)


func _show_overlay(title: String, text: String, can_resume := false) -> void:
	overlay_title.text = title
	overlay_text.text = text
	overlay.find_child("Resume", true, false).visible = can_resume
	overlay.visible = true
	selected_tower = null


func _refresh_ui() -> void:
	if sim == null:
		return
	lbl_me.text = "You  %d lives  %d gold  +%d" % [me.lives, me.gold, me.income]
	lbl_me.add_theme_color_override("font_color",
		Color("ff6b6b") if hurt_time > 0.0 else Color.WHITE)
	lbl_drop.text = "Gold drop in %.0f" % ceilf(sim.drop_timer)
	if toast_time > 0.0:
		lbl_drop.text = toast
	lbl_foe.text = "%s AI  %d lives  +%d" % [ai.style.capitalize(), foe.lives, foe.income]
	for type in tower_buttons:
		var cost := sim.tower_cost(me, type)
		var b: Button = tower_buttons[type]
		b.text = "%s\n%d" % [Balance.TOWERS[type].name, cost]
		b.modulate = Color.WHITE if me.gold >= cost else Color(1, 1, 1, 0.6)
	for type in troop_buttons:
		var spec: Dictionary = Balance.TROOPS[type]
		var b: Button = troop_buttons[type]
		b.text = "%s\n%d  +%d" % [spec.name, spec.cost, spec.income]
		b.modulate = Color.WHITE if me.gold >= spec.cost else Color(1, 1, 1, 0.6)
	btn_speed.text = "Fast\n%s" % ("On" if speed == 2 else "Off")
	btn_mute.text = "Unmute" if muted else "Mute all"
	_refresh_tower_panel()


func _refresh_tower_panel() -> void:
	if selected_tower == null or paused or sim.winner >= 0:
		tower_panel.visible = false
		return
	var t: Dictionary = selected_tower
	var spec: Dictionary = Balance.TOWERS[t.type]
	lbl_tower.text = "%s  level %d/%d\n%s" % [spec.name, t.level, Balance.MAX_LEVEL, spec.blurb]
	var cost := sim.upgrade_cost(t)
	if cost < 0:
		btn_upgrade.text = "Max level"
		btn_upgrade.disabled = true
		btn_upgrade.modulate = Color(1, 1, 1, 0.6)
	else:
		btn_upgrade.text = "Upgrade\n%d gold" % cost
		btn_upgrade.disabled = false
		btn_upgrade.modulate = Color.WHITE if me.gold >= cost else Color(1, 1, 1, 0.6)
	btn_sell.text = "Sell\n+%d" % sim.sell_value(t)
	tower_panel.visible = true
	tower_panel.reset_size()
	# Sit above the tower, kept on screen and clear of the bottom bar.
	var screen_pos: Vector2 = t.pos + position
	var size := tower_panel.size
	var vp := get_viewport_rect().size
	var p := screen_pos + Vector2(-size.x / 2.0, -size.y - 26)
	if p.y < 50:
		p.y = screen_pos.y + 26
	p.x = clampf(p.x, 6, vp.x - size.x - 6)
	p.y = clampf(p.y, 50, vp.y - size.y - 84)
	tower_panel.position = p


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(parent: Control, width: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(width, 0)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.add_theme_font_size_override("font_size", 15)
	b.focus_mode = Control.FOCUS_NONE
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 34)
	parent.add_child(b)
	return b


func _slider(parent: Control, text: String, value: float) -> HSlider:
	var l := _label(18)
	l.text = text
	parent.add_child(l)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size = Vector2(160, 40)
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(sl)
	return sl


func _spacer(parent: Control) -> void:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)

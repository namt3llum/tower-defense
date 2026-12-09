extends Node2D
## Draws the game, handles touch/mouse input, sound and the HUD.
## All rules live in Sim (scripts/sim.gd); the computer is AIPlayer.
## Palette, fonts and small vector icons live in Gfx (scripts/gfx.gd).
## Art and sounds are Kenney CC0 packs, fonts are SIL OFL; see CREDITS.md.

## Seconds between AI decisions, and how well it plays (0..1).
const DIFFICULTIES := {
	"Easy": {"think": 2.2, "skill": 0.3},
	"Normal": {"think": 1.2, "skill": 0.7},
	"Hard": {"think": 0.6, "skill": 1.0},
}

## Troop sprites (Kenney 128px "Retina" tiles drawn scaled down) and how big
## to draw them. `turn` is added to the movement angle because some sprites
## face up instead of right. `icon` is the scale on the summon buttons.
const TROOP_ART := {
	"runner": {"tex": "runner", "scale": 0.46, "turn": 0.0, "icon": 0.34},
	"swarm": {"tex": "plane", "scale": 0.28, "turn": 0.0, "icon": 0.3},
	"knight": {"tex": "knight", "scale": 0.74, "turn": 0.0, "icon": 0.62},
	"medic": {"tex": "medic", "scale": 0.66, "turn": 0.0, "icon": 0.6},
	"brute": {"tex": "brute_body", "scale": 0.42, "turn": PI / 2.0, "icon": 0.3},
}
const TOWER_BASE_SCALE := 0.25
const TOWER_TURRET_SCALE := 0.4
const DECOR_TINT := {
	"tree_big": Color(0.62, 0.68, 0.46), "tree_small": Color(0.66, 0.7, 0.48),
	"bush": Color(0.68, 0.72, 0.5),
}

## Bottom tray layout, in world pixels (the world is 1280x720).
const TRAY_Y := 650.0
const BTN_H := 62.0
const TOWER_W := 102.0
const TROOP_W := 122.0
const UTIL_W := 58.0
const GAP := 6.0
const PAD := 7.0
const GUTTER := 16.0

## Hints walk a new player through the first game, one step at a time.
const HINTS := [
	"Tap a spot on your side (bottom half) to build the selected tower.",
	"Now attack! Blue buttons send troops. Each one raises your gold per drop.",
	"Tap one of your towers to upgrade or sell it.",
	"Try other towers: Cannon for groups, Frost slows, Sniper for range and armor.",
]
const HINT_SHOW := 8.0      ## Seconds a hint stays up...
const HINT_CYCLE := 24.0    ## ...and how often it comes back if not done yet.

var sim: Sim
var ai: AIPlayer
var me: Side
var foe: Side
var map_index := 0
var difficulty := "Normal"

var build_type := "gun"
var speed := 1
var paused := true
var muted := false
var hover := Vector2(-1000, -1000)   ## Pointer position in world space.
var show_hover := false
var selected_tower = null            ## Our tower with the upgrade panel open.
var toast := ""
var toast_time := 0.0
var toast_bad := false
var bad_spot := Vector2.ZERO
var bad_spot_time := 0.0
var shake := 0.0            ## Seconds of screen shake left (our base was hit).
var base_offset := Vector2.ZERO
var hurt_time := 0.0        ## Lives number pulses red after a hit.
## Text that floats up and fades: {text, pos, ttl, max, color, size, hud}.
## hud=true ones live in HUD space under the top chips.
var floaters: Array = []
var coins: Array = []       ## Coin particles flying from the drop dial.
var drop_punch := 0.0
var pending_spot = null     ## Touch: where the first tap previewed a tower.
var anim := 0.0             ## Seconds since start, for idle animations.

## Which overlay page is up: "menu", "settings", "pause", "over" or "".
var screen := "menu"
var settings_back := "menu"
var over_time := 0.0
var over_win := false
var over_stats := {}
var confetti: Array = []

const SETTINGS_PATH := "user://settings.cfg"
var music_volume := 0.6     ## 0..1
var sfx_volume := 0.8       ## 0..1
var hints_done := false     ## First-game hints were finished once.
var hint_step := 0
var hint_age := 0.0
var hint_seen_step := -1
var music_slider: HSlider
var sfx_slider: HSlider

var tex := {}
var outline := {}           ## Team-outline silhouettes for troop sprites.
var sfx := {}
var sfx_cooldown := {}
var players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
var pebbles := {}           ## Path specks per side, rebuilt for each Sim.
var pebbles_for: Sim

var ground: ColorRect
var ui: CanvasLayer
var hud: Control
var tower_buttons := {}
var troop_buttons := {}
var tray_groups: Array[Rect2] = []
var btn_speed: Button
var btn_pause: Button
var btn_mute: Button
var tower_panel: Control
var tower_panel_tip := Vector2.ZERO
var btn_upgrade: Button
var btn_sell: Button
var overlay: Control
var ov_panel: Control
var pages := {}
var map_buttons := []
var diff_buttons := {}
var styles := {}
var gold_chip := Vector2(200, 24)   ## HUD position of the gold number.
var income_chip := Vector2(300, 24)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Gfx.load_fonts()
	_load_settings()
	_load_assets()
	_build_ground()
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_new_game("Normal")
	paused = true
	_show_screen("menu")


func _load_assets() -> void:
	for name in ["base_tile", "tower_base", "gun", "cannon", "frost", "sniper", "runner",
			"knight", "brute_body", "plane", "rocket", "debris", "blast",
			"spark", "fire", "medic", "coin", "tree_big", "tree_small", "bush",
			"rock_a", "rock_b", "rock_c"]:
		tex[name] = load("res://assets/sprites/%s.png" % name)
	for art in TROOP_ART.values():
		if not outline.has(art.tex):
			var o := _make_outline(tex[art.tex], 7)
			if o != null:
				outline[art.tex] = o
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


## A white silhouette of a sprite grown by `r` pixels. Drawn tinted under the
## sprite it gives troops a team-colored outline without a shader. Returns
## null when the image can't be read (headless runs).
func _make_outline(t: Texture2D, r: int) -> Texture2D:
	var img := t.get_image()
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var sil := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var a := img.get_pixel(x, y).a
			if a > 0.0:
				sil.set_pixel(x, y, Color(1, 1, 1, a))
	var out := Image.create(w + 2 * r, h + 2 * r, false, Image.FORMAT_RGBA8)
	for i in 24:
		var ang := TAU * i / 24.0
		for rr in [float(r), r * 0.5]:
			var o := Vector2i(roundi(cos(ang) * rr), roundi(sin(ang) * rr))
			out.blend_rect(sil, Rect2i(0, 0, w, h), Vector2i(r, r) + o)
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## Grass, river and the fade past the world edge: one shader on a rect that
## always covers the whole screen, drawn behind everything else.
func _build_ground() -> void:
	ground = ColorRect.new()
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/ground.gdshader")
	ground.material = mat
	add_child(ground)


## Pause when the app or browser tab goes to the background (phone call,
## switching apps), so nobody comes back to a lost game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if sim != null and not paused and sim.winner < 0:
			_on_pause()


func _new_game(diff: String) -> void:
	difficulty = diff
	_set_sim(Sim.new(map_index))
	ai = AIPlayer.new(sim, foe)
	ai.think_interval = DIFFICULTIES[diff].think
	ai.skill = DIFFICULTIES[diff].skill
	sim.game_over.connect(_on_game_over)
	selected_tower = null
	speed = 1
	paused = false
	floaters.clear()
	coins.clear()
	_show_screen("")
	if not music.playing and not muted and music_volume > 0.01:
		music.play()
	_play("click")
	hint_step = 0
	hint_seen_step = -1
	_refresh_ui()


func _set_sim(s: Sim) -> void:
	sim = s
	me = sim.sides[0]
	foe = sim.sides[1]
	selected_tower = null
	queue_redraw()


# --- Loop ------------------------------------------------------------------

func _process(delta: float) -> void:
	anim += delta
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
	_update_hints(delta)
	if selected_tower != null and not me.towers.has(selected_tower):
		selected_tower = null
	toast_time -= delta
	bad_spot_time -= delta
	if screen == "over":
		over_time += delta
	_mood()
	_refresh_ui()
	queue_redraw()


## After a loss the battlefield slowly drains of color.
func _mood() -> void:
	var k := 0.0
	if screen == "over" and not over_win:
		k = clampf(over_time / 1.5, 0.0, 1.0)
	modulate = Color.WHITE.lerp(Color(0.72, 0.68, 0.68), k)
	(ground.material as ShaderMaterial).set_shader_parameter("desaturate", k * 0.75)


func _layout() -> void:
	# Keep the 1280x720 world centered on screens with other aspect ratios;
	# the ground shader fills whatever is left around it.
	var vp := get_viewport_rect().size
	base_offset = ((vp - Sim.WORLD) / 2.0).floor()
	position = base_offset
	ground.position = -base_offset - Vector2(40, 40)
	ground.size = vp + Vector2(80, 80)
	(ground.material as ShaderMaterial).set_shader_parameter("origin", ground.position)
	if hud != null:
		hud.position = base_offset
		_place_panel()


func _juice(delta: float) -> void:
	shake = maxf(0.0, shake - delta)
	position = base_offset
	if shake > 0.0:
		position += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 24.0
	hurt_time -= delta
	drop_punch = maxf(0.0, drop_punch - delta)
	for f in floaters:
		f.ttl -= delta
	floaters = floaters.filter(func(f): return f.ttl > 0.0)
	for c in coins:
		c.t += delta
	coins = coins.filter(func(c): return c.t < c.delay + 0.6)


func _float_text(text: String, pos: Vector2, color: Color, size := 18, ttl := 1.0,
		in_hud := false) -> void:
	floaters.append({"text": text, "pos": pos, "ttl": ttl, "max": ttl,
		"color": color, "size": size, "hud": in_hud})


## HUD floaters stack under their chip instead of piling on top of each
## other, and amounts that arrive within 0.3s are merged into one label.
func _hud_float(amount: int, suffix: String, anchor: Vector2, color: Color) -> void:
	var pos := anchor + Vector2(0, 40)
	for f in floaters:
		if not f.hud or absf(f.pos.x - pos.x) > 1.0:
			continue
		if f.ttl > f.max - 0.3 and f.suffix == suffix:
			f.amount += amount
			f.text = "+%d%s" % [f.amount, suffix]
			return
		if f.ttl > f.max - 0.5:
			pos.y = maxf(pos.y, f.pos.y + 18)
	_float_text("+%d%s" % [amount, suffix], pos, color, 20, 0.85, true)
	floaters[-1].amount = amount
	floaters[-1].suffix = suffix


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


func _update_hints(delta: float) -> void:
	if hints_done or paused or sim.winner >= 0:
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
			return
	if hint_seen_step != hint_step:
		hint_seen_step = hint_step
		hint_age = 0.0
	hint_age += delta


## 0..1 visibility of the current hint (fades in and out, comes back later).
func _hint_alpha() -> float:
	if hints_done or paused or sim.winner >= 0 or hint_seen_step != hint_step:
		return 0.0
	var t := fmod(hint_age, HINT_CYCLE)
	if t > HINT_SHOW:
		return 0.0
	return clampf(minf(t * 4.0, (HINT_SHOW - t) * 2.0), 0.0, 1.0)


func _hint_target_x() -> float:
	match hint_step:
		0: return _btn_center(tower_buttons[build_type])
		1: return _btn_center(troop_buttons["runner"])
		3: return _btn_center(tower_buttons["cannon"])
	return -1.0


func _btn_center(b: Control) -> float:
	return b.position.x + b.size.x / 2.0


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
					_on_drop(e.amount)
			"kill":
				if ours:
					_play("coin", -10.0, 0.08)
	sim.events.clear()


## Gold payout: the dial punches and coins fly to the gold chip.
func _on_drop(amount: int) -> void:
	drop_punch = 0.3
	_hud_float(amount, "", gold_chip, Gfx.GOLD)
	if coins.size() > 12:
		return
	for i in 9:
		coins.append({"t": 0.0, "delay": i * 0.035, "seed": randf_range(-1.0, 1.0)})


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
## Space or Esc opens the menu, Enter starts or resumes from a menu.
func _shortcut(event: InputEventKey) -> void:
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		match screen:
			"menu": _new_game(difficulty)
			"over": _new_game(difficulty)
			"pause": _on_pause()
		return
	if event.keycode == KEY_M:
		_on_mute()
		return
	if event.keycode == KEY_ESCAPE and screen == "settings":
		_show_screen(settings_back)
		return
	# On the start, settings and game-over screens only the menu buttons work.
	if screen != "" and screen != "pause":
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
			_flash(pos, "You can only build on your side (bottom half).")
		return
	if not sim.is_valid_spot(me, pos):
		_flash(pos, "Towers can't go on the path, trees, rocks or other towers.")
		pending_spot = null
	elif me.gold < sim.tower_cost(me, build_type):
		_flash(pos, "Not enough gold.")
		pending_spot = null
	elif is_touch and (pending_spot == null or pending_spot.distance_to(pos) > 28.0):
		pending_spot = pos
		_toast("Tap again to build here.", false, 2.0)
		_play("click", -8.0)
	else:
		if pending_spot != null and is_touch:
			pos = pending_spot
		sim.build(me, build_type, pos)
		_play("build", -4.0)
		pending_spot = null
		if is_touch:
			show_hover = false


func _toast(msg: String, bad := false, ttl := 2.0) -> void:
	toast = msg
	toast_bad = bad
	toast_time = ttl


func _flash(pos: Vector2, msg: String) -> void:
	bad_spot = pos
	bad_spot_time = 0.5
	_toast(msg, true)
	_play("error", -6.0)


func _on_tower_button(type: String) -> void:
	build_type = type
	pending_spot = null
	selected_tower = null
	_play("click", -6.0)
	var spec: Dictionary = Balance.TOWERS[type]
	_toast("%s: %s" % [spec.name, spec.blurb], false, 2.5)
	_refresh_ui()


func _on_troop_button(type: String) -> void:
	if paused:
		return
	if sim.summon(me, type):
		_play("summon", -6.0)
		_toast("%s sent: %s" % [Balance.TROOPS[type].name, Balance.TROOPS[type].blurb], false, 1.5)
		_hud_float(Balance.TROOPS[type].income, "/drop", income_chip, Gfx.GO)
	else:
		_toast("Not enough gold.", true, 1.5)
		_play("error", -6.0)


func _on_upgrade() -> void:
	if selected_tower != null and sim.upgrade(me, selected_tower):
		_play("upgrade", -4.0)
		_float_text("Level %d!" % selected_tower.level, selected_tower.pos + Vector2(0, -30),
			Gfx.GOLD, 18, 0.9)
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
	if sim.winner >= 0 or (screen != "" and screen != "pause"):
		return
	paused = not paused
	_play("click", -6.0)
	_show_screen("pause" if paused else "")


func _on_quit_to_menu() -> void:
	_play("click", -6.0)
	_set_sim(Sim.new(map_index))
	paused = true
	_show_screen("menu")


func _on_settings(back: String) -> void:
	settings_back = back
	_play("click", -6.0)
	_show_screen("settings")


func _on_map_button(index: int) -> void:
	map_index = index
	_play("click", -6.0)
	# Show the picked map behind the menu, unless a game is paused mid-way.
	if sim.time == 0.0 or sim.winner >= 0:
		_set_sim(Sim.new(map_index))


func _on_difficulty(d: String) -> void:
	difficulty = d
	_play("click", -6.0)


func _on_game_over(winner: int) -> void:
	over_win = winner == me.id
	over_time = 0.0
	over_stats = {
		"time": "%d:%02d" % [int(sim.time) / 60, int(sim.time) % 60],
		"rows": [
			["Troops sent", me.troops_sent, foe.troops_sent],
			["Towers built", me.towers_built, foe.towers_built],
			["Kills", me.kills, foe.kills],
			["Gold earned", me.gold_earned, foe.gold_earned],
		],
	}
	confetti.clear()
	if over_win:
		var colors := [Gfx.GOLD, Gfx.YOU, Gfx.GO, Gfx.FOE, Color.WHITE]
		for i in 90:
			confetti.append({"x": randf(), "y": randf_range(-1.2, 0.0),
				"v": randf_range(0.12, 0.3), "rot": randf() * TAU, "spin": randf_range(-6, 6),
				"sway": randf() * TAU, "c": colors[i % colors.size()],
				"s": randf_range(6.0, 11.0)})
	_play("win" if over_win else "lose")
	floaters.clear()
	_show_screen("over")


# --- Drawing: world ------------------------------------------------------------

func _draw() -> void:
	for s in sim.sides:
		_draw_lane(s)
	for s in sim.sides:
		for d in s.decor:
			_shadow(self, d.pos + Vector2(5, 7), d.radius * 0.9)
		for d in s.decor:
			var k: float = d.scale * 0.5
			_spr(self, tex[d.kind], d.pos, d.angle, k, DECOR_TINT.get(d.kind, Color.WHITE))
	for s in sim.sides:
		_draw_base(s)
	for s in sim.sides:
		for t in s.towers:
			_draw_tower(s, t)
	for s in sim.sides:
		for t in s.troops:
			_draw_troop(s, t)
	_draw_effects()
	_draw_hover()
	for f in floaters:
		if f.hud:
			continue
		var k: float = f.ttl / f.max
		var c: Color = f.color
		c.a = minf(1.0, k * 2.0)
		Gfx.text(self, f.pos + Vector2(0, -(1.0 - k) * 26.0), f.text, f.size, c, Gfx.title_font,
			HORIZONTAL_ALIGNMENT_CENTER)
	if bad_spot_time > 0.0:
		var c := Color(Gfx.BAD, bad_spot_time * 2.0)
		draw_line(bad_spot + Vector2(-10, -10), bad_spot + Vector2(10, 10), c, 5)
		draw_line(bad_spot + Vector2(-10, 10), bad_spot + Vector2(10, -10), c, 5)


func _lane_rects(s: Side, grow: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var pts := s.lane.points
	for i in pts.size() - 1:
		out.append(Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1]).grow(grow))
	return out


func _draw_lane(s: Side) -> void:
	var half := Balance.PATH_WIDTH / 2.0
	# Lanes are straight horizontal and vertical pieces, so each layer is a
	# set of overlapping rectangles: shadow, edge, then a fill that gets
	# lighter toward the middle (a soft inner shadow).
	for r in _lane_rects(s, half + 6.0):
		draw_rect(Rect2(r.position + Vector2(0, 4), r.size), Color(0, 0, 0, 0.16))
	var layers := [[half + 3.0, Color("7a4e25")], [half, Color("8f6235")],
		[half - 2.0, Color("a1733f")], [half - 4.5, Color("ae7f49")], [half - 7.0, Color("b98a52")]]
	for layer in layers:
		for r in _lane_rects(s, layer[0]):
			draw_rect(r, layer[1])
	if pebbles_for != sim:
		pebbles_for = sim
		pebbles.clear()
	if not pebbles.has(s.id):
		pebbles[s.id] = _make_pebbles(s)
	for p in pebbles[s.id]:
		draw_circle(p.pos, p.r, p.c)
	_draw_spawn(s)


func _make_pebbles(s: Side) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.map_index * 7 + s.id + 1
	var out := []
	for r in _lane_rects(s, Balance.PATH_WIDTH / 2.0 - 5.0):
		var n := int(r.get_area() / 260.0)
		for i in n:
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			var dark := rng.randf() < 0.65
			out.append({"pos": p, "r": rng.randf_range(1.0, 2.4),
				"c": Color(0.42, 0.28, 0.14, 0.45) if dark else Color(0.86, 0.72, 0.5, 0.6)})
	return out


## Spawn gate: two stone posts and a dark opening, with chevrons marching
## into the lane.
func _draw_spawn(s: Side) -> void:
	var p0 := s.lane.points[0]
	var dir := (s.lane.points[1] - p0).normalized()
	var side := dir.orthogonal()
	var w := Balance.PATH_WIDTH / 2.0 + 4.0
	var back := p0 - dir * 6.0
	draw_colored_polygon(PackedVector2Array([back + side * w, back - side * w,
		back - side * w + dir * 14.0, back + side * w + dir * 14.0]), Color(0.1, 0.08, 0.06, 0.55))
	var tint := Gfx.YOU if sim.opponent(s) == me else Gfx.FOE
	draw_line(back + side * (w + 2), back - side * (w + 2), Color(tint.darkened(0.3)), 6.0)
	for k in [-1.0, 1.0]:
		var post: Vector2 = back + side * w * k
		_shadow(self, post + Vector2(3, 4), 8.0)
		draw_rect(Rect2(post - Vector2(8, 8), Vector2(16, 16)), Gfx.INK)
		draw_rect(Rect2(post - Vector2(6, 6), Vector2(12, 12)), Color("8a96a8"))
		draw_rect(Rect2(post - Vector2(6, 6), Vector2(12, 4)), Color("b4bfcd"))
	for i in 3:
		var ph := fmod(anim * 1.4 - i * 0.33 + 3.0, 1.0)
		var c := back + dir * (18.0 + i * 14.0)
		Gfx.chevron(self, c, dir, 7.0, Color(1, 1, 1, 0.55 * sin(ph * PI)), 3.5)
	if not s.queue.is_empty():
		var b := back - side * (w + 14.0) + dir * 4.0
		draw_circle(b, 13.0, Gfx.INK)
		draw_circle(b, 11.0, tint)
		Gfx.text(self, Vector2(b.x, Gfx.baseline(b.y, 15)), "+%d" % s.queue.size(), 15,
			Color.WHITE, null, HORIZONTAL_ALIGNMENT_CENTER, 3)


## Base: a stone keep on a team-colored pad, an HP ring and a team flag.
func _draw_base(s: Side) -> void:
	var b := s.base_pos()
	var team := Gfx.YOU if s == me else Gfx.FOE
	_shadow(self, b + Vector2(4, 7), 34.0)
	draw_circle(b, 36.0, Gfx.INK)
	draw_arc(b, 33.0, 0, TAU, 48, Color(0, 0, 0, 0.45), 5.0, true)
	var frac := clampf(float(s.lives) / Balance.START_LIVES, 0.0, 1.0)
	var ring := team.lightened(0.15) if frac > 0.3 else Gfx.BAD
	draw_arc(b, 33.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, ring, 5.0, true)
	draw_circle(b, 29.0, team.darkened(0.2))
	_spr(self, tex.base_tile, b, 0.0, 0.42)
	Gfx.text(self, Vector2(b.x, Gfx.baseline(b.y, 24, Gfx.title_font)), str(s.lives), 24,
		Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 6)
	# Flag on the side away from the field edge.
	var fx := 26.0 if b.x < Sim.WORLD.x / 2.0 else -26.0
	var pole := b + Vector2(fx, -14)
	draw_line(pole + Vector2(1, 2), pole + Vector2(1, -34), Color(0, 0, 0, 0.3), 3.0)
	draw_line(pole, pole + Vector2(0, -36), Color("4a3a2a"), 3.0)
	var top := pole + Vector2(0, -35)
	var wave := sin(anim * 4.0 + b.x) * 2.0
	var dir := 1.0 if fx > 0 else -1.0
	var flag := PackedVector2Array([top, top + Vector2(22 * dir, 5 + wave), top + Vector2(0, 14)])
	draw_colored_polygon(flag, team)
	draw_polyline(PackedVector2Array([top, top + Vector2(22 * dir, 5 + wave), top + Vector2(0, 14)]),
		team.darkened(0.35), 1.5, true)


func _team_of_tower(s: Side) -> Color:
	return Gfx.YOU if s == me else Gfx.FOE


func _draw_tower(s: Side, t: Dictionary) -> void:
	var spec := Balance.tower_stats(t.type, t.level)
	if t == selected_tower:
		draw_circle(t.pos, spec.range, Color(1, 1, 1, 0.1))
		draw_arc(t.pos, spec.range, 0, TAU, 72, Color(1, 1, 1, 0.7), 2.0, true)
	# Recoil: the turret kicks back a touch right after firing.
	var spec_cd: float = spec.cooldown
	var recoil := clampf((t.cooldown - spec_cd + 0.12) / 0.12, 0.0, 1.0)
	_tower_art(self, t.pos, t.type, 1.0, _team_of_tower(s), t.aim.angle() + PI / 2.0,
		recoil, 1.0, t == selected_tower)
	if t.level > 1:
		Gfx.pips(self, t.pos + Vector2(0, 25), t.level, Balance.MAX_LEVEL, 3.0, 8.0)


## A tower as drawn on the field, on buttons and in the upgrade panel:
## shadow, team-colored pad, stone base and turret.
func _tower_art(ci: CanvasItem, c: Vector2, type: String, k: float, team: Color,
		angle := 0.0, recoil := 0.0, alpha := 1.0, glow := false, dim := 1.0) -> void:
	if alpha >= 1.0:
		_shadow(ci, c + Vector2(3, 5) * k, 21.0 * k)
	if glow:
		ci.draw_circle(c, 25.0 * k, Color(Gfx.GOLD, 0.9))
	# Team-colored pad with a bevel, then a small stone ring under the turret.
	ci.draw_circle(c, 23.0 * k, Color(Gfx.INK, alpha))
	ci.draw_circle(c, 21.0 * k, Color(team.darkened(0.3) * dim, alpha))
	ci.draw_circle(c + Vector2(0, -1.5) * k, 19.0 * k, Color(team * dim, alpha))
	ci.draw_arc(c, 17.0 * k, PI * 1.08, PI * 1.62, 12, Color(1, 1, 1, 0.4 * alpha), 2.5 * k, true)
	var white := Color(dim, dim, dim, alpha)
	_spr(ci, tex.tower_base, c, 0.0, TOWER_BASE_SCALE * k, Color(0.85 * dim, 0.87 * dim, 0.9 * dim, alpha))
	var turret := white
	if type == "frost":
		turret = Color(0.78 * dim, 0.95 * dim, 1.0 * dim, alpha)
	var dir := Vector2.UP.rotated(angle)
	_spr(ci, tex[type], c - dir * recoil * 3.0 * k, angle,
		(TOWER_TURRET_SCALE - recoil * 0.03) * k, turret)


func _draw_troop(s: Side, t: Dictionary) -> void:
	var art: Dictionary = TROOP_ART[t.type]
	var owner := sim.opponent(s)  # Troops on a lane belong to the other side.
	var team := Gfx.YOU if owner == me else Gfx.FOE
	var ahead := s.lane.position_at(t.dist + 4.0)
	var angle: float = (ahead - t.pos).angle() + art.turn
	var size: float = Balance.TROOPS[t.type].size
	_shadow(self, t.pos + Vector2(3, 5), size + 3.0)
	draw_circle(t.pos, size + 5.0, Color(team, 0.35))
	draw_arc(t.pos, size + 5.0, 0, TAU, 24, Color(team, 0.8), 2.0, true)
	var flash: float = t.get("flash", 0.0)
	if outline.has(art.tex):
		_spr(self, outline[art.tex], t.pos, angle, art.scale, team)
	var c := Color.WHITE
	if t.slow_time > 0.0:
		c = Color(0.65, 0.9, 1.0)
	if flash > 0.04:  # A 0.06s white hit flash.
		c = Color(2.2, 2.2, 2.2)
	_spr(self, tex[art.tex], t.pos, angle, art.scale, c)
	if t.type == "medic":
		var m: Vector2 = t.pos + Vector2(size * 0.7, -size * 0.7)
		draw_circle(m, 5.5, Color.WHITE)
		draw_rect(Rect2(m - Vector2(3.5, 1.2), Vector2(7, 2.4)), Gfx.FOE)
		draw_rect(Rect2(m - Vector2(1.2, 3.5), Vector2(2.4, 7)), Gfx.FOE)
	if t.slow_time > 0.0:
		draw_arc(t.pos, size + 7.0, 0, TAU, 20, Color(0.7, 0.95, 1.0, 0.7), 2.0, true)
	if t.hp < t.max_hp:
		var w := size * 2.0 + 8.0
		var top: Vector2 = t.pos + Vector2(-w / 2.0, -size - 12)
		var frac: float = clampf(t.hp / t.max_hp, 0.0, 1.0)
		var hp_col := Gfx.GO if frac > 0.5 else (Gfx.GOLD if frac > 0.25 else Gfx.BAD)
		Gfx.rounded(self, Rect2(top - Vector2(1, 1), Vector2(w + 2, 6)), Color(Gfx.INK, 0.85), 3)
		Gfx.rounded(self, Rect2(top, Vector2(maxf(w * frac, 2.0), 4)), hp_col, 2)


func _draw_effects() -> void:
	for e in sim.effects:
		var k: float = e.ttl / e.max
		match e.kind:
			"shot":
				var p: Vector2 = e.pos.lerp(e.from, clampf(k, 0.0, 1.0))
				var dir: Vector2 = (e.pos - e.from).normalized()
				if e.tower == "sniper":
					draw_line(p - dir * 26.0, p, Color(1, 1, 1, 0.35), 2.0, true)
					_spr(self, tex.rocket, p, dir.angle() + PI / 2.0, 0.26)
				else:
					draw_line(p - dir * 12.0, p, Color(1.0, 0.85, 0.35, 0.55), 4.0, true)
					draw_line(p - dir * 7.0, p, Color(1.0, 0.95, 0.7), 2.0, true)
					draw_circle(p, 2.5, Color(1, 1, 0.85))
			"boom":
				_spr(self, tex.blast, e.pos, k * 2.0, e.radius / 64.0 * (1.2 - k * 0.4),
					Color(1, 0.75, 0.4, k))
				_spr(self, tex.fire, e.pos, 0.0, 0.25, Color(1, 1, 1, k))
			"frost":
				draw_circle(e.pos, e.radius * (1.1 - k * 0.3), Color(0.6, 0.9, 1.0, k * 0.35))
				_spr(self, tex.spark, e.pos, k * 3.0, 0.3, Color(0.8, 0.95, 1.0, k))
			"bounty":
				var c := Color(Gfx.GOLD, k) if e.side == me.id else Color(1, 1, 1, k * 0.4)
				Gfx.text(self, e.pos + Vector2(0, -16 - (1.0 - k) * 22), "+%d" % e.amount, 16, c,
					Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 4)
			"hit_base":
				draw_arc(e.pos, 36 + (1.0 - k) * 30, 0, TAU, 40, Color(Gfx.BAD, k), 5, true)
			"heal":
				draw_arc(e.pos, e.radius * (1.0 - k * 0.4), 0, TAU, 32, Color(0.5, 1, 0.5, k * 0.6), 2.0, true)
				Gfx.text(self, e.pos + Vector2(0, -12 - (1.0 - k) * 12), "+", 20,
					Color(0.6, 1, 0.6, k), Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 3)
			"death":
				# Dust puff and debris.
				var r: float = e.size * (1.2 + (1.0 - k) * 1.4)
				draw_circle(e.pos, r, Color(0.85, 0.8, 0.7, k * 0.35))
				_spr(self, tex.debris, e.pos, k, (e.size / 28.0) * (1.4 - k * 0.6),
					Color(0.35, 0.3, 0.25, k))
			"build":
				draw_circle(e.pos, 16.0 + (1.0 - k) * 18.0, Color(0.9, 0.85, 0.7, k * 0.3))
				draw_arc(e.pos, 14.0 + (1.0 - k) * 22.0, 0, TAU, 24, Color(1, 1, 1, k), 3.0, true)
			"upgrade":
				_spr(self, tex.spark, e.pos + Vector2(0, -10 - (1.0 - k) * 14), 0.0, 0.4,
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
	var c := Color(0.55, 1, 0.55) if ok else Color(1, 0.4, 0.4)
	draw_circle(hover, spec.range, Color(c, 0.1))
	draw_arc(hover, spec.range, 0, TAU, 72, Color(c, 0.7), 2.0, true)
	_tower_art(self, hover, build_type, 1.0, Gfx.YOU if ok else Gfx.BAD, 0.0, 0.0, 0.6)


func _spr(ci: CanvasItem, t: Texture2D, pos: Vector2, angle: float, scale: float,
		mod := Color.WHITE) -> void:
	ci.draw_set_transform(pos, angle, Vector2(scale, scale))
	ci.draw_texture(t, -t.get_size() / 2.0, mod)
	ci.draw_set_transform(Vector2.ZERO)


func _shadow(ci: CanvasItem, pos: Vector2, r: float, a := 0.28) -> void:
	ci.draw_set_transform(pos, 0.0, Vector2(1.0, 0.62))
	ci.draw_circle(Vector2.ZERO, r, Color(0, 0, 0, a))
	ci.draw_set_transform(Vector2.ZERO)


# --- Drawing: HUD --------------------------------------------------------------

func _draw_hud() -> void:
	if sim == null:
		return
	_draw_top_bar()
	_draw_dial()
	_draw_tray()
	_draw_pill()
	if screen != "":
		return
	for c in coins:
		var k: float = clampf((c.t - c.delay) / 0.55, 0.0, 1.0)
		if c.t < c.delay:
			continue
		var from := Vector2(640, 27)
		var mid := from.lerp(gold_chip, 0.5) + Vector2(c.seed * 30.0, 46.0 + c.seed * 20.0)
		var p := from.lerp(mid, k).lerp(mid.lerp(gold_chip, k), k)
		Gfx.coin(hud, p, 7.0 * (1.0 - k * 0.3), 1.0 - maxf(0.0, k - 0.8) * 5.0)
	for f in floaters:
		if not f.hud:
			continue
		var k: float = 1.0 - f.ttl / f.max
		var c: Color = f.color
		c.a = clampf((1.0 - k) * 2.5, 0.0, 1.0)
		Gfx.text(hud, f.pos + Vector2(0, -24.0 * k), f.text, f.size, c, Gfx.title_font,
			HORIZONTAL_ALIGNMENT_CENTER, 5)


func _draw_top_bar() -> void:
	var y := 6.0
	var h := 36.0
	var cy := y + h / 2.0
	var chip := Color(Gfx.SLATE, 0.86)
	# Left: you. Name, lives, gold (the hero number), income per drop.
	var x := 10.0
	x = _name_chip(Vector2(x, y), "You", Gfx.YOU, false) + 6.0
	x = _lives_chip(Vector2(x, y), me.lives, Gfx.YOU, true) + 6.0
	var gold_txt := str(me.gold)
	var gw := maxf(Gfx.width(gold_txt, 26, Gfx.title_font), 44.0)
	var r := Rect2(x, y, 42.0 + gw + 14.0, h)
	Gfx.panel(hud, r, chip, 8, Gfx.YOU)
	Gfx.coin(hud, Vector2(x + 20, cy - 1), 11.0)
	Gfx.text(hud, Vector2(x + 38, Gfx.baseline(cy - 1, 26, Gfx.title_font)), gold_txt, 26,
		Gfx.GOLD, Gfx.title_font)
	gold_chip = Vector2(x + 38 + gw / 2.0, cy)
	x = r.end.x + 6.0
	r = _income_chip(Vector2(x, y), me.income, Gfx.YOU, false)
	income_chip = r.get_center()
	# Right: the computer, mirrored.
	x = Sim.WORLD.x - 10.0
	x = _name_chip(Vector2(x, y), "%s AI" % ai.style.capitalize(), Gfx.FOE, true) - 6.0
	x = _lives_chip(Vector2(x, y), foe.lives, Gfx.FOE, false, true) - 6.0
	_income_chip(Vector2(x, y), foe.income, Gfx.FOE, true)


## Chips return their far edge so the next one can sit beside them.
## right=true grows the chip leftward from x.
func _name_chip(at: Vector2, label: String, team: Color, right: bool) -> float:
	var w := Gfx.width(label, 18) + 28.0
	var r := Rect2(at.x - w if right else at.x, at.y, w, 36.0)
	Gfx.panel(hud, r, team.darkened(0.12), 8, team.darkened(0.45))
	Gfx.text(hud, Vector2(r.get_center().x, Gfx.baseline(r.get_center().y - 1, 18)), label, 18,
		Color.WHITE, null, HORIZONTAL_ALIGNMENT_CENTER, 4)
	return r.position.x if right else r.end.x


func _lives_chip(at: Vector2, lives: int, team: Color, ours: bool, right := false) -> float:
	var txt := str(lives)
	var w := 40.0 + maxf(Gfx.width(txt, 24, Gfx.title_font), 26.0) + 12.0
	var r := Rect2(at.x - w if right else at.x, at.y, w, 36.0)
	Gfx.panel(hud, r, Color(Gfx.SLATE, 0.86), 8, team)
	var cy := r.get_center().y - 1
	var hurt := ours and hurt_time > 0.0
	var pulse := sin(clampf(hurt_time / 0.6, 0.0, 1.0) * PI) if hurt else 0.0
	Gfx.heart(hud, Vector2(r.position.x + 20, cy), 10.0 * (1.0 + pulse * 0.25), Gfx.BAD)
	var col := Gfx.BAD if hurt or lives <= 5 else Gfx.TEXT
	var tp := Vector2(r.position.x + 36, cy)
	hud.draw_set_transform(tp, 0.0, Vector2.ONE * (1.0 + pulse * 0.3))
	Gfx.text(hud, Vector2(0, Gfx.baseline(0, 24, Gfx.title_font)), txt, 24, col, Gfx.title_font)
	hud.draw_set_transform(Vector2.ZERO)
	return r.position.x if right else r.end.x


func _income_chip(at: Vector2, income: int, team: Color, right: bool) -> Rect2:
	var num := "+%d" % income
	var nw := Gfx.width(num, 22, Gfx.title_font)
	var w := 14.0 + nw + 4.0 + Gfx.width("/drop", 15) + 12.0
	var r := Rect2(at.x - w if right else at.x, at.y, w, 36.0)
	Gfx.panel(hud, r, Color(Gfx.SLATE, 0.86), 8, team)
	var by := Gfx.baseline(r.get_center().y - 1, 22, Gfx.title_font)
	Gfx.text(hud, Vector2(r.position.x + 14, by), num, 22, Gfx.GO, Gfx.title_font)
	Gfx.text(hud, Vector2(r.position.x + 18 + nw, by - 1), "/drop", 15, Gfx.MUTED, null,
		HORIZONTAL_ALIGNMENT_LEFT, 3)
	return r


## Gold drop dial: a coin with the seconds left, ringed by a countdown arc.
func _draw_dial() -> void:
	var c := Vector2(640, 28)
	var punch := sin(clampf(drop_punch / 0.3, 0.0, 1.0) * PI) * 0.25
	hud.draw_circle(c + Vector2(0, 3), 27.0, Color(0, 0, 0, 0.3))
	hud.draw_circle(c, 27.0, Color(Gfx.SLATE, 0.92))
	hud.draw_arc(c, 22.0, 0, TAU, 48, Color(1, 1, 1, 0.1), 5.0, true)
	var frac := 1.0 - clampf(sim.drop_timer / Balance.DROP_INTERVAL, 0.0, 1.0)
	if frac > 0.0:
		hud.draw_arc(c, 22.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, Gfx.GOLD, 5.0, true)
	var r := 16.0 * (1.0 + punch)
	Gfx.coin(hud, c, r)
	var secs := str(int(ceilf(sim.drop_timer)))
	var size := int(20 * (1.0 + punch))
	Gfx.text(hud, Vector2(c.x, Gfx.baseline(c.y, size, Gfx.title_font)), secs, size,
		Color("5a3c00"), Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)


func _draw_tray() -> void:
	var labels := ["Build", "Send", ""]
	for i in tray_groups.size():
		var g: Rect2 = tray_groups[i]
		if labels[i] != "":
			var tw := Gfx.width(labels[i], 15) + 20.0
			var tab := Rect2(g.position.x + 10, g.position.y - 21, tw, 28)
			Gfx.panel(hud, tab, Gfx.SLATE, 7, Color(0, 0, 0, 0), 0)
			Gfx.text(hud, Vector2(tab.position.x + 10, g.position.y - 4), labels[i], 15,
				Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
		Gfx.panel(hud, g, Gfx.SLATE, 10)


## One dark pill above the tray for hints and short messages. Hints point
## at the button they are about.
func _draw_pill() -> void:
	if screen != "":
		return
	var msg := ""
	var alpha := 1.0
	var icon := Gfx.GOLD
	var target := -1.0
	if toast_time > 0.0:
		msg = toast
		alpha = clampf(toast_time * 4.0, 0.0, 1.0)
		icon = Gfx.BAD if toast_bad else Gfx.YOU
	else:
		alpha = _hint_alpha()
		if alpha > 0.0:
			msg = HINTS[hint_step]
			target = _hint_target_x()
	if msg == "" or alpha <= 0.0:
		return
	alpha = snappedf(alpha, 0.05)
	var w := Gfx.width(msg, 17) + 62.0
	var cx := target if target >= 0.0 else Sim.WORLD.x / 2.0
	var x := clampf(cx - w / 2.0, 10.0, Sim.WORLD.x - 10.0 - w)
	var r := Rect2(x, 572, w, 42)
	# Don't cover our own base or the spot being built on.
	var avoid: Array[Rect2] = [Rect2(me.base_pos() - Vector2(46, 46), Vector2(92, 92))]
	if pending_spot != null:
		avoid.append(Rect2(pending_spot - Vector2(30, 30), Vector2(60, 60)))
	if bad_spot_time > 0.0:
		avoid.append(Rect2(bad_spot - Vector2(20, 20), Vector2(40, 40)))
	for b in avoid:
		if r.intersects(b):
			if b.end.x + 6.0 + w <= Sim.WORLD.x - 10.0:
				r.position.x = b.end.x + 6.0
			elif b.position.x - 6.0 - w >= 10.0:
				r.position.x = b.position.x - 6.0 - w
	x = r.position.x
	var bg := Color(Gfx.SLATE, 0.93 * alpha)
	Gfx.panel(hud, r, bg, 21, Color(0, 0, 0, 0), 6)
	if target >= x + 20.0 and target <= r.end.x - 20.0:
		var bx := clampf(target, x + 24, r.end.x - 24)
		hud.draw_colored_polygon(PackedVector2Array([Vector2(bx - 11, r.end.y - 1),
			Vector2(bx + 11, r.end.y - 1), Vector2(target, r.end.y + 11)]), bg)
	var cy := r.get_center().y
	hud.draw_circle(Vector2(x + 23, cy), 12.0, Color(icon, alpha))
	var mark := "!" if target >= 0.0 or toast_bad else "i"
	Gfx.text(hud, Vector2(x + 23, Gfx.baseline(cy, 18, Gfx.title_font)), mark, 18,
		Color(Gfx.INK, alpha), Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)
	Gfx.text(hud, Vector2(x + 44, Gfx.baseline(cy, 17)), msg, 17, Color(Gfx.TEXT, alpha), null,
		HORIZONTAL_ALIGNMENT_LEFT, 0)


# --- Buttons -------------------------------------------------------------------

## Kenney UI Pack button images as 9-slice boxes.
func _style(name: String) -> StyleBoxTexture:
	if styles.has(name):
		return styles[name]
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/%s.png" % name)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		sb.set_texture_margin(side, 12)
	styles[name] = sb
	return sb


## A button whose look is drawn by `paint(b, rect, state)`: state has
## down (held), hover and lift. Text and theme boxes are not used, so every
## button in the game shares one look.
func _button(parent: Control, r: Rect2, paint: Callable) -> Button:
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.custom_minimum_size = r.size
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, empty)
	b.draw.connect(func(): paint.call(b, _button_state(b)))
	parent.add_child(b)
	return b


func _button_state(b: Button) -> Dictionary:
	var mode := b.get_draw_mode()
	var held := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	if b.toggle_mode:
		held = false
	return {"down": held, "hover": mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED,
		"on": b.toggle_mode and b.button_pressed}


## Draws a Kenney box filling the button and returns the content rect
## (above the box's 4px "depth" edge, shifted when held or lifted).
func _paint_box(b: Button, style: String, st: Dictionary, lift := 0.0, outline_col := Color(0, 0, 0, 0)) -> Rect2:
	var r := Rect2(Vector2.ZERO, b.size)
	r.position.y -= lift
	if outline_col.a > 0.0:
		Gfx.rounded(b, r.grow(3), outline_col, 9)
	var sb := _style(style)
	if st.down:
		r.position.y += 3
		r.size.y -= 3
		if style in ["button_blue", "button_grey"]:
			sb = _style(style + "_pressed")
	b.draw_style_box(sb, r)
	if st.hover and not st.down:
		Gfx.rounded(b, r.grow(-2), Color(1, 1, 1, 0.08), 6)
	var content := r
	if not st.down:
		content.size.y -= 4
	return content


func _paint_tower_button(b: Button, st: Dictionary, type: String) -> void:
	var cost := sim.tower_cost(me, type)
	var afford := me.gold >= cost
	var on: bool = st.on
	var r := _paint_box(b, "button_grey", st, 4.0 if on else 0.0, Gfx.GOLD if on else Color(0, 0, 0, 0))
	var icon_c := Vector2(r.position.x + 24, r.get_center().y)
	_tower_art(b, icon_c, type, 0.76, Gfx.YOU, 0.0, 0.0, 1.0, false, 1.0 if afford else 0.55)
	var tx := r.position.x + 45
	Gfx.text(b, Vector2(tx, r.position.y + 23), Balance.TOWERS[type].name, 15, Gfx.INK, null,
		HORIZONTAL_ALIGNMENT_LEFT, 0)
	_cost(b, Vector2(tx, r.position.y + 42), cost, afford)
	if not afford:
		_progress(b, r, float(me.gold) / cost)


func _paint_troop_button(b: Button, st: Dictionary, type: String) -> void:
	var spec: Dictionary = Balance.TROOPS[type]
	var afford: bool = me.gold >= spec.cost
	var r := _paint_box(b, "button_blue", st)
	var art: Dictionary = TROOP_ART[type]
	var icon_c := Vector2(r.position.x + 25, r.get_center().y)
	b.draw_circle(icon_c, 19.0, Color(Gfx.INK, 0.28))
	var dim := 1.0 if afford else 0.55
	_spr(b, tex[art.tex], icon_c, -PI / 2.0 + art.turn, art.icon, Color(dim, dim, dim))
	var tx := r.position.x + 49
	Gfx.text(b, Vector2(tx, r.position.y + 23), spec.name, 15, Color.WHITE, null,
		HORIZONTAL_ALIGNMENT_LEFT, 4)
	_cost(b, Vector2(tx, r.position.y + 42), spec.cost, afford)
	# Income chip: how much this troop adds to every future drop.
	var chip_txt := "+%d" % spec.income
	var cw := Gfx.width(chip_txt, 15, Gfx.title_font) + 12.0
	var chip := Rect2(r.end.x - cw - 7, r.position.y + 32, cw, 20)
	Gfx.rounded(b, chip, Gfx.GO.darkened(0.15), 10)
	Gfx.text(b, Vector2(chip.get_center().x, Gfx.baseline(chip.get_center().y, 15, Gfx.title_font)),
		chip_txt, 15, Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 3)
	if not afford:
		_progress(b, r, float(me.gold) / spec.cost)


func _cost(ci: CanvasItem, at: Vector2, cost: int, afford: bool) -> void:
	Gfx.coin(ci, at + Vector2(7, 0), 7.0)
	Gfx.text(ci, Vector2(at.x + 17, Gfx.baseline(at.y, 18, Gfx.title_font)), str(cost), 18,
		Color.WHITE if afford else Gfx.BAD, Gfx.title_font, HORIZONTAL_ALIGNMENT_LEFT, 4)


## Thin bar along the bottom of an unaffordable button: how close you are.
func _progress(ci: CanvasItem, r: Rect2, frac: float) -> void:
	var bar := Rect2(r.position.x + 8, r.end.y - 7, r.size.x - 16, 4)
	Gfx.rounded(ci, bar, Color(Gfx.INK, 0.55), 2)
	bar.size.x *= clampf(frac, 0.0, 1.0)
	if bar.size.x >= 2.0:
		Gfx.rounded(ci, bar, Gfx.GOLD, 2)


func _paint_util(b: Button, st: Dictionary, kind: String) -> void:
	var on := kind == "fast" and speed == 2
	var r := _paint_box(b, "button_grey", st, 0.0, Gfx.GOLD if on else Color(0, 0, 0, 0))
	var c := Vector2(r.get_center().x, r.position.y + 22)
	match kind:
		"fast":
			Gfx.fast(b, c, 11.0, Color("b8860b") if on else Gfx.INK)
		"menu":
			Gfx.bars(b, c, 11.0, Gfx.INK)
	var label := "2x" if on else ("Fast" if kind == "fast" else "Menu")
	Gfx.text(b, Vector2(c.x, r.position.y + 50), label, 14, Gfx.INK, null,
		HORIZONTAL_ALIGNMENT_CENTER, 0)


## Generic action button: Kenney box with a centered label (and optional coin cost).
func _paint_action(b: Button, st: Dictionary, style: String, label: String, size := 22,
		title := true) -> void:
	var r := _paint_box(b, style, st)
	var f := Gfx.title_font if title else Gfx.body_font
	var dark := style == "button_grey"
	Gfx.text(b, Vector2(r.get_center().x, Gfx.baseline(r.get_center().y, size, f)), label, size,
		Gfx.INK if dark else Color.WHITE, f, HORIZONTAL_ALIGNMENT_CENTER, 0 if dark else 5)


# --- HUD nodes -----------------------------------------------------------------

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = Gfx.body_font
	th.default_font_size = 17
	th.set_color("font_color", "Label", Gfx.TEXT)
	var track := StyleBoxFlat.new()
	track.bg_color = Gfx.SLATE_HI.darkened(0.2)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	th.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Gfx.GOLD
	fill.set_corner_radius_all(6)
	th.set_stylebox("grabber_area", "HSlider", fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := _knob_texture(30, Color.WHITE)
	th.set_icon("grabber", "HSlider", knob)
	th.set_icon("grabber_highlight", "HSlider", _knob_texture(30, Color("fff3c4")))
	return th


func _knob_texture(d: int, fill: Color) -> Texture2D:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := Vector2(d, d) / 2.0
	for y in d:
		for x in d:
			var dist := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(c)
			var a := clampf(d / 2.0 - dist, 0.0, 1.0)
			var col := Gfx.INK if dist > d / 2.0 - 3.0 else fill
			img.set_pixel(x, y, Color(col, a))
	return ImageTexture.create_from_image(img)


func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	ui.add_child(root)

	# The HUD sits on the world rect (not the window), so on other aspect
	# ratios it stays next to the battlefield.
	hud = Control.new()
	hud.size = Sim.WORLD
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	root.add_child(hud)

	var widths := [PAD * 2 + TOWER_W * 4 + GAP * 3, PAD * 2 + TROOP_W * 5 + GAP * 4,
		PAD * 2 + UTIL_W * 2 + GAP]
	var total: float = widths[0] + widths[1] + widths[2] + GUTTER * 2
	var gx := floorf((Sim.WORLD.x - total) / 2.0)
	for w in widths:
		tray_groups.append(Rect2(gx, TRAY_Y - PAD, w, BTN_H + PAD * 2))
		gx += w + GUTTER

	var group := ButtonGroup.new()
	var x := tray_groups[0].position.x + PAD
	for type in Balance.TOWERS:
		var b := _button(hud, Rect2(x, TRAY_Y, TOWER_W, BTN_H),
			func(bb, st): _paint_tower_button(bb, st, type))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = type == build_type
		b.pressed.connect(_on_tower_button.bind(type))
		tower_buttons[type] = b
		x += TOWER_W + GAP
	x = tray_groups[1].position.x + PAD
	for type in Balance.TROOPS:
		var b := _button(hud, Rect2(x, TRAY_Y, TROOP_W, BTN_H),
			func(bb, st): _paint_troop_button(bb, st, type))
		b.pressed.connect(_on_troop_button.bind(type))
		troop_buttons[type] = b
		x += TROOP_W + GAP
	x = tray_groups[2].position.x + PAD
	btn_speed = _button(hud, Rect2(x, TRAY_Y, UTIL_W, BTN_H),
		func(bb, st): _paint_util(bb, st, "fast"))
	btn_speed.pressed.connect(_on_speed)
	btn_pause = _button(hud, Rect2(x + UTIL_W + GAP, TRAY_Y, UTIL_W, BTN_H),
		func(bb, st): _paint_util(bb, st, "menu"))
	btn_pause.pressed.connect(_on_pause)

	_build_tower_panel()
	_build_overlay(root)


## Upgrade / sell popover that points at the selected tower.
func _build_tower_panel() -> void:
	tower_panel = Control.new()
	tower_panel.size = Vector2(292, 168)
	tower_panel.visible = false
	tower_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tower_panel.draw.connect(_draw_tower_panel)
	hud.add_child(tower_panel)
	btn_upgrade = _button(tower_panel, Rect2(12, 108, 129, 48), _paint_upgrade)
	btn_upgrade.pressed.connect(_on_upgrade)
	btn_sell = _button(tower_panel, Rect2(151, 108, 129, 48), _paint_sell)
	btn_sell.pressed.connect(_on_sell)


func _draw_tower_panel() -> void:
	var t = selected_tower
	if t == null:
		return
	var tp := tower_panel
	var bg := Gfx.SLATE
	Gfx.panel(tp, Rect2(Vector2.ZERO, tp.size), bg, 12, Color(0, 0, 0, 0), 8)
	var up := tower_panel_tip.y < 0.0
	Gfx.pointer(tp, tower_panel_tip, 24, up, bg)
	var spec: Dictionary = Balance.TOWERS[t.type]
	_tower_art(tp, Vector2(32, 32), t.type, 0.78, Gfx.YOU)
	Gfx.text(tp, Vector2(60, 40), spec.name, 26, Gfx.TEXT, Gfx.title_font)
	Gfx.pips(tp, Vector2(tp.size.x - 42, 30), t.level, Balance.MAX_LEVEL, 5.0, 14.0)
	var blurb: String = spec.blurb
	Gfx.text(tp, Vector2(16, 70), blurb[0].to_upper() + blurb.substr(1), 15, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
	var now := Balance.tower_stats(t.type, t.level)
	var maxed: bool = t.level >= Balance.MAX_LEVEL
	var nxt := now if maxed else Balance.tower_stats(t.type, t.level + 1)
	_stat(tp, Vector2(16, 95), "Dmg", now.damage, nxt.damage, maxed)
	_stat(tp, Vector2(151, 95), "Range", now.range, nxt.range, maxed)


func _stat(ci: CanvasItem, at: Vector2, label: String, a: float, b: float, maxed: bool) -> void:
	Gfx.text(ci, at, label, 15, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
	var x := at.x + Gfx.width(label, 15) + 6.0
	var s := "%d" % roundi(a)
	Gfx.text(ci, Vector2(x, at.y), s, 16, Gfx.TEXT, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
	if maxed:
		return
	x += Gfx.width(s, 16) + 4.0
	Gfx.text(ci, Vector2(x, at.y), "→", 16, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
	x += Gfx.width("→", 16) + 4.0
	Gfx.text(ci, Vector2(x, at.y), "%d" % roundi(b), 16, Gfx.GO, null, HORIZONTAL_ALIGNMENT_LEFT, 0)


func _paint_upgrade(b: Button, st: Dictionary) -> void:
	var t = selected_tower
	if t == null:
		return
	var cost := sim.upgrade_cost(t)
	if cost < 0:
		_paint_action(b, {"down": false, "hover": false, "on": false}, "button_grey", "Max level", 18)
		return
	var afford := me.gold >= cost
	var r := _paint_box(b, "button_green" if afford else "button_grey", st)
	var cx := r.get_center().x
	Gfx.text(b, Vector2(cx, r.position.y + 20), "Upgrade", 17,
		Color.WHITE if afford else Gfx.INK, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 4 if afford else 0)
	var cw := 17.0 + Gfx.width(str(cost), 18, Gfx.title_font)
	_cost(b, Vector2(cx - cw / 2.0, r.position.y + 33), cost, afford)


func _paint_sell(b: Button, st: Dictionary) -> void:
	if selected_tower == null:
		return
	var r := _paint_box(b, "button_red", st)
	var cx := r.get_center().x
	Gfx.text(b, Vector2(cx, r.position.y + 20), "Sell", 17, Color.WHITE, Gfx.title_font,
		HORIZONTAL_ALIGNMENT_CENTER, 4)
	var v := "+%d" % sim.sell_value(selected_tower)
	var cw := 17.0 + Gfx.width(v, 18, Gfx.title_font)
	Gfx.coin(b, Vector2(cx - cw / 2.0 + 7, r.position.y + 33), 7.0)
	Gfx.text(b, Vector2(cx - cw / 2.0 + 17, Gfx.baseline(r.position.y + 33, 18, Gfx.title_font)), v, 18,
		Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_LEFT, 4)


# --- Overlay screens -------------------------------------------------------------

const PAGE_SIZE := {
	"menu": Vector2(640, 540), "settings": Vector2(480, 400),
	"pause": Vector2(440, 330), "over": Vector2(600, 480),
}


func _build_overlay(root: Control) -> void:
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.draw.connect(_draw_overlay_bg)
	root.add_child(overlay)
	ov_panel = Control.new()
	ov_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	ov_panel.draw.connect(_draw_ov_panel)
	overlay.add_child(ov_panel)
	for name in PAGE_SIZE:
		var page := Control.new()
		page.size = PAGE_SIZE[name]
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov_panel.add_child(page)
		pages[name] = page

	# Menu: map cards, difficulty, Play.
	var menu: Control = pages.menu
	_gear_button(menu, Vector2(PAGE_SIZE.menu.x - 64, 16), "menu")
	var map_group := ButtonGroup.new()
	var cw := 108.0
	var cx := (PAGE_SIZE.menu.x - (cw * 5 + 10 * 4)) / 2.0
	for i in Maps.LIST.size():
		var b := _button(menu, Rect2(cx + i * (cw + 10), 222, cw, 96),
			func(bb, st): _paint_map_card(bb, st, i))
		b.toggle_mode = true
		b.button_group = map_group
		b.button_pressed = i == map_index
		b.pressed.connect(_on_map_button.bind(i))
		map_buttons.append(b)
	var diff_group := ButtonGroup.new()
	var dw := 136.0
	var dx := (PAGE_SIZE.menu.x - dw * 3 - 8) / 2.0 + 4
	for i in DIFFICULTIES.size():
		var d: String = DIFFICULTIES.keys()[i]
		var b := _button(menu, Rect2(dx + i * dw, 360, dw, 52),
			func(bb, st): _paint_segment(bb, st, d))
		b.toggle_mode = true
		b.button_group = diff_group
		b.button_pressed = d == difficulty
		b.pressed.connect(_on_difficulty.bind(d))
		diff_buttons[d] = b
	var play := _button(menu, Rect2((PAGE_SIZE.menu.x - 240) / 2.0, 436, 240, 68),
		func(bb, st): _paint_play(bb, st, "Play"))
	play.pressed.connect(func(): _new_game(difficulty))

	# Settings.
	var set_page: Control = pages.settings
	music_slider = _slider(set_page, Rect2(170, 96, 262, 40), music_volume)
	music_slider.value_changed.connect(_on_music_volume)
	sfx_slider = _slider(set_page, Rect2(170, 152, 262, 40), sfx_volume)
	sfx_slider.value_changed.connect(_on_sfx_volume)
	btn_mute = _button(set_page, Rect2(48, 216, 186, 56),
		func(bb, st): _paint_action(bb, st, "button_grey", "Unmute" if muted else "Mute all", 17, false))
	btn_mute.pressed.connect(_on_mute)
	var help := _button(set_page, Rect2(246, 216, 186, 56),
		func(bb, st): _paint_action(bb, st, "button_grey", "Show hints again", 17, false))
	help.pressed.connect(func():
		hints_done = false
		hint_step = 0
		hint_seen_step = -1
		_save_settings()
		_toast("Hints will show in your next game.", false, 2.0)
		_play("click"))
	var done := _button(set_page, Rect2(140, 306, 200, 60),
		func(bb, st): _paint_action(bb, st, "button_green", "Done", 26))
	done.pressed.connect(func():
		_play("click", -6.0)
		_show_screen(settings_back))

	# Pause.
	var pause: Control = pages.pause
	_gear_button(pause, Vector2(PAGE_SIZE.pause.x - 64, 16), "pause")
	var resume := _button(pause, Rect2((PAGE_SIZE.pause.x - 260) / 2.0, 140, 260, 68),
		func(bb, st): _paint_play(bb, st, "Resume"))
	resume.name = "Resume"
	resume.pressed.connect(_on_pause)
	var restart := _button(pause, Rect2(40, 232, 172, 56),
		func(bb, st): _paint_action(bb, st, "button_grey", "Restart", 20, false))
	restart.pressed.connect(func(): _new_game(difficulty))
	var quit := _button(pause, Rect2(228, 232, 172, 56),
		func(bb, st): _paint_action(bb, st, "button_grey", "Main menu", 20, false))
	quit.pressed.connect(_on_quit_to_menu)

	# Game over.
	var over: Control = pages.over
	var again := _button(over, Rect2(60, 384, 256, 68),
		func(bb, st): _paint_play(bb, st, "Play again"))
	again.pressed.connect(func(): _new_game(difficulty))
	var change := _button(over, Rect2(332, 390, 208, 58),
		func(bb, st): _paint_action(bb, st, "button_grey", "Change map", 20, false))
	change.pressed.connect(_on_quit_to_menu)


func _gear_button(parent: Control, at: Vector2, back: String) -> void:
	var g := _button(parent, Rect2(at, Vector2(48, 48)), func(bb, st):
		Gfx.rounded(bb, Rect2(Vector2.ZERO, bb.size), Gfx.SLATE_HI.lightened(0.1 if st.hover else 0.0), 12)
		Gfx.gear(bb, bb.size / 2.0 + Vector2(0, 1 if st.down else 0), 15.0, Gfx.TEXT))
	g.pressed.connect(_on_settings.bind(back))


func _slider(parent: Control, r: Rect2, value: float) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = value
	sl.position = r.position
	sl.size = r.size
	sl.focus_mode = Control.FOCUS_NONE
	parent.add_child(sl)
	return sl


func _paint_play(b: Button, st: Dictionary, label: String) -> void:
	var r := _paint_box(b, "button_green", st)
	var size := 30
	var w := Gfx.width(label, size, Gfx.title_font) + 34.0
	var x := r.get_center().x - w / 2.0
	var cy := r.get_center().y
	Gfx.play(b, Vector2(x + 11, cy), 11.0, Gfx.INK)
	Gfx.play(b, Vector2(x + 10, cy - 1), 10.0, Color.WHITE)
	Gfx.text(b, Vector2(x + 34, Gfx.baseline(cy, size, Gfx.title_font)), label, size, Color.WHITE,
		Gfx.title_font, HORIZONTAL_ALIGNMENT_LEFT, 6)


func _paint_segment(b: Button, st: Dictionary, label: String) -> void:
	var r := Rect2(Vector2(3, 3), b.size - Vector2(6, 6))
	if st.on:
		Gfx.rounded(b, r, Gfx.GOLD, 9)
		Gfx.rounded(b, Rect2(r.position.x, r.end.y - 4, r.size.x, 4), Gfx.GOLD_DARK, 2)
	elif st.hover:
		Gfx.rounded(b, r, Color(1, 1, 1, 0.08), 9)
	Gfx.text(b, Vector2(r.get_center().x, Gfx.baseline(r.get_center().y, 20)), label, 20,
		Gfx.INK if st.on else Gfx.TEXT, null, HORIZONTAL_ALIGNMENT_CENTER, 0)


## Map card: a mini view of the lane and the map name.
func _paint_map_card(b: Button, st: Dictionary, i: int) -> void:
	var lift := 3.0 if st.on else 0.0
	var r := Rect2(Vector2(0, -lift), b.size)
	if st.on:
		Gfx.rounded(b, r.grow(3), Gfx.GOLD, 11)
	Gfx.rounded(b, r, Gfx.SLATE_HI.lightened(0.06 if st.hover else 0.0), 9)
	var th := Rect2(r.position + Vector2(7, 7), Vector2(r.size.x - 14, 58))
	Gfx.rounded(b, th, Color("587a3a"), 6)
	var pts := PackedVector2Array()
	for p in Maps.LIST[i].points:
		pts.append(th.position + Vector2((p.x / Sim.WORLD.x) * th.size.x,
			(p.y - Sim.AI_FIELD.position.y) / Sim.AI_FIELD.size.y * (th.size.y - 8) + 4))
	b.draw_polyline(pts, Color("7a4e25"), 6.0, true)
	b.draw_polyline(pts, Color("c79a5f"), 3.5, true)
	b.draw_circle(pts[pts.size() - 1], 4.5, Gfx.FOE)
	b.draw_circle(pts[0], 3.0, Color.WHITE)
	Gfx.text(b, Vector2(r.get_center().x, r.end.y - 10), Maps.LIST[i].name, 15,
		Gfx.GOLD if st.on else Gfx.TEXT, null, HORIZONTAL_ALIGNMENT_CENTER, 0)


func _show_screen(name: String) -> void:
	screen = name
	overlay.visible = name != ""
	for p in pages:
		pages[p].visible = p == name
	if name != "":
		selected_tower = null
		ov_panel.size = PAGE_SIZE[name]
		_place_panel()
		for d in diff_buttons:
			diff_buttons[d].set_pressed_no_signal(d == difficulty)
		for i in map_buttons.size():
			map_buttons[i].set_pressed_no_signal(i == map_index)
	_refresh_ui()


func _place_panel() -> void:
	if ov_panel == null:
		return
	var vp := get_viewport_rect().size
	ov_panel.position = ((vp - ov_panel.size) / 2.0).floor()


func _draw_overlay_bg() -> void:
	var vp := overlay.size
	var dim := Color(0.04, 0.06, 0.09, 0.62)
	if screen == "over" and not over_win:
		dim = Color(0.12, 0.03, 0.04, 0.6)
	overlay.draw_rect(Rect2(Vector2.ZERO, vp), dim)
	if screen == "over" and over_win:
		for c in confetti:
			var y: float = fmod(c.y + c.v * over_time + 2.0, 1.25) - 0.1
			var p := Vector2(c.x * vp.x + sin(over_time * 2.0 + c.sway) * 14.0, y * vp.y)
			overlay.draw_set_transform(p, c.rot + c.spin * over_time, Vector2(1, 0.55 + 0.45 * sin(over_time * 5.0 + c.sway)))
			overlay.draw_rect(Rect2(-c.s / 2.0, -c.s / 4.0, c.s, c.s / 2.0), c.c)
		overlay.draw_set_transform(Vector2.ZERO)


func _draw_ov_panel() -> void:
	var p := ov_panel
	var w := p.size.x
	Gfx.panel(p, Rect2(Vector2.ZERO, p.size), Gfx.SLATE, 14, Color(0, 0, 0, 0), 18)
	match screen:
		"menu":
			Gfx.text(p, Vector2(w / 2.0, 84), "Tower Defense", 62, Gfx.GOLD, Gfx.title_font,
				HORIZONTAL_ALIGNMENT_CENTER, 10)
			var bullets := [
				["tower", "Build towers on your side to stop enemy troops."],
				["troop", "Send troops up the top lane to hit the enemy base."],
				["coin", "Every troop you send raises your gold per drop."],
			]
			var y := 128.0
			var bx := 96.0
			for item in bullets:
				var c := Vector2(bx, y + 12)
				match item[0]:
					"tower": _tower_art(p, c, "gun", 0.55, Gfx.YOU)
					"troop":
						p.draw_circle(c, 13.0, Color(Gfx.YOU, 0.5))
						_spr(p, tex.knight, c, -PI / 2.0, 0.5)
					"coin": Gfx.coin(p, c, 11.0)
				Gfx.text(p, Vector2(bx + 26, Gfx.baseline(c.y, 18)), item[1], 18, Gfx.TEXT, null,
					HORIZONTAL_ALIGNMENT_LEFT, 0)
				y += 30.0
			Gfx.text(p, Vector2(w / 2.0, 350), "Difficulty", 15, Gfx.MUTED, null,
				HORIZONTAL_ALIGNMENT_CENTER, 0)
			var seg_w := 136.0 * 3 + 8
			Gfx.rounded(p, Rect2((w - seg_w) / 2.0, 356, seg_w, 60), Gfx.SLATE_HI.darkened(0.25), 12)
			Gfx.text(p, Vector2(w / 2.0, 524), "Keys: 1-4 towers  ·  Q W E R T troops  ·  F fast  ·  Space pause",
				14, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER, 0)
		"settings":
			Gfx.text(p, Vector2(w / 2.0, 62), "Settings", 40, Gfx.TEXT, Gfx.title_font,
				HORIZONTAL_ALIGNMENT_CENTER, 8)
			Gfx.text(p, Vector2(48, Gfx.baseline(116, 19)), "Music", 19, Gfx.TEXT, null,
				HORIZONTAL_ALIGNMENT_LEFT, 0)
			Gfx.text(p, Vector2(48, Gfx.baseline(172, 19)), "Sounds", 19, Gfx.TEXT, null,
				HORIZONTAL_ALIGNMENT_LEFT, 0)
		"pause":
			Gfx.text(p, Vector2(w / 2.0, 82), "Paused", 54, Gfx.TEXT, Gfx.title_font,
				HORIZONTAL_ALIGNMENT_CENTER, 8)
			Gfx.text(p, Vector2(w / 2.0, 116), "%s  ·  %s  ·  %s" % [Maps.LIST[map_index].name,
				difficulty, _clock()], 16, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER, 0)
		"over":
			_draw_over(p)


func _clock() -> String:
	return "%d:%02d" % [int(sim.time) / 60, int(sim.time) % 60]


func _draw_over(p: Control) -> void:
	var w := p.size.x
	# Ribbon banner across the top of the panel, wider than the panel.
	var col := Gfx.GOLD if over_win else Gfx.FOE
	var band := Rect2(-30, 20, w + 60, 72)
	var dark := col.darkened(0.45)
	for k in [-1.0, 1.0]:
		var ex := band.position.x if k < 0 else band.end.x
		var tail := PackedVector2Array([Vector2(ex, band.position.y + 14),
			Vector2(ex + 34 * k, band.position.y + 14), Vector2(ex + 22 * k, band.get_center().y + 7),
			Vector2(ex + 34 * k, band.end.y + 14), Vector2(ex, band.end.y + 14)])
		p.draw_colored_polygon(tail, dark)
	Gfx.panel(p, band, col.darkened(0.12), 6, Color(0, 0, 0, 0), 6)
	Gfx.rounded(p, Rect2(band.position.x, band.position.y + 4, band.size.x, 3), Color(1, 1, 1, 0.25), 1)
	var title := "Victory!" if over_win else "Defeat"
	Gfx.text(p, Vector2(w / 2.0, Gfx.baseline(band.get_center().y, 50, Gfx.title_font)), title, 50,
		Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 10)
	var who := ai.style.capitalize() if ai != null else ""
	Gfx.text(p, Vector2(w / 2.0, 130), "%s against the %s AI on %s" % [over_stats.get("time", ""),
		who, Maps.LIST[map_index].name], 17, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER, 0)
	# Stats table, numbers counting up.
	var col_you := 372.0
	var col_ai := 486.0
	var y := 160.0
	Gfx.rounded(p, Rect2(col_you - 44, y, 88, 30), Gfx.YOU.darkened(0.1), 8)
	Gfx.rounded(p, Rect2(col_ai - 44, y, 88, 30), Gfx.FOE.darkened(0.1), 8)
	Gfx.text(p, Vector2(col_you, Gfx.baseline(y + 15, 17)), "You", 17, Color.WHITE, null,
		HORIZONTAL_ALIGNMENT_CENTER, 3)
	Gfx.text(p, Vector2(col_ai, Gfx.baseline(y + 15, 17)), "AI", 17, Color.WHITE, null,
		HORIZONTAL_ALIGNMENT_CENTER, 3)
	var k := clampf((over_time - 0.25) / 1.1, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	y += 40.0
	var i := 0
	for row in over_stats.get("rows", []):
		var rr := Rect2(56, y, w - 112, 38)
		if i % 2 == 0:
			Gfx.rounded(p, rr, Gfx.SLATE_HI, 8)
		var cy := rr.get_center().y
		Gfx.text(p, Vector2(76, Gfx.baseline(cy, 18)), row[0], 18, Gfx.TEXT, null,
			HORIZONTAL_ALIGNMENT_LEFT, 0)
		var a: int = row[1]
		var b: int = row[2]
		Gfx.text(p, Vector2(col_you, Gfx.baseline(cy, 24, Gfx.title_font)), str(roundi(a * k)), 24,
			Gfx.GOLD if a > b else Gfx.TEXT, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)
		Gfx.text(p, Vector2(col_ai, Gfx.baseline(cy, 24, Gfx.title_font)), str(roundi(b * k)), 24,
			Gfx.GOLD if b > a else Gfx.TEXT, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)
		y += 42.0
		i += 1


func _refresh_ui() -> void:
	if sim == null:
		return
	hud.queue_redraw()
	for b in tower_buttons.values() + troop_buttons.values() + [btn_speed, btn_pause]:
		b.queue_redraw()
	if overlay.visible:
		overlay.queue_redraw()
		ov_panel.queue_redraw()
		for b in pages[screen].get_children():
			if b is Button:
				b.queue_redraw()
	_refresh_tower_panel()


func _refresh_tower_panel() -> void:
	if selected_tower == null or paused or sim.winner >= 0:
		tower_panel.visible = false
		return
	var t: Dictionary = selected_tower
	tower_panel.visible = true
	# Sit above the tower with the pointer on it; flip below near the top,
	# and stay clear of the top chips and the bottom tray.
	var size := tower_panel.size
	var p: Vector2 = t.pos + Vector2(-size.x / 2.0, -size.y - 34)
	var below := p.y < 50
	if below:
		p.y = t.pos.y + 34
	p.x = clampf(p.x, 8, Sim.WORLD.x - size.x - 8)
	p.y = clampf(p.y, 50, TRAY_Y - 30 - size.y)
	tower_panel.position = p
	var tip_x := clampf(t.pos.x - p.x, 24, size.x - 24)
	tower_panel_tip = Vector2(tip_x, -12.0) if below else Vector2(tip_x, size.y + 12.0)
	tower_panel.queue_redraw()
	btn_upgrade.queue_redraw()
	btn_sell.queue_redraw()

extends Node
## Runs a match: steps the rules (Sim) and the computer (AIPlayer), turns
## touches, clicks and keys into moves, and plays the sounds.
## View3D draws the battlefield and Hud the interface.

## Seconds between AI decisions, and how well it plays (0..1).
const DIFFICULTIES := {
	"Easy": {"think": 2.2, "skill": 0.3},
	"Normal": {"think": 1.2, "skill": 0.7},
	"Hard": {"think": 0.6, "skill": 1.0},
}
const PLURAL := {"slime": "Slimes", "wolf": "Wolves", "beetle": "Beetles", "bat": "Bats",
	"ogre": "Ogres", "troll": "Troll Chiefs"}
const HINTS := [
	"Tap a spot on your side (the near half) to build the selected tower.",
	"Now attack! These cards send troops. Each one raises your gold per drop.",
	"Tap one of your towers to upgrade or sell it.",
	"Try other towers: Cannon for groups, Frost slows, Sniper for range and armor.",
]
const HINT_SHOW := 5.0      ## Seconds a hint stays up...
const HINT_CYCLE := 24.0    ## ...and how often it comes back if not done yet.
const SETTINGS_PATH := "user://settings.cfg"
const DRAG_START := 14.0    ## Pixels a finger moves before a tap becomes a drag.

var sim: Sim
var ai: AIPlayer
var demo_ai: AIPlayer       ## Plays our side behind the menu.
var me: Side
var foe: Side
var map_index := 0
var difficulty := "Normal"
var build_type := "gun"
var speed := 1
var paused := true
var muted := false
var screen := "menu"
var settings_back := "menu"
var selected_tower = null   ## Our tower with the upgrade panel open.
var hover := Vector2(-10000, -10000)  ## Pointer in game coordinates.
var show_hover := false
var pending_spot = null     ## Touch: where the first tap previewed a tower.
var bad_spot := Vector2.ZERO
var bad_spot_time := 0.0
var toast := ""
var toast_time := 0.0
var toast_bad := false
var touch_input := false    ## Last input was a touch (hides the key hints).
var over_time := 0.0
var over_win := false
var over_stats := {}
var clock := 0.0

var music_volume := 0.6
var sfx_volume := 0.8
var high := true            ## Graphics: High, or Fast for weaker devices.
var _auto_gfx := true       ## Still allowed to drop to Fast by itself.
var _slow := 0.0
var hints_done := false
var hint_step := 0
var hint_seen_step := -1
var hint_age := 0.0

var view: View3D
var hud: Hud
var sfx := {}
var sfx_cooldown := {}
var players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
var _touches := {}          ## Finger index -> {start, at, moved}.
var _pinched := false


func _ready() -> void:
	# On the web build the browser says whether its main pointer is a finger.
	touch_input = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	if not touch_input and OS.has_feature("web"):
		var coarse: Variant = JavaScriptBridge.eval("window.matchMedia('(pointer: coarse)').matches ? 1 : 0", true)
		touch_input = typeof(coarse) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL] and int(coarse) == 1
	high = not touch_input
	_load_settings()
	for f in ["shot_gun", "shot_cannon", "shot_frost", "shot_sniper", "build", "upgrade", "sell", "summon",
			"coin", "base_hit", "click", "error", "win", "lose"]:
		sfx[f] = load("res://assets/sfx/%s.ogg" % f)
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	music = AudioStreamPlayer.new()
	music.stream = load("res://assets/music/battle_loop.ogg")
	music.stream.loop = true
	music.volume_db = _music_db()
	add_child(music)
	view = View3D.new()
	add_child(view)
	hud = Hud.new()
	add_child(hud)
	_demo()
	hud.setup(self)
	view.set_high(high)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_show_screen("menu")


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_layout_for(vp, get_window().size.x / vp.x)


func _layout_for(vp: Vector2, phys: float) -> void:
	hud.layout(vp, phys)
	view.safe = hud.field_area()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if sim != null and not paused and sim.winner < 0:
			_on_pause()


func _new_game(diff: String) -> void:
	difficulty = diff
	demo_ai = null
	_set_sim(Sim.new(map_index))
	ai = AIPlayer.new(sim, foe)
	ai.think_interval = DIFFICULTIES[diff].think
	ai.skill = DIFFICULTIES[diff].skill
	sim.game_over.connect(_on_game_over)
	speed = 1
	paused = false
	hud.clear()
	view.reset_view()
	_show_screen("")
	if not music.playing and not muted and music_volume > 0.01:
		music.play()
	_play("click")
	hint_step = 0
	hint_seen_step = -1


## Behind the menu the computer plays itself on the chosen map.
func _demo() -> void:
	_set_sim(Sim.new(map_index))
	ai = AIPlayer.new(sim, foe)
	demo_ai = AIPlayer.new(sim, me)
	for i in 700:
		ai.update(0.1)
		demo_ai.update(0.1)
		sim.step(0.1)
	sim.effects.clear()
	sim.events.clear()


func _set_sim(s: Sim) -> void:
	sim = s
	me = sim.sides[0]
	foe = sim.sides[1]
	selected_tower = null
	pending_spot = null
	view.setup(sim)


# --- Loop ------------------------------------------------------------------------

func _process(delta: float) -> void:
	clock += delta
	var dt := 0.0
	if demo_ai != null:
		if sim.winner >= 0:
			_demo()
		dt = minf(delta, 0.05)
		ai.update(dt)
		demo_ai.update(dt)
		sim.step(dt)
		sim.events.clear()
	elif not paused and sim.winner < 0:
		# Fixed small steps keep the simulation stable at any frame rate.
		dt = minf(delta, 0.1) * speed
		var remaining := dt
		while remaining > 0.0:
			var part := minf(remaining, 1.0 / 60.0)
			ai.update(part)
			sim.step(part)
			remaining -= part
		_watch_speed(delta)
	elif sim.winner >= 0:
		dt = minf(delta, 0.1)  # Let the last explosions play out.
	_sounds_from_events(delta)
	_update_hints(delta)
	if selected_tower != null and not me.towers.has(selected_tower):
		selected_tower = null
	toast_time -= delta
	bad_spot_time -= delta
	if screen == "over":
		over_time += delta
	view.orbit = 1.0 if demo_ai != null else 0.0
	view.selected = selected_tower
	view.preview = _preview()
	view.frame(delta, dt)
	hud.update(delta)


## If the first match runs badly, switch to Fast graphics once by itself.
func _watch_speed(delta: float) -> void:
	if not _auto_gfx or not high or sim.time < 3.0:
		return
	_slow = maxf(0.0, _slow + (delta if delta > 1.0 / 32.0 else -delta * 2.0))
	if _slow > 4.0:
		_auto_gfx = false
		high = false
		view.set_high(false)
		_save_settings()
		_toast("Switched to Fast graphics. You can change it in Settings.", false, 3.5)


## The tower the player is about to place, for the 3D view.
func _preview() -> Dictionary:
	if paused or sim.winner >= 0 or selected_tower != null or demo_ai != null:
		return {}
	if bad_spot_time > 0.0 and touch_input:
		return {"type": build_type, "pos": bad_spot, "ok": false, "blocked": true}
	var at = pending_spot if pending_spot != null else (hover if show_hover and not touch_input else null)
	if at == null or not me.field.has_point(at):
		return {}
	return {"type": build_type, "pos": at, "ok": me.gold >= sim.tower_cost(me, build_type),
		"blocked": not sim.is_valid_spot(me, at)}


func _show_screen(name: String) -> void:
	screen = name
	if name != "":
		selected_tower = null
	hud.show_screen(name)


func _clock() -> String:
	return "%d:%02d" % [int(sim.time) / 60, int(sim.time) % 60]


# --- Settings and first-game hints ---------------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		music_volume = cfg.get_value("audio", "music", music_volume)
		sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
		muted = cfg.get_value("audio", "muted", false)
		hints_done = cfg.get_value("help", "hints_done", false)
		if cfg.has_section_key("video", "high"):
			high = cfg.get_value("video", "high")
			_auto_gfx = false


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("help", "hints_done", hints_done)
	if not _auto_gfx:
		cfg.set_value("video", "high", high)
	cfg.save(SETTINGS_PATH)


func _music_db() -> float:
	return linear_to_db(maxf(music_volume, 0.001)) - 10.0


func _on_music_volume(v: float) -> void:
	music_volume = v
	music.volume_db = _music_db()
	if v <= 0.01:
		music.stop()
	elif not music.playing and not muted and demo_ai == null:
		music.play()
	_save_settings()


func _on_sfx_volume(v: float) -> void:
	sfx_volume = v
	_save_settings()
	_play("click")


func _on_graphics(p_high: bool) -> void:
	high = p_high
	_auto_gfx = false
	view.set_high(high)
	_save_settings()
	_play("click", -6.0)


func _on_hints_again() -> void:
	hints_done = false
	hint_step = 0
	hint_seen_step = -1
	_save_settings()
	_play("upgrade", -8.0)


func _update_hints(delta: float) -> void:
	if hints_done or paused or sim.winner >= 0 or demo_ai != null:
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
	# One message at a time: hints wait while anything else is up.
	if toast_time <= 0.0 and pending_spot == null:
		hint_age += delta


## 0..1 visibility of the current hint (fades in and out, comes back later).
func _hint_alpha() -> float:
	if hints_done or paused or sim.winner >= 0 or demo_ai != null or hint_seen_step != hint_step:
		return 0.0
	if selected_tower != null or toast_time > 0.0 or pending_spot != null:
		return 0.0
	var t := fmod(hint_age, HINT_CYCLE)
	return clampf(minf(t * 5.0, (HINT_SHOW - t) * 5.0), 0.0, 1.0)


## The card the current hint is about, if any.
func _hint_target() -> Button:
	match hint_step:
		0: return hud.tower_cards[build_type]
		1: return hud.troop_cards["runner"]
		3: return hud.tower_cards["cannon"]
	return null


# --- Sound -------------------------------------------------------------------------------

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
	for key in sfx_cooldown:
		sfx_cooldown[key] -= delta
	for e in sim.events:
		var ours: bool = e.side == me.id
		match e.kind:
			"shot":
				# The computer's towers are quieter so the player's stand out.
				_play("shot_" + e.tower, -8.0 if ours else -17.0, 0.07)
			"base_hit":
				_play("base_hit", -2.0 if ours else -8.0, 0.15)
				hud.punch["life" if ours else "foe_life"] = 0.5
				if ours:
					hud.hurt = 0.5
			"drop":
				if ours:
					hud.on_drop(e.amount)
			"kill":
				if ours:
					_play("coin", -10.0, 0.08)
			"wave":
				hud.show_wave(e.index)
				_play("summon", -4.0)
				if e.index == 0:
					_toast("Wild monsters attack BOTH sides every %ds. Towers stop them; troops don't."
						% int(Balance.WAVE_INTERVAL), false, 4.0)
	sim.events.clear()


func _on_mute() -> void:
	muted = not muted
	if muted:
		music.stop()
		for p in players:
			p.stop()
	elif music_volume > 0.01 and demo_ai == null:
		music.play()
	_toast("Sound off." if muted else "Sound on.", false, 1.2)
	_save_settings()


# --- Input ---------------------------------------------------------------------------------

## Desktop shortcuts: 1-4 pick a tower, Q W E R T summon troops, U upgrades
## and S sells the selected tower, F toggles fast, M mutes, Space or Esc
## opens the menu, Enter starts or resumes.
func _shortcut(event: InputEventKey) -> void:
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		match screen:
			"menu", "over": _new_game(difficulty)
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
	var troops := Balance.TROOPS.keys()
	match event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_on_tower_button(Balance.TOWERS.keys()[event.keycode - KEY_1])
		KEY_Q: _on_troop_button(troops[0])
		KEY_W: _on_troop_button(troops[1])
		KEY_E: _on_troop_button(troops[2])
		KEY_R: _on_troop_button(troops[3])
		KEY_T: _on_troop_button(troops[4])
		KEY_U: _on_upgrade()
		KEY_S: _on_sell()
		KEY_F: _on_speed()
		KEY_SPACE, KEY_ESCAPE: _on_pause()


## Sees every event, including ones the buttons take, to follow whether the
## player is on touch or on keyboard and mouse.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			touch_input = true
		if not event.pressed:
			_lift(event)
	elif event is InputEventKey or (event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION):
		touch_input = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_shortcut(event)
	elif event is InputEventMouseMotion:
		hover = view.pick(event.position)
		show_hover = true
	elif event is InputEventMouseButton and event.pressed:
		if screen == "" and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			view.zoom_at(event.position, 1.12)
		elif screen == "" and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom_at(event.position, 1.0 / 1.12)
	elif event is InputEventMagnifyGesture:
		if screen == "":
			view.zoom_at(event.position, event.factor)
	elif event is InputEventScreenTouch and event.pressed:
		# Mouse clicks arrive as touches too (emulate_touch_from_mouse).
		if _touches.is_empty():
			_pinched = false
		_touches[event.index] = {"start": event.position, "at": event.position, "moved": false}
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_drag(event)


## One finger moves the view when zoomed in; two fingers zoom it.
func _drag(event: InputEventScreenDrag) -> void:
	var t: Dictionary = _touches[event.index]
	if screen != "":
		return
	if _touches.size() >= 2:
		_pinched = true
		var other: Dictionary = _touches.values().filter(func(o): return not is_same(o, t))[0]
		var was: float = t.at.distance_to(other.at)
		var mid: Vector2 = (event.position + other.at) / 2.0
		if was > 1.0:
			view.zoom_at(mid, event.position.distance_to(other.at) / was)
		view.drag((t.at + other.at) / 2.0, mid)
	elif t.moved or event.position.distance_to(t.start) > DRAG_START:
		if t.moved:
			view.drag(t.at, event.position)
		t.moved = true
	t.at = event.position


## A finger or button let go: if it neither dragged nor pinched, it's a tap.
func _lift(event: InputEventScreenTouch) -> void:
	if not _touches.has(event.index):
		return
	var t: Dictionary = _touches[event.index]
	_touches.erase(event.index)
	if t.moved and view.zoom <= 1.02 and not _pinched and event.position.distance_to(t.start) < 40.0:
		t.moved = false  # Nothing to drag at full view: forgive a wobbly tap.
	if not t.moved and not _pinched and screen == "":
		_tap(view.pick(event.position), event.device != InputEvent.DEVICE_ID_EMULATION)


## A tap at a game position. On a touch screen there is no hover preview, so
## the first tap on an empty spot shows the tower and its range, and a
## second tap builds it.
func _tap(pos: Vector2, is_touch := false) -> void:
	if paused or sim.winner >= 0:
		return
	hover = pos
	# Tapping one of your towers opens its panel; the nearest wins. Towers
	# stand tall, so a tap just above the base counts too.
	var hit = null
	var best := Balance.TOWER_SPACING / 2.0
	for t in me.towers:
		var d: float = minf(t.pos.distance_to(pos), (t.pos + Vector2(0, -14)).distance_to(pos) + 3.0)
		if d <= best:
			best = d
			hit = t
	if hit != null:
		selected_tower = null if selected_tower == hit else hit
		pending_spot = null
		_play("click", -6.0)
		return
	if selected_tower != null:
		# First tap elsewhere just closes the panel.
		selected_tower = null
		return
	if not me.field.has_point(pos):
		if foe.field.has_point(pos):
			_flash(pos, "You can only build on your side (the near half).")
		return
	if is_touch and pending_spot != null and pending_spot.distance_to(pos) <= 28.0:
		pos = pending_spot
	if not sim.is_valid_spot(me, pos):
		_flash(pos, "Can't build here: %s." % _spot_reason(pos).to_lower())
		pending_spot = null
	elif me.gold < sim.tower_cost(me, build_type):
		_toast("Need %d more gold." % (sim.tower_cost(me, build_type) - me.gold), true, 1.8)
		_play("error", -6.0)
		pending_spot = null
	elif is_touch and pending_spot != pos:
		pending_spot = pos
		_toast("Tap again to build here.", false, 2.0)
		_play("click", -8.0)
	else:
		sim.build(me, build_type, pos)
		_play("build", -4.0)
		pending_spot = null
		bad_spot_time = 0.0


## Why a tower can't go at `pos` on our side, or "" if the spot is free.
## Mirrors Sim.is_valid_spot so the player gets a specific reason.
func _spot_reason(pos: Vector2) -> String:
	if sim.is_valid_spot(me, pos):
		return ""
	var r := Balance.TOWER_RADIUS
	if not me.field.grow(-r).has_point(pos):
		return "Too close to the edge"
	if me.lane.distance_to(pos) < Balance.PATH_WIDTH / 2.0 + r:
		return "That's the path"
	if pos.distance_to(me.base_pos()) < 30.0 + r:
		return "Too close to your base"
	for t in me.towers:
		if t.pos.distance_to(pos) < Balance.TOWER_SPACING:
			return "Too close to a tower"
	return "Something is in the way"


func _toast(msg: String, bad := false, ttl := 2.0) -> void:
	toast = msg
	toast_bad = bad
	toast_time = ttl


func _flash(pos: Vector2, msg: String) -> void:
	bad_spot = pos
	bad_spot_time = 1.0
	_toast(msg, true, 2.0)
	_play("error", -6.0)


func _on_tower_button(type: String) -> void:
	build_type = type
	pending_spot = null
	selected_tower = null
	_play("click", -6.0)
	var spec: Dictionary = Balance.TOWERS[type]
	_toast("%s: %s" % [spec.name, spec.blurb], false, 2.5)


func _on_troop_button(type: String) -> void:
	if paused:
		return
	var spec: Dictionary = Balance.TROOPS[type]
	if sim.summon(me, type):
		_play("summon", -6.0)
		_toast("%s sent: %s" % [spec.name, spec.blurb], false, 1.5)
		hud.gain("income", "+%d" % spec.income, Ui.GO)
		hud.punch["income"] = 0.35
		hud.punch[type] = 0.25
	else:
		_toast("Need %d more gold." % (spec.cost - me.gold), true, 1.5)
		_play("error", -6.0)


func _on_upgrade() -> void:
	if selected_tower != null and sim.upgrade(me, selected_tower):
		_play("upgrade", -4.0)
	elif selected_tower != null:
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
	music.stop()
	paused = true
	_demo()
	_show_screen("menu")


func _on_settings(back: String) -> void:
	settings_back = back
	_play("click", -6.0)
	_show_screen("settings")


func _on_map_button(index: int) -> void:
	_play("click", -6.0)
	if index != map_index:
		map_index = index
		_demo()


func _on_difficulty(d: String) -> void:
	difficulty = d
	_play("click", -6.0)


func _on_game_over(winner: int) -> void:
	over_win = winner == me.id
	over_time = -1.6
	over_stats = {
		"time": _clock(),
		"rows": [
			["Troops sent", me.troops_sent, foe.troops_sent],
			["Towers built", me.towers_built, foe.towers_built],
			["Kills", me.kills, foe.kills],
			["Gold earned", me.gold_earned, foe.gold_earned],
		],
	}
	_play("win" if over_win else "lose")
	hud.clear()
	view.fall(foe if over_win else me)
	_show_screen("over")

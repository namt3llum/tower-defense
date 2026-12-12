extends Node2D
## Draws the game, handles touch/mouse input, sound and the HUD.
## All rules live in Sim (scripts/sim.gd); the computer is AIPlayer.
## Palette, fonts and small vector icons live in Gfx (scripts/gfx.gd).
## Battlefield art is hand-painted for this game (tools/process_painted.py),
## the UI and sounds are Kenney CC0 packs, fonts are SIL OFL; see CREDITS.md.

## Seconds between AI decisions, and how well it plays (0..1).
const DIFFICULTIES := {
	"Easy": {"think": 2.2, "skill": 0.3},
	"Normal": {"think": 1.2, "skill": 0.7},
	"Hard": {"think": 0.6, "skill": 1.0},
}

## Troops are hand-painted sprites (tools/process_painted.py), baked
## facing +x at PAINT_PX texels per world pixel, in a blue (_you) and a
## red (_foe) copy. On the field each walks on a soft team ring (a thin
## team-colored circle with a faint fill, like an RTS selection ring), so
## the team reads at a glance while the painted figure stays the hero.
## A Swarm V gets a small team disc under its lead plane instead.
## `disc` is a troop's footprint radius: the ring, frost ring, HP bar and
## crowd spacing all use it. `size` scales the painted sprite.
const TROOP_ART := {
	"runner": {"size": 1.0, "disc": 16.0},
	"swarm": {"size": 1.0, "disc": 12.0},
	"knight": {"size": 1.0, "disc": 18.0},
	"medic": {"size": 1.0, "disc": 17.0},
	"brute": {"size": 1.0, "disc": 21.0},
}
## Wild monsters (the scheduled waves): painted creatures, one copy (no
## team colors), never on a team ring, so they never read as anyone's
## troops. "stride": world px per step cycle, so feet and hops keep pace
## with the ground (and slow down when frosted).
const MONSTER_ART := {
	"slime": {"size": 1.0, "disc": 15.0},
	"wolf": {"size": 1.0, "disc": 16.0},
	"beetle": {"size": 1.0, "disc": 17.0},
	"bat": {"size": 1.0, "disc": 13.0},
	"ogre": {"size": 1.0, "disc": 22.0},
	"troll": {"size": 1.0, "disc": 23.0},
}
const STRIDE := {"runner": 30.0, "knight": 24.0, "medic": 26.0, "brute": 18.0,
	"slime": 34.0, "wolf": 40.0, "beetle": 16.0, "ogre": 34.0, "troll": 36.0}
const FLYERS := ["swarm", "bat"]
const PLURAL := {"slime": "Slimes", "wolf": "Wolves", "beetle": "Beetles", "bat": "Bats",
	"ogre": "Ogres", "troll": "Troll Chiefs"}
const WILD := Color("a46ae0")       ## Monster accents (HP bar, gate burst, HUD).
const WILD_DARK := Color("3a2152")
const PAINT_PX := 4.0       ## Texels per world pixel of the painted sprites.
const DISC_YOU := Color("3d8bff")
const DISC_FOE := Color("ff5a63")  ## Light enough to read on the orange path.
const DISC_EDGE := Color("10151f")
## Towers: a soft team-colored glow, a dark outline, a level rim (steel,
## bronze, gold), a sloped stone skirt and the raised painted stone pad
## face, and the type's painted turret for its level on top, which turns
## toward its target. TOWER_R is half of
## Balance.TOWER_SPACING: the rim's outer edge sits a pixel past it, so
## towers at the closest legal spacing just overlap their outlines.
const TOWER_R := 22.0
const RIM_OUT := 23.0       ## Outer radius of the level rim...
const RIM_BAND := 20.0      ## ...and inner; then the pad's sloped skirt...
const RIM_IN := 16.0        ## ...down to its raised face.
## The pad face is a mid stone grey (darker than the pale painted stone),
## so the turret, not the pad, is the brightest thing on the tower.
const PAD_FACE := Color("8e9296")
const PAD_SKIRT := Color("6a6e74")
const TOWER_OUTLINE := Color("1b2230")
## Turret art per type: one PNG per level (res://assets/sprites/NAME.png),
## each centred on its swivel mount (tools/process_painted.py), with the
## barrel or crystal pointing up past it. Swapping in new art is one name
## here. "steel" recolors the turret to cool steel at load (Gun, so it
## never reads as the bronze Cannon). "accent" backs the Build card icon
## (its inner disc is the accent lightened, or "badge" when given).
## "reach" (world px, Lv1) is how far the barrel tip may reach from the
## pivot: the Gun's twin barrels short and stubby (31, just past the rim:
## its boxy receiver is most of it), the others past
## the level rim (RIM_OUT) by a few px, longest for the Sniper.
## "fit" scales single levels further (Frost L1's mount is small next to
## its long crystal; Cannon L2 is L1's mortar with a longer barrel, so it
## is drawn bigger to keep its body past L1's, and L3 a touch over it;
## Sniper L1's wide banded dome a touch smaller, so L2's plates step up).
const TURRET_ART := {
	"gun": {"files": ["gun_1", "gun_2", "gun_3"], "steel": true, "accent": Color("8a96a3"), "reach": 31.0,
		"badge": Color("3b4655")},
	"cannon": {"files": ["cannon_1", "cannon_2", "cannon_3"], "steel": false, "accent": Color("b8742e"),
		"reach": 29.0, "fit": [1.0, 1.08, 1.06]},
	"frost": {"files": ["frost_1", "frost_2", "frost_3"], "steel": false, "accent": Color("5bc8e8"),
		"reach": 31.0, "badge": Color("2c7194"), "fit": [1.1, 1.0, 1.0]},
	"sniper": {"files": ["sniper_1", "sniper_2", "sniper_3"], "steel": false, "accent": Color("6b7b4a"),
		"reach": 33.0, "fit": [0.92, 1.0, 1.0]},
}
## Every turret is fitted the same way, whatever its bitmap: the barrel tip
## at most "reach" from the pivot, and the mount (outline included) at most
## TURRET_PLATE radius, so it sits on the pad inside the level rim. Then
## each level is drawn a step bigger (the art itself grows too).
const TURRET_PLATE := 19.0
const CARD_TURRET := 52.0   ## Build card: turret length (tip to mount back) at k = 1.
const LEVEL_STEP := [1.0, 1.08, 1.16]
const LEVEL_RIM := [Color("8a93a1"), Color("c58b4a"), Color("f2c94c")]
## Painted decor is bright: a touch of shade so it sits in the lawn.
const DECOR_TINT := {
	"tree_big": Color(0.9, 0.93, 0.86), "tree_round": Color(0.88, 0.9, 0.84),
	"tree_small": Color(0.92, 0.95, 0.88), "bush": Color(0.86, 0.9, 0.82),
}
## Drawn width (world px) of each map tree, bush and rock that blocks
## building: a clear ladder, bush < rock < tower < tree. Purely visual:
## the blocking radius is the Sim's.
const DECOR_PX := {"tree_big": 78.0, "tree_round": 74.0, "tree_small": 50.0, "bush": 28.0,
	"rock_a": 40.0, "rock_b": 46.0, "rock_c": 44.0}
## Ground textures: world pixels per tile.
const DIRT_TILE := 230.0

## Bottom tray layout, in UI pixels. The UI lives on its own CanvasLayer,
## scaled by `ui_k` so text stays readable when the window is smaller than
## 1280x720 but taller than 16:9 (tablets). See _layout().
const BTN_H := 62.0
const TOWER_W := 106.0
const TROOP_W := 120.0
const UTIL_W := 58.0
const GAP := 6.0
const PAD := 7.0
const GUTTER := 16.0
const HUD_H := 48.0         ## Top chips band.
const TRAY1_H := 80.0       ## One-row tray, from the bottom edge.
const TRAY2_H := 187.0      ## Two-row tray (narrow screens), tabs included.
const TROOP_W2 := 124.0     ## Narrowest Send card in the two-row tray...
const TROOP_W2_MAX := 190.0 ## ...and the widest.
const TRAY2_SIDE := 16.0    ## Side margin of the two-row tray.
const PAD_Y2 := 4.0         ## Group padding above and below the cards, two-row tray.
const FIELD_TOP := 48.0     ## World rows that must stay visible.
const FIELD_BOTTOM := 640.0

## Hints walk a new player through the first game, one step at a time.
const HINTS := [
	"Tap a spot on your side (bottom half) to build the selected tower.",
	"Now attack! Blue buttons send troops. Each one raises your gold per drop.",
	"Tap one of your towers to upgrade or sell it.",
	"Try other towers: Cannon for groups, Frost slows, Sniper for range and armor.",
]
const HINT_SHOW := 4.0      ## Seconds a hint stays up...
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
var btn_squash := {}        ## Troop button squash-and-stretch timers.
var bad_spot := Vector2.ZERO
var bad_spot_time := 0.0
var shake := 0.0            ## Seconds of screen shake left (our base was hit).
var base_offset := Vector2.ZERO
var hurt_time := 0.0        ## Lives number pulses red after a hit.
## Text that floats up and fades: {text, pos, ttl, max, color, size, hud}.
## hud=true ones live in HUD space under the top chips.
var floaters: Array = []
var coins: Array = []       ## Coin particles flying from the drop dial.
var coin_pulse := 0.0       ## Seconds left of the gold icon's 1.15x pulse as a coin lands.
const COINS_MAX := 5
const COIN_FLIGHT := 0.35   ## Seconds per coin, dial to gold chip.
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
var hint_quiet := 0.0       ## Seconds the hint stays held back (another message is up).
var hint_fade := 1.0
var hover_msg_at := -10.0   ## When the build preview last showed its own label.
var preview_at := -10.0     ## When the build preview (ghost tower or no-entry mark) last showed.
var music_slider: HSlider
var sfx_slider: HSlider

var tex := {}
var muzzle := {}            ## Muzzle distance from the tower centre at Lv1 size, per turret texture.
var glow_tips := {}         ## Sniper L3: its two rail tips (offsets from the centre, turret pointing up, Lv1 size).
var mount_r := {}           ## Drawn reach behind the pivot per turret texture (world px).
var pad_tint := Color.WHITE ## Modulate taking the painted pad's mean color to PAD_FACE.
var turret_k := {}          ## Draw scale per turret texture (see TURRET_ART reach), times 1 / PAINT_PX.
var dirt_tex: CanvasTexture
var sfx := {}
var sfx_cooldown := {}
var players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
var pebbles_for: Sim        ## The Sim the visual-only caches below were made for.
var scatter := {}           ## Ground detail per side (visual only), rebuilt for each Sim.
var frame_decor: Array = [] ## Trees, bushes and rocks framing the field (visual only).
var path_fx := {}           ## Edge stones per side (visual only).
var river_fx: Array = []    ## Lily pads and reed tufts on the river (visual only).
var cloud_tex: Texture2D    ## One soft cloud shadow, drawn a few times drifting over the field.

var ground: ColorRect
var vignette: ColorRect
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
var gold_chip := Rect2(200, 6, 90, 36)   ## HUD rect of the gold chip.
var income_chip := Rect2(300, 6, 90, 36)
var ui_root: Control
var ui_k := 1.0             ## UI scale over the canvas (1 on 16:9 and wider).
var ui_size := Sim.WORLD    ## UI space size in UI pixels.
var two_rows := false       ## Tray in two rows (narrow, tall screens).
var gold_shown := 0.0       ## Gold number ticks toward the real value.
var income_punch := 0.0
var hurt_vignette := 0.0
var fx: Array = []          ## Visual-only effects (gate bursts).
var swarm_count := {}       ## Planes drawn so far per lane, for their V formation.
var gate_extra := {}        ## Per lane: troops at the gate not drawn (in the badge).
const GATE_ZONE := 80.0     ## Lane distance counted as "at the gate".
const GATE_SHOWN := 8
const GATE_VS := 2          ## Swarm V's drawn at a gate; the badge counts the rest.
var stack_n := {}           ## Ground token -> troops drawn as one stack with it ("xN" badge).
const STACK_K := 0.3        ## Stack only tokens closer than this many disc diameters.
var swarm_vs := []          ## This frame's Swarm V's: shared bar, ring and taper (see _plan_swarms).
var lane_count := {}        ## Troops drawn so far per lane, for their column offsets.
var vrng := RandomNumberGenerator.new()  ## Visual randomness, kept apart from the game's.
var wave_banner_at := -10.0  ## When the last wave arrived (for its banner).
var wave_banner_index := 0
var touch_input := false    ## Last input was a touch (hides the keys line).
var px_scale := 1.0         ## Physical pixels per world pixel.
var vfx: Vfx                ## Particles and ground marks (scripts/vfx.gd).
var ground_col := Color("8a6a48")  ## Debris and dust color of this map's road.
var biome := {}             ## This map's biome (scripts/biomes.gd).
var biome_name := ""
var decor_tint := DECOR_TINT ## Shade on painted decor (the meadow's only).
var meadow_tex := {}        ## The meadow's own decor textures, kept while another biome swaps them out.


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Gfx.load_fonts()
	# Mouse-to-touch emulation makes every desktop report a touchscreen, so
	# start from the platform and then follow the last input actually used.
	# On the web build the browser says whether its main pointer is a
	# finger (a tablet in desktop mode has no web_android/web_ios feature;
	# DisplayServer.is_touchscreen_available() is true on every desktop
	# too, with touch emulated from the mouse).
	touch_input = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	if not touch_input and OS.has_feature("web"):
		# Ask for a number: a JS boolean can come back as an int, and
		# comparing int == bool is a script error that aborts _ready.
		var coarse: Variant = JavaScriptBridge.eval("window.matchMedia('(pointer: coarse)').matches ? 1 : 0", true)
		touch_input = typeof(coarse) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL] and int(coarse) == 1
	_load_settings()
	_load_assets()
	_build_ground()
	vfx = Vfx.new()
	add_child(vfx)
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_new_game("Normal")
	paused = true
	_show_screen("menu")


func _load_assets() -> void:
	for name in ["tower_base", "debris", "blast", "spark", "fire", "tree_big", "tree_small", "bush",
			"rock_a", "rock_b", "rock_c", "tree_round", "hq_you", "hq_foe"]:
		tex[name] = load("res://assets/sprites/%s.png" % name)
	for lv in [1, 2, 3]:
		var bp := "res://assets/sprites/tower_base_l%d.png" % lv
		if ResourceLoader.exists(bp):
			tex["tower_base_l%d" % lv] = load(bp)
	for type in MONSTER_ART:
		tex["monster_" + type] = load("res://assets/sprites/monster_%s.png" % type)
	for type in TROOP_ART:
		for team in ["you", "foe"]:
			tex["troop_%s_%s" % [type, team]] = load("res://assets/sprites/troop_%s_%s.png" % [type, team])
	# Derived art (outlined planes, steel turrets, grey card copies) and the
	# turret metrics are baked by tests/bake_assets.gd into assets/baked/:
	# making them here took most of the startup time (per-pixel GDScript is
	# slow, more so on the web).
	if bake_now or not _load_baked():
		if not bake_now:
			push_warning("assets/baked/ is missing or stale: run tests/bake_assets.gd (startup is slower without it)")
		_derive_assets()
	# Ground textures, repeating (the river and lawn sample them in the
	# ground shader; the path draws world-anchored regions of the dirt).
	dirt_tex = CanvasTexture.new()
	dirt_tex.diffuse_texture = load("res://assets/sprites/ground_dirt.jpg")
	dirt_tex.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	dirt_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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


const BAKED_DIR := "res://assets/baked/"
const BAKED_TEX := ["troop_swarm_you", "troop_swarm_foe", "gun_1", "gun_2", "gun_3",
	"tower_base_grey", "gun_1_grey", "cannon_1_grey", "frost_1_grey", "sniper_1_grey"]
var bake_now := false        ## Set by tests/bake_assets.gd: derive everything instead of loading it.


## Loads what _derive_assets makes, from assets/baked/. False if it's missing
## (then the game derives it at startup, slower).
func _load_baked() -> bool:
	# JSON files are imported as JSON resources: load() works in the editor
	# and in exports (the raw file isn't in the pack).
	var path := BAKED_DIR + "meta.json"
	if not ResourceLoader.exists(path):
		return false
	var meta: Dictionary = (load(path) as JSON).data
	for key in BAKED_TEX:
		if not ResourceLoader.exists(BAKED_DIR + key + ".png"):
			return false
	for key in BAKED_TEX:
		tex[key] = load(BAKED_DIR + key + ".png")
	for type in TURRET_ART:
		for lv in [1, 2, 3]:
			var key := "%s_%d" % [type, lv]
			if not tex.has(key):
				tex[key] = load("res://assets/sprites/%s.png" % TURRET_ART[type].files[lv - 1])
	var pt: Array = meta.pad_tint
	pad_tint = Color(pt[0], pt[1], pt[2])
	turret_k = meta.turret_k
	muzzle = meta.muzzle
	mount_r = meta.mount_r
	for key in meta.glow_tips:
		glow_tips[key] = meta.glow_tips[key].map(func(v): return Vector2(v[0], v[1]))
	return true


## Writes the derived art and metrics to `dir` (see _load_baked).
func save_baked(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for key in BAKED_TEX:
		var img: Image = tex[key].get_image()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.save_png(dir.path_join(key + ".png"))
	var tips := {}
	for key in glow_tips:
		tips[key] = glow_tips[key].map(func(v): return [v.x, v.y])
	var meta := {"pad_tint": [pad_tint.r, pad_tint.g, pad_tint.b], "turret_k": turret_k,
		"muzzle": muzzle, "mount_r": mount_r, "glow_tips": tips}
	var f := FileAccess.open(dir.path_join("meta.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "\t"))


func _derive_assets() -> void:
	# Planes get a crisp 1.5px #1B2230 outline, so three in a V stay apart.
	for team in ["you", "foe"]:
		tex["troop_swarm_" + team] = _outlined(tex["troop_swarm_" + team], 1.5 * PAINT_PX, TOWER_OUTLINE)
	var bimg: Image = tex.tower_base.get_image()
	if bimg.is_compressed():
		bimg.decompress()
	var sum := Vector3.ZERO
	var n := 0.0
	for y in range(0, bimg.get_height(), 2):
		for x in range(0, bimg.get_width(), 2):
			var p := bimg.get_pixel(x, y)
			if p.a > 0.8:
				sum += Vector3(p.r, p.g, p.b)
				n += 1.0
	sum /= maxf(n, 1.0)
	pad_tint = Color(PAD_FACE.r / sum.x, PAD_FACE.g / sum.y, PAD_FACE.b / sum.z)
	# Turrets per level, stored as gun_1, gun_2 ... whatever their file. The
	# bitmap is centred on the swivel; the muzzle sits just inside its reach.
	for type in TURRET_ART:
		var art: Dictionary = TURRET_ART[type]
		for lv in [1, 2, 3]:
			var key := "%s_%d" % [type, lv]
			var t: Texture2D = load("res://assets/sprites/%s.png" % art.files[lv - 1])
			if art.steel:
				t = _steel(t, "res://assets/sprites/%s_trim.png" % art.files[lv - 1])
			tex[key] = t
			var w := t.get_width() / PAINT_PX
			turret_k[key] = minf(art.reach / (w / 2.0), TURRET_PLATE / _plate_radius(t)) \
				* art.get("fit", [1.0, 1.0, 1.0])[lv - 1]
			muzzle[key] = _muzzle_reach(t) * turret_k[key]
			if key == "sniper_3":
				glow_tips[key] = _rail_tips(t).map(func(v): return v * turret_k[key])
			var timg := t.get_image()
			if timg.is_compressed():
				timg.decompress()
			var used := timg.get_used_rect()
			mount_r[key] = (used.end.y - t.get_height() / 2.0) / PAINT_PX * turret_k[key]
	# 60% desaturated copies for the Build cards you can't afford yet (after
	# the steel recolor, so a grey Gun is still steel).
	for name in ["tower_base", "gun_1", "cannon_1", "frost_1", "sniper_1"]:
		var img: Image = tex[name].get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				img.set_pixel(x, y, Color(lerpf(c.r, l, 0.6), lerpf(c.g, l, 0.6), lerpf(c.b, l, 0.6), c.a))
		img.generate_mipmaps()
		tex[name + "_grey"] = ImageTexture.create_from_image(img)


## Grass, river and the fade past the world edge: one shader on a rect that
## always covers the whole screen, drawn behind everything else.
func _build_ground() -> void:
	ground = ColorRect.new()
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/ground.gdshader")
	mat.set_shader_parameter("grass_tex", load("res://assets/sprites/ground_grass.jpg"))
	mat.set_shader_parameter("water_tex", load("res://assets/sprites/ground_water.jpg"))
	ground.material = mat
	add_child(ground)
	vignette = ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vmat := ShaderMaterial.new()
	vmat.shader = load("res://assets/shaders/vignette.gdshader")
	vignette.material = vmat
	add_child(vignette)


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
	_apply_biome(Biomes.name_for(sim.map_index))
	if vfx != null:
		vfx.clear()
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
		_spawn_vfx()
		# Slow frames (an old phone): fewer particles until it recovers.
		vfx.quality = maxf(0.35, vfx.quality - 0.04) if delta > 1.0 / 40.0 else minf(1.0, vfx.quality + 0.005)
		var vd := minf(delta, 0.1) * speed
		vfx.view = _view_world()
		vfx.update(vd)
		vfx.ambient(vd)
		for s in sim.sides:
			vfx.keep_smoke(s.base_pos(), 1.0 - clampf(float(s.lives) / 12.0, 0.0, 1.0), vd)
	elif screen == "menu":
		vfx.view = _view_world()
		vfx.update(delta)
		vfx.ambient(delta)
	_sounds_from_events(delta)
	_animate_towers(delta)
	_juice(delta)
	_update_hints(delta)
	if selected_tower != null and not me.towers.has(selected_tower):
		selected_tower = null
	toast_time -= delta
	bad_spot_time -= delta
	if screen == "over":
		# Stat rows count up one by one, each with a tick.
		var before := over_time
		over_time += delta
		for i in over_stats.get("rows", []).size():
			var at: float = 0.4 + i * 0.25
			if before < at and over_time >= at:
				_play("click", -12.0)
	_mood()
	_refresh_ui()
	queue_redraw()


const DECOR_KINDS := {"tree_big": "tree_big", "tree_small": "tree_small", "tree_round": "tree_round",
	"bush": "bush", "rock_a": "rock", "rock_b": "rock", "rock_c": "rock", "hq_you": "hq_you", "hq_foe": "hq_foe"}


## Dresses the field in a biome: textures, decor art, colors, ambient life.
func _apply_biome(name: String) -> void:
	if name == biome_name or ground == null:
		return
	biome_name = name
	biome = Biomes.get_biome(name)
	if meadow_tex.is_empty():
		for kind in DECOR_KINDS:
			meadow_tex[kind] = tex[kind]
	for kind in DECOR_KINDS:
		tex[kind] = meadow_tex[kind]
		if biome.decor != "":
			var path := Biomes.DIR + "%s/%s.png" % [biome.decor, DECOR_KINDS[kind]]
			if kind == "rock_b" and ResourceLoader.exists(path.replace("rock", "rock_b")):
				path = path.replace("rock", "rock_b")
			if ResourceLoader.exists(path):
				tex[kind] = load(path)
	for prop in biome.props:
		var cut: int = prop.find("_")
		var path := Biomes.DIR + "%s/%s.png" % [prop.substr(0, cut), prop.substr(cut + 1)]
		tex[prop] = load(path) if ResourceLoader.exists(path) else null
	decor_tint = DECOR_TINT if biome.decor == "" else {}
	var mat := ground.material as ShaderMaterial
	mat.set_shader_parameter("grass_tex", load(biome.grass))
	mat.set_shader_parameter("water_tex", load(biome.water))
	mat.set_shader_parameter("me_grass", biome.me_grass)
	mat.set_shader_parameter("foe_grass", biome.foe_grass)
	mat.set_shader_parameter("water", biome.water_col)
	mat.set_shader_parameter("bank", biome.bank)
	mat.set_shader_parameter("wet_bank", biome.wet_bank)
	mat.set_shader_parameter("water_mode", biome.water_mode)
	mat.set_shader_parameter("lawn_contrast", biome.lawn[0])
	mat.set_shader_parameter("lawn_flat", biome.lawn[1])
	mat.set_shader_parameter("lawn_sat", biome.lawn[2])
	if biome.has("grass_mean"):
		mat.set_shader_parameter("grass_mean", biome.grass_mean)
	if biome.has("water_mean"):
		mat.set_shader_parameter("water_mean", biome.water_mean)
	dirt_tex.diffuse_texture = load(biome.dirt)
	ground_col = biome.ground_col
	self_modulate = biome.grade
	if vfx != null:
		vfx.biome = name
	_mood()


## Starts the particles for each new game effect (each is seen once).
func _spawn_vfx() -> void:
	for e in sim.effects:
		if e.has("_v"):
			continue
		e._v = true
		match e.kind:
			"shot":
				var to: Vector2 = e.pos
				var dir: Vector2 = (to - e.from).normalized()
				var big: bool = e.tower == "sniper"
				vfx.tracer(_drawn_at(e.from) + dir * 14.0, to, e.ttl, Color(1.0, 0.8, 0.45, 0.8) if not big
					else Color(1.0, 0.9, 0.6, 1.0), 7.0 if not big else 10.0)
				vfx.later(e.ttl, func(): vfx.impact(to, dir, big))
			"boom":
				var at: Vector2 = e.pos
				var r: float = e.radius
				vfx.tracer(_drawn_at(e.from), at, 0.06, Color(1.0, 0.6, 0.3, 0.9), 9.0)
				vfx.later(0.06, func(): vfx.explosion(at, r, ground_col))
			"frost":
				var at: Vector2 = e.pos
				var r: float = e.radius
				vfx.tracer(_drawn_at(e.from), at, 0.06, Color(0.5, 0.85, 1.0, 0.9), 9.0)
				vfx.later(0.06, func(): vfx.frost_burst(at, r))
			"death":
				var vis: Dictionary = e.get("vis", {})
				vfx.death(vis.get("last", e.pos), e.size, e.type, MONSTER_ART.has(e.type), ground_col)
			"build":
				vfx.build(e.pos, ground_col)
			"upgrade":
				vfx.upgrade(e.pos, 2)
			"hit_base":
				vfx.base_hit(e.pos)


## After a loss the battlefield slowly darkens and loses some color.
func _mood() -> void:
	var k := 0.0
	if screen == "over" and not over_win:
		k = clampf(over_time / 1.5, 0.0, 1.0)
	# A cool dark grade: the ground 55% desaturated (so the lawn's green
	# never turns olive) and everything multiplied by a slate blue
	# (#8590A3): moody, but path and grass stay apart.
	modulate = Color.WHITE.lerp(Color(0.52, 0.565, 0.64), k)
	var mat := ground.material as ShaderMaterial
	mat.set_shader_parameter("desaturate", k * 0.55)
	var gr: Color = biome.get("grade", Color.WHITE)
	mat.set_shader_parameter("tint", Vector3(gr.r, gr.g, gr.b) * Vector3(1, 1, 1).lerp(Vector3(0.52, 0.565, 0.64), k))


## Screen layout. The canvas is stretched (canvas_items, aspect expand) so
## the logical screen is 1280 wide on 4:3 (1280x960) and 720 tall on wide
## screens. The 1280x720 world is centered horizontally; the HUD hugs the
## real top edge and the tray the real bottom edge. When the window is
## smaller than 1280x720 but taller than 16:9 (a 1024x768 tablet), the UI
## layer is scaled back up by `ui_k` so text keeps its size in physical
## pixels, and the tray splits into two rows to fit the narrower UI space.
func _layout() -> void:
	var vp := get_viewport_rect().size
	var s := 1.0
	var win := Vector2(get_window().size)
	if DisplayServer.get_name() != "headless" and win.x > 0.0:
		s = win.x / vp.x
	_layout_for(vp, s)


## `vp` is the logical screen size, `s` the physical pixels per logical one.
func _layout_for(vp: Vector2, s: float) -> void:
	px_scale = s
	var k := maxf(1.0, 1.0 / s)
	var field := FIELD_BOTTOM - FIELD_TOP
	var two := vp.x / k < _tray_width() + 16.0
	if k > 1.0 and (HUD_H + (TRAY2_H if two else TRAY1_H)) * k > vp.y - field:
		k = 1.0
	two = vp.x / k < _tray_width() + 16.0
	ui_k = k
	ui_size = (vp / k).floor()
	two_rows = two
	# Put the field (river at y=344) in the middle of the band between the
	# HUD and the tray. On 16:9 this is exactly the old layout.
	var hud_b := HUD_H * k
	var tray_t := vp.y - (TRAY2_H if two else TRAY1_H) * k
	var oy := (hud_b + tray_t) / 2.0 - (FIELD_TOP + FIELD_BOTTOM) / 2.0
	if vp.y - Sim.WORLD.y < 1.0:
		oy = 0.0
	base_offset = Vector2(floorf((vp.x - Sim.WORLD.x) / 2.0), floorf(oy))
	position = base_offset
	ground.position = -base_offset - Vector2(40, 40)
	ground.size = vp + Vector2(80, 80)
	(ground.material as ShaderMaterial).set_shader_parameter("origin", ground.position)
	if ui != null:
		ui.scale = Vector2(k, k)
		ui_root.position = Vector2.ZERO
		ui_root.size = ui_size
		hud.size = ui_size
		_layout_tray()
		_place_panel()
		# Vignette over the visible ground: the screen down to the tray.
		vignette.position = -base_offset
		vignette.size = Vector2(vp.x, _tray_band().position.y * k if hud.visible else vp.y)
		(vignette.material as ShaderMaterial).set_shader_parameter("size", vignette.size)


## World position to UI-layer position.
func _to_ui(p: Vector2) -> Vector2:
	return (p + base_offset) / ui_k


func _group_widths() -> Array:
	return [PAD * 2 + TOWER_W * 4 + GAP * 3, PAD * 2 + TROOP_W * 5 + GAP * 4,
		PAD * 2 + UTIL_W * 2 + GAP]


func _tray_width() -> float:
	var w := _group_widths()
	return w[0] + w[1] + w[2] + GUTTER * 2


## Places the Build, Send and Fast/Menu groups along the bottom edge: one
## row packed in the middle (spread to the corners on wide screens), or two
## centered rows on narrow ones.
func _layout_tray() -> void:
	var w := _group_widths()
	var gh := BTN_H + PAD * 2
	var pad_y := PAD
	var u := ui_size
	tray_groups.clear()
	var tw := TOWER_W
	var cw := TROOP_W
	if two_rows:
		# Two centered rows of the same width and left edge: Build +
		# Fast/Menu on top, Send below (contents centered in the cards), and the Build
		# cards widen so the top row ends exactly where Send does. The rows
		# fill the width up to TRAY2_SIDE margins (cards up to 190px).
		pad_y = PAD_Y2
		gh = BTN_H + pad_y * 2
		cw = clampf(floorf((u.x - TRAY2_SIDE * 2.0 - PAD * 2 - GAP * 4) / 5.0), TROOP_W2, TROOP_W2_MAX)
		var row := PAD * 2 + cw * 5 + GAP * 4
		var build_w: float = row - GUTTER - w[2]
		tw = floorf((build_w - PAD * 2 - GAP * 3) / 4.0)
		build_w = PAD * 2 + tw * 4 + GAP * 3
		var x0 := floorf((u.x - row) / 2.0)
		var y2 := u.y - 4.0 - gh
		var y1 := y2 - 23.0 - gh
		tray_groups.append(Rect2(x0, y1, build_w, gh))
		tray_groups.append(Rect2(x0, y2, row, gh))
		tray_groups.append(Rect2(x0 + row - w[2], y1, w[2], gh))
	else:
		var y := u.y - 1.0 - gh
		var total := _tray_width()
		if u.x >= total + 100.0:
			# Build pinned left, Fast/Menu pinned right (in thumb reach on
			# wide phones), Send halfway between them. The room beyond 24px
			# gaps widens the cards (Build up to 130px, Send up to 156px,
			# contents centered), so the tray reads as one row, not islands.
			var extra: float = u.x - 20.0 - w[0] - w[1] - w[2] - 48.0
			tw = minf(TOWER_W + floorf(extra / 9.0), 130.0)
			extra -= (tw - TOWER_W) * 4.0
			cw = minf(TROOP_W + floorf(extra / 5.0), TROOP_W2_MAX)
			var bw := PAD * 2 + tw * 4 + GAP * 3
			var sw := PAD * 2 + cw * 5 + GAP * 4
			var spare: float = (u.x - 20.0 - bw - sw - w[2]) / 2.0
			tray_groups.append(Rect2(10, y, bw, gh))
			tray_groups.append(Rect2(floorf(10.0 + bw + spare), y, sw, gh))
			tray_groups.append(Rect2(u.x - 10.0 - w[2], y, w[2], gh))
		else:
			var gx := floorf((u.x - total) / 2.0)
			for i in 3:
				tray_groups.append(Rect2(gx, y, w[i], gh))
				gx += w[i] + GUTTER
	var x := tray_groups[0].position.x + PAD
	for type in tower_buttons:
		_place_button(tower_buttons[type], Vector2(x, tray_groups[0].position.y + pad_y), tw)
		x += tw + GAP
	x = tray_groups[1].position.x + PAD
	for type in troop_buttons:
		_place_button(troop_buttons[type], Vector2(x, tray_groups[1].position.y + pad_y), cw)
		x += cw + GAP
	x = tray_groups[2].position.x + PAD
	btn_speed.position = Vector2(x, tray_groups[2].position.y + pad_y)
	btn_pause.position = Vector2(x + UTIL_W + GAP, tray_groups[2].position.y + pad_y)


func _place_button(b: Button, at: Vector2, width: float) -> void:
	b.custom_minimum_size = Vector2(width, BTN_H)
	b.size = Vector2(width, BTN_H)
	b.position = at
	b.pivot_offset = b.size / 2.0


## The tray's own band along the bottom edge (tabs excluded), in UI pixels.
## Nothing playable is ever under it: _layout_for() keeps the field above.
func _tray_band() -> Rect2:
	var y := ui_size.y
	for g in tray_groups:
		y = minf(y, g.position.y - 3.0)
	return Rect2(0, y, ui_size.x, ui_size.y - y)


## The playable field (both halves) in UI pixels.
func _field_ui() -> Rect2:
	var a := _to_ui(Vector2(0, FIELD_TOP))
	var b := _to_ui(Vector2(Sim.WORLD.x, FIELD_BOTTOM))
	return Rect2(a, b - a)


## Top of the tray (tabs included), in UI pixels.
func _tray_top() -> float:
	var y := ui_size.y
	for g in tray_groups:
		y = minf(y, g.position.y - 22.0)
	return y


func _juice(delta: float) -> void:
	shake = maxf(0.0, shake - delta)
	position = base_offset
	if shake > 0.0:
		position += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 16.0
	hurt_time -= delta
	hurt_vignette = maxf(0.0, hurt_vignette - delta)
	drop_punch = maxf(0.0, drop_punch - delta)
	income_punch = maxf(0.0, income_punch - delta)
	# The gold number counts up to a payout but drops at once when spending.
	if me.gold < gold_shown or screen == "menu":
		gold_shown = me.gold
	else:
		gold_shown = move_toward(gold_shown, me.gold, maxf((me.gold - gold_shown) * delta * 7.0, 20.0 * delta))
	for f in floaters:
		if f.get("wait", 0.0) > 0.0:
			f.wait -= delta
		else:
			f.ttl -= delta
	floaters = floaters.filter(func(f): return f.ttl > 0.0)
	coin_pulse = maxf(0.0, coin_pulse - delta)
	for c in coins:
		c.t += delta
		if c.t >= c.delay + COIN_FLIGHT:
			coin_pulse = 0.1
	coins = coins.filter(func(c): return c.t < c.delay + COIN_FLIGHT)
	for e in fx:
		e.t += delta
	fx = fx.filter(func(e): return e.t < e.life)
	# Summon buttons squash (0.92), overshoot (1.05) and settle.
	for type in btn_squash.keys():
		btn_squash[type] -= delta
		var b: Button = troop_buttons[type]
		b.pivot_offset = b.size / 2.0
		var t := 1.0 - clampf(btn_squash[type] / 0.3, 0.0, 1.0)
		var k := 1.0
		if t < 0.25:
			k = lerpf(1.0, 0.92, t / 0.25)
		elif t < 0.6:
			k = lerpf(0.92, 1.05, (t - 0.25) / 0.35)
		else:
			k = lerpf(1.05, 1.0, (t - 0.6) / 0.4)
		b.scale = Vector2(k, k)
		if btn_squash[type] <= 0.0:
			b.scale = Vector2.ONE
			btn_squash.erase(type)


func _float_text(text: String, pos: Vector2, color: Color, size := 18, ttl := 1.0,
		in_hud := false) -> void:
	floaters.append({"text": text, "pos": pos, "ttl": ttl, "max": ttl,
		"color": color, "size": size, "hud": in_hud})


## HUD floaters: "+N" next to the gold chip on a payout, "+N/drop" under
## the income chip on a summon. There is only ever one of each kind. The
## gold one always shows the drop that just landed (so it matches the
## "+N/drop" chip) and only appears once the coins have arrived; summons
## close together add up, since each one raises the income.
func _hud_float(amount: int, suffix: String, color: Color) -> void:
	var anchor := "income" if suffix != "" else "gold"
	var wait := 0.5 if anchor == "gold" else 0.0
	for f in floaters:
		if f.hud and f.anchor == anchor:
			f.amount = amount if anchor == "gold" else f.amount + amount
			f.text = "+%d%s" % [f.amount, suffix]
			f.ttl = f.max
			f.wait = wait
			return
	_float_text("+%d%s" % [amount, suffix], Vector2.ZERO, color, 22 if suffix == "" else 18,
		0.9 if suffix == "" else 1.3, true)
	floaters[-1].amount = amount
	floaters[-1].anchor = anchor
	floaters[-1].wait = wait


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
	# One message at a time: while a toast, a touch preview or the build
	# preview's own label ("Need 55 more gold") is up, the hint fades out
	# and waits, and comes back 1.5s after the other message clears.
	# "Tap one of your towers" also waits while a build preview is up: it
	# would contradict the action on screen.
	if toast_time > 0.0 or pending_spot != null or anim - hover_msg_at < 0.15 \
			or (hint_step == 2 and anim - preview_at < 0.15):
		hint_quiet = 1.5
	else:
		hint_quiet = maxf(0.0, hint_quiet - delta)
	hint_fade = move_toward(hint_fade, 0.0 if hint_quiet > 0.0 else 1.0, delta * (12.0 if hint_quiet > 0.0 else 5.0))
	if hint_quiet > 0.0 and fmod(hint_age, HINT_CYCLE) < HINT_SHOW:
		return
	hint_age += delta


## 0..1 visibility of the current hint (fades in and out, comes back later).
func _hint_alpha() -> float:
	if hints_done or paused or sim.winner >= 0 or hint_seen_step != hint_step:
		return 0.0
	if selected_tower != null or (hint_step == 2 and anim - preview_at < 0.15):
		return 0.0
	var t := fmod(hint_age, HINT_CYCLE)
	if t > HINT_SHOW:
		return 0.0
	return clampf(minf(t * 5.0, (HINT_SHOW - t) * 5.0), 0.0, 1.0) * hint_fade


## The tray button the current hint is about, if any.
func _hint_target() -> Button:
	match hint_step:
		0: return tower_buttons[build_type]
		1: return troop_buttons["runner"]
		3: return tower_buttons["cannon"]
	return null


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
					hurt_vignette = 0.5
			"drop":
				if ours:
					_on_drop(e.amount)
			"kill":
				if ours:
					_play("coin", -10.0, 0.08)
			"wave":
				wave_banner_at = anim
				wave_banner_index = e.index
				_play("summon", -4.0)
				if e.index == 0:
					_toast("Wild monsters attack BOTH sides every %ds. Towers stop them; troops don't."
						% int(Balance.WAVE_INTERVAL), false, 4.0)
	sim.events.clear()


## Gold payout: the dial punches and coins fly to the gold chip.
func _on_drop(amount: int) -> void:
	drop_punch = 0.3
	_hud_float(amount, "", Gfx.GOLD)
	# At most COINS_MAX coins in flight; a payout while they fly only
	# bumps the "+N" pill.
	var room := COINS_MAX - coins.size()
	for i in room:
		coins.append({"t": 0.0, "delay": i * 0.05})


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


## Remember whether the player is on touch or keyboard and mouse, so the
## keyboard shortcuts line only shows for the latter. Sees every event,
## including ones the buttons take.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		set_touch_input(true)
	elif event is InputEventKey or (event is InputEventMouseMotion
			and event.device != InputEvent.DEVICE_ID_EMULATION):
		set_touch_input(false)


func set_touch_input(on: bool) -> void:
	if on == touch_input:
		return
	touch_input = on
	if ov_panel != null:
		# The menu loses its keyboard line on touch (and its 24px).
		if screen != "":
			ov_panel.size = _page_size(screen)
			_place_panel()
		ov_panel.queue_redraw()


## A page's panel size: the menu is 24px shorter on touch, with no keys line.
func _page_size(name: String) -> Vector2:
	var size: Vector2 = PAGE_SIZE[name]
	if name == "menu" and touch_input:
		size.y -= 24.0
	return size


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
	# Tapping one of your towers opens its upgrade panel. The hit area is the
	# drawn tower (half the minimum spacing), so neighbours never share one;
	# the nearest wins.
	var hit = null
	var best := Balance.TOWER_SPACING / 2.0
	for t in me.towers:
		var d: float = t.pos.distance_to(pos)
		if d <= best:
			best = d
			hit = t
	if hit != null:
		selected_tower = null if selected_tower == hit else hit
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
		_flash(pos, "Can't build here: %s." % _spot_reason(pos).to_lower())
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
		bad_spot_time = 0.0
		if is_touch:
			show_hover = false


## Short message in the pill. Info goes at the top center under the dial;
## errors pass `at` (a UI point) and show right next to the finger.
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
	_refresh_ui()


func _on_troop_button(type: String) -> void:
	if paused:
		return
	if sim.summon(me, type):
		_play("summon", -6.0)
		_toast("%s sent: %s" % [Balance.TROOPS[type].name, Balance.TROOPS[type].blurb], false, 1.5)
		_hud_float(Balance.TROOPS[type].income, "/drop", Gfx.GO)
		income_punch = 0.35
		btn_squash[type] = 0.3
	else:
		var b: Button = troop_buttons[type]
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
		for i in 180:
			confetti.append({"x": randf(), "y": randf_range(-1.2, 0.0),
				"v": randf_range(0.12, 0.3), "rot": randf() * TAU, "spin": randf_range(-6, 6),
				"sway": randf() * TAU, "c": colors[i % colors.size()],
				"s": randf_range(6.0, 11.0), "ribbon": false})
		# A few larger ribbons that tumble slowly.
		for i in 8:
			confetti.append({"x": (i + randf()) / 8.0, "y": randf_range(-1.2, 0.0),
				"v": randf_range(0.09, 0.16), "rot": randf() * TAU, "spin": randf_range(-2, 2),
				"sway": randf() * TAU, "c": colors[i % colors.size()], "s": 14.0, "ribbon": true})
	_play("win" if over_win else "lose")
	floaters.clear()
	coins.clear()
	_show_screen("over")


# --- Drawing: world ------------------------------------------------------------

func _draw() -> void:
	if pebbles_for != sim:
		pebbles_for = sim
		scatter.clear()
		path_fx.clear()
		frame_decor = _make_frame()
		river_fx = _make_river()
		swarm_count.clear()
		lane_count.clear()
	# A crowd at a gate shows its first GATE_SHOWN troops; the rest are
	# counted in the gate's "+N" badge instead of piling up on screen.
	for s in sim.sides:
		var order: Array = s.troops.duplicate()
		order.sort_custom(func(a, b): return a.dist > b.dist)
		for t in order:
			_ensure_vis(s, t)
	var hidden := {}
	gate_extra.clear()
	for s in sim.sides:
		var near: Array = s.troops.filter(func(t): return t.dist < GATE_ZONE)
		gate_extra[s.id] = 0
		# Front first: at most GATE_SHOWN troops, of those at most
		# GATE_VS Swarm V's, and no ground token closer than 0.7 of a disc
		# to the one ahead, so a queue reads as spaced tokens, not a chain.
		# Troops further on are always drawn, as towers shoot at them.
		near.sort_custom(func(a, b): return a.dist > b.dist)
		var shown := 0
		var vs := {}
		var last_ground = null
		for t in near:
			var plane: bool = t.type == "swarm"
			var hide := shown >= GATE_SHOWN
			if plane and not vs.has(t.vis.v):
				hide = hide or vs.size() >= GATE_VS
			if not plane and last_ground != null and not hide:
				var d := 2.0 * maxf(_ua(t.type).disc, _ua(last_ground.type).disc) \
					* clampf(1.0 / px_scale, 1.0, 1.2)
				hide = last_ground.dist - t.dist < 0.7 * d
			if hide:
				hidden[t] = true
				gate_extra[s.id] += 1
			else:
				shown += 1
				if plane:
					vs[t.vis.v] = true
				else:
					last_ground = t
	_plan_ground(hidden)
	_plan_swarms(hidden)
	for s in sim.sides:
		_draw_scatter(s)
	_draw_frame()
	for s in sim.sides:
		_draw_lane(s)
	_draw_river()
	vfx.draw_layer(self, Vfx.GROUND)
	_draw_clouds()
	for s in sim.sides:
		# A crown within 30px of a tower thins to 60%, so a tower built
		# against a tree reads as standing beside it, not clipping into it.
		var thin := {}
		for d in s.decor:
			var a := 1.0
			if d.kind.begins_with("tree") or d.kind == "bush":
				for t in s.towers:
					var gap: float = d.pos.distance_to(t.pos) - DECOR_PX[d.kind] * 0.4 - TOWER_R
					a = minf(a, lerpf(0.6, 1.0, clampf(gap / 30.0, 0.0, 1.0)))
			thin[d] = a
			var big: bool = d.kind.begins_with("tree")
			_shadow(self, d.pos + (Vector2(6, 8) if big else Vector2(3, 5)),
				DECOR_PX[d.kind] * 0.45, (0.3 if big else 0.28) * a)
		for d in s.decor:
			# Drawn by a size ladder (pebble < bush < rock < tower < tree);
			# the blocking radius stays the Sim's.
			var k: float = DECOR_PX[d.kind] / (FRAME_R[d.kind] * 2.0)
			var tint: Color = decor_tint.get(d.kind, Color.WHITE)
			tint.a = thin[d]
			var w := _sway_of(d.kind, d.pos)
			_spr(self, tex[d.kind], d.pos, sin(d.angle) * 0.25 + w.x, k * w.y, tint)
	for s in sim.sides:
		_draw_base(s)
	# Towers back to front, so close neighbours overlap like real objects.
	var towers := []
	for s in sim.sides:
		for t in s.towers:
			towers.append([s, t])
	towers.sort_custom(func(a, b): return a[1].pos.y < b[1].pos.y)
	# All pads first, then all turrets back to front, so a long barrel
	# swings over a close neighbour's pad but never under it; the level
	# pips last, so no barrel hides them.
	var fits := {}
	var lay := _pad_layout()
	for i in lay.size():
		fits[_pad_towers[i]] = lay[i]
	for pair in towers:
		_draw_tower(pair[0], pair[1], 1, 1.0, fits[pair[1]])
	for pair in towers:
		# A pad moved or shrunk (by the road or a neighbour) carries its
		# turret with it: on the pad's centre, at most the pad's scale, so
		# it never overhangs.
		var f: Dictionary = fits[pair[1]]
		_draw_tower(pair[0], pair[1], 2, minf(_crowd_k(pair[1], towers), f.k), f)
	for pair in towers:
		if pair[1].level > 1:
			var f: Dictionary = fits[pair[1]]
			_rim_pips(f.c, pair[1].level, pair[1].aim, f.k, f.away)
	# Footfall dust lies on the ground, under the units.
	for e in fx:
		if e.kind == "dust":
			var dk: float = e.t / e.life
			for i in 3:
				var o: Vector2 = Vector2(cos(i * 2.1 + e.pos.x), sin(i * 2.1 + e.pos.y)) * e.r * 0.6 * (0.5 + dk)
				draw_circle(e.pos + o, e.r * (0.5 + 0.8 * dk), Color(0.86, 0.78, 0.62, 0.32 * (1.0 - dk)))
	# Ground troops, then the planes flying over them.
	# Within a lane the troop furthest along is drawn last, so a column
	# reads front to back like a marching line.
	for flying in [false, true]:
		for s in sim.sides:
			var group: Array = s.troops.filter(func(t): return (t.type in FLYERS) == flying)
			group.sort_custom(func(a, b): return a.dist < b.dist)
			for t in group:
				if not hidden.has(t):
					_draw_troop(s, t)
	_draw_swarm_vs()
	_draw_effects()
	vfx.draw_layer(self, Vfx.OVER)
	# Base numbers go over the troops, so they stay readable in a crowd.
	for s in sim.sides:
		_draw_lives(s)
	for e in fx:
		var k: float = e.t / e.life
		match e.kind:
			"gate":
				draw_arc(e.pos, 10.0 + 22.0 * k, 0, TAU, 28, Color(e.team, 0.9 * (1.0 - k)), 4.0 * (1.0 - k) + 1.0, true)
			"smoke":
				# Muzzle smoke: drifts along `vel`, grows and thins out.
				var sp: Vector2 = e.pos + e.vel * e.t
				draw_circle(sp, e.r * (0.6 + 1.2 * k), Color(e.col, 0.45 * (1.0 - k) * (1.0 - k)))
			"shell":
				# A spent casing kicked out of the Gun, spinning to the ground.
				var cp: Vector2 = e.pos + e.vel * e.t + Vector2(0, 30.0 * e.t * e.t)
				var cd := Vector2.RIGHT.rotated(e.t * 25.0) * 1.8
				draw_line(cp - cd, cp + cd, Color(0.95, 0.75, 0.35, 1.0 - k), 1.6, true)
			"drop":
				# Goo droplet from a burst Slime.
				var dp: Vector2 = e.pos + e.vel * k
				draw_circle(dp, e.r * (1.0 - 0.5 * k), Color(e.col, 1.0 - k))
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
		var c := Color(Gfx.BAD, minf(1.0, bad_spot_time * 2.5))
		draw_line(bad_spot + Vector2(-10, -10), bad_spot + Vector2(10, 10), c, 5)
		draw_line(bad_spot + Vector2(-10, 10), bad_spot + Vector2(10, -10), c, 5)


func _lane_rects(s: Side, grow: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var pts := s.lane.points
	for i in pts.size() - 1:
		out.append(Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1]).grow(grow))
	return out


func _lane_layers(s: Side, layers: Array) -> void:
	for layer in layers:
		for r in _lane_rects(s, layer[0]):
			draw_rect(r, layer[1])


func _draw_lane(s: Side) -> void:
	var half := Balance.PATH_WIDTH / 2.0
	# Lanes are straight horizontal and vertical pieces, so each layer is a
	# set of overlapping rectangles: shadow, edge, then a fill that gets
	# lighter toward the middle (a soft inner shadow).
	# Trodden grass along the path, then the path's shadow: one outline
	# polygon each, so the see-through layers never double up at bends.
	for poly in Geometry2D.offset_polyline(s.lane.points, half + 9.0, Geometry2D.JOIN_MITER, Geometry2D.END_SQUARE):
		draw_colored_polygon(poly, Color(biome.trodden, 0.14))
	for poly in Geometry2D.offset_polyline(s.lane.points, half + 5.0, Geometry2D.JOIN_MITER, Geometry2D.END_SQUARE):
		draw_colored_polygon(_offset(poly, Vector2(0, 3)), Color(0, 0, 0, 0.16))
	if not path_fx.has(s.id):
		path_fx[s.id] = _make_path_fx(s)
	_draw_dirt(s)
	_draw_spawn(s)


## The road itself (its dark edge, the painted dirt and the stones on
## it), all opaque. With `clip`, only the part inside that rect. (Pads
## beside the road are drawn whole and clear of it, see _pad_fit.)
func _draw_dirt(s: Side, clip := Rect2()) -> void:
	var half := Balance.PATH_WIDTH / 2.0
	for layer in [[half + 3.0, biome.edge[0]], [half + 1.0, biome.edge[1]]]:
		for r in _lane_rects(s, layer[0]):
			if clip.has_area():
				r = r.intersection(clip)
			if r.has_area():
				draw_rect(r, layer[1])
	# The painted dirt, world-anchored so the pieces join without seams.
	# Drawn in 1px steps from dark at the edge to full in the middle (every
	# step opaque, so overlaps at the bends never double up): a soft dip.
	var k := dirt_tex.diffuse_texture.get_width() / DIRT_TILE
	var dt: Color = biome.get("dirt_tint", Color.WHITE)
	for i in 7:
		var f := i / 6.0
		var shade := lerpf(0.66, 1.0, 1.0 - pow(1.0 - f, 2.0))
		for r in _lane_rects(s, half - i):
			if clip.has_area():
				r = r.intersection(clip)
			if r.has_area():
				draw_texture_rect_region(dirt_tex, r, Rect2(r.position * k, r.size * k),
					Color(shade * 1.02, shade, shade * 0.97) * dt)
	# A few small stones along the inner edges.
	for st in path_fx[s.id].stones:
		if clip.has_area() and not clip.grow(4.0).has_point(st.pos):
			continue
		_spr(self, tex[st.tex], st.pos + Vector2(0.8, 1.2), st.angle, st.scale, Color(0, 0, 0, 0.18))
		_spr(self, tex[st.tex], st.pos, st.angle, st.scale, Color(0.92, 0.86, 0.78))


## Placement keeps a tower's centre Balance.TOWER_RADIUS from the road's
## edge and Balance.TOWER_SPACING from other towers, but its drawn pad,
## rim and team ring are wider. Drawing only (shots, range and taps keep
## the sim position): every field pad is laid out together (_pad_layout),
## each pad's centre and scale solved at once against the road and its
## neighbours. Pads are pushed off every close road piece and off every
## close neighbour pad (neighbours weigh twice a road piece), each at most
## PAD_SHIFT px from its tower, and only where that is not enough do they
## shrink: to clear the road's dark edge by 1 px and their neighbours'
## rings by PAD_GAP, a shared overlap split evenly, never below PAD_MIN
## (PAD_JAM in a pocket packed solid, where the road shoves pads into
## each other).
## The turret goes with its pad (centred on it, scaled with it). Where
## even PAD_MIN is short of the road, the ring rests on the road's dark
## edge (at most a few px, under a contact shadow, see _draw_tower): it
## reads as standing on the verge. The faint outer glow and the drop
## shadow are held inside the free room round the pad.
const PAD_EDGE := RIM_OUT + 3.8     ## Outer radius of the pad's solid team ring.
const PAD_LINE := 0.8               ## The ring's dark outer line, past PAD_EDGE.
const PAD_SHIFT := 10.0
const PAD_MIN := 0.78               ## Floor when neighbours crowd a pad...
const PAD_ROAD_MIN := 0.82          ## ...and when only the road does.
const PAD_JAM := 0.7               ## Only in a pocket packed solid.
const PAD_GAP := 2.0                ## Least gap between two neighbours' ring lines.
const PAD_GLOW := RIM_OUT + 6.5     ## Outer radius of the pad's faint team glow.


## The nearest point of the drawn road (either lane, dark edge included)
## to `p`.
func _road_near(p: Vector2) -> Vector2:
	var best := INF
	var at := p
	for s in sim.sides:
		for r in _lane_rects(s, Balance.PATH_WIDTH / 2.0 + 3.0):
			var q := p.clamp(r.position, r.end)
			if p.distance_to(q) < best:
				best = p.distance_to(q)
				at = q
	return at


func _road_gap(p: Vector2) -> float:
	return p.distance_to(_road_near(p))


## Outer radius of a pad's ring line at scale `k`.
static func _pad_r(k: float) -> float:
	return PAD_EDGE * k + PAD_LINE


## The largest pad scale whose ring line clears the road's dark edge at
## road gap `g`, never below PAD_ROAD_MIN (corner pads keep their size;
## where that is short the ring rests on the dark edge).
static func _pad_k_road(g: float) -> float:
	return clampf((g - PAD_LINE) / PAD_EDGE, PAD_ROAD_MIN, 1.0)


var _pad_towers := []        ## The towers the cached pad layout was solved for.
var _pad_fits := []          ## Their fits, in the same order, see _pad_layout.
var _pad_clip := true


## How each field tower's pad is drawn, one fit per tower in _pad_towers
## order (both sides' towers in build order): {"c": its centre, "k":
## its scale (its turret is drawn at most this big too), "room": how far
## its glow and shadow may reach from c, "away": the unit direction away
## from a close road (zero when none), "touch": true when the ring rests
## on the road's dark edge}. Deterministic (towers in build order, fixed
## steps) and cached: solved again only when a tower is built or sold.
func _pad_layout() -> Array:
	var all := []
	for s in sim.sides:
		all.append_array(s.towers)
	var same := all.size() == _pad_towers.size() and _pad_clip == clip_pads
	if same:
		for i in all.size():
			if not is_same(all[i], _pad_towers[i]):
				same = false
				break
	if same:
		return _pad_fits
	_pad_towers = all
	_pad_clip = clip_pads
	_pad_fits = []
	var n := all.size()
	var c := []
	var k := []
	for t in all:
		c.append(t.pos)
		k.append(1.0)
	if not clip_pads:
		for i in n:
			_pad_fits.append({"c": c[i], "k": 1.0, "room": INF, "away": Vector2.ZERO, "touch": false})
		return _pad_fits
	var rects: Array[Rect2] = []
	for s in sim.sides:
		rects.append_array(_lane_rects(s, Balance.PATH_WIDTH / 2.0 + 3.0))
	# Close pairs only (two pads can only meet within this).
	var pairs := []
	for i in n:
		for j in range(i + 1, n):
			if all[i].pos.distance_to(all[j].pos) < (_pad_r(1.0) + PAD_SHIFT) * 2.0 + PAD_GAP:
				pairs.append([i, j])
	for rnd in 6:
		# Relax the centres at the current scales: a few small Jacobi
		# steps apart from close neighbours, each followed by pushes off
		# the road, so a neighbour never shoves a pad onto the road.
		for it in 12:
			var push := []
			push.resize(n)
			push.fill(Vector2.ZERO)
			var moved := false
			for p in pairs:
				var i: int = p[0]
				var j: int = p[1]
				var need: float = _pad_r(k[i]) + _pad_r(k[j]) + PAD_GAP
				var v: Vector2 = c[i] - c[j]
				var d := v.length()
				if d < need:
					var dir: Vector2 = v / d if d > 0.01 else (all[i].pos - all[j].pos).normalized()
					push[i] += dir * (need - d) * 0.5
					push[j] -= dir * (need - d) * 0.5
			for i in n:
				if push[i].length() > 0.01:
					moved = true
					c[i] = all[i].pos + (c[i] + push[i] * 0.6 - all[i].pos).limit_length(PAD_SHIFT)
			for sub in 4:
				for i in n:
					var need: float = _pad_r(k[i]) + 1.0
					var rp := Vector2.ZERO
					for r in rects:
						var q: Vector2 = (c[i] as Vector2).clamp(r.position, r.end)
						var d: float = c[i].distance_to(q)
						if d > 0.01 and d < need:
							rp += (c[i] - q) / d * (need - d)
					if rp.length() > 0.01:
						moved = true
						c[i] = all[i].pos + (c[i] + rp * 0.6 - all[i].pos).limit_length(PAD_SHIFT)
			if not moved:
				break
		# Then shrink what still does not fit, by half the shortfall each
		# round (so the centres get another go), all of it in the last.
		var rate := 1.0 if rnd == 5 else 0.5
		for i in n:
			var kr := _pad_k_road(_road_gap(c[i]))
			if kr < k[i]:
				k[i] = maxf(PAD_MIN, lerpf(k[i], kr, rate))
		for p in pairs:
			var i: int = p[0]
			var j: int = p[1]
			var over: float = _pad_r(k[i]) + _pad_r(k[j]) + PAD_GAP - c[i].distance_to(c[j])
			if over > 0.0:
				var dk := over * rate / 2.0 / PAD_EDGE
				k[i] = maxf(PAD_MIN, k[i] - dk)
				k[j] = maxf(PAD_MIN, k[j] - dk)
	# A pocket packed solid (the road pushing pads into each other): a
	# pair still short of the gap at PAD_MIN shrinks a little more, to
	# PAD_JAM at most.
	for p in pairs:
		var i: int = p[0]
		var j: int = p[1]
		var over: float = _pad_r(k[i]) + _pad_r(k[j]) + PAD_GAP - c[i].distance_to(c[j])
		if over > 0.0:
			k[i] = maxf(PAD_JAM, k[i] - over / 2.0 / PAD_EDGE)
			k[j] = maxf(PAD_JAM, k[j] - over / 2.0 / PAD_EDGE)
	# Last resort: ease both pads of a pair still short of the gap back
	# toward their towers. Towers stand TOWER_SPACING apart, and two
	# PAD_JAM pads there keep the gap, so no pad ever draws over another.
	var eased := {}
	for it in 24:
		var any := false
		for p in pairs:
			var i: int = p[0]
			var j: int = p[1]
			if c[i].distance_to(c[j]) < _pad_r(k[i]) + _pad_r(k[j]) + PAD_GAP - 0.05:
				any = true
				eased[i] = true
				eased[j] = true
				c[i] = (c[i] as Vector2).lerp(all[i].pos, 0.25)
				c[j] = (c[j] as Vector2).lerp(all[j].pos, 0.25)
		if not any:
			break
	# Eased back toward the road, a pad may shrink to PAD_JAM to clear it.
	for i in eased:
		var g := _road_gap(c[i])
		k[i] = minf(k[i], maxf(PAD_JAM, (g - PAD_LINE) / PAD_EDGE))
	for i in n:
		var fit := {"c": c[i], "k": k[i], "room": INF, "away": Vector2.ZERO, "touch": false}
		var near := _road_near(c[i])
		var g: float = c[i].distance_to(near)
		if g < PAD_GLOW + 6.0:
			if g > 0.01:
				fit.away = (c[i] - near) / g
			fit.room = g - 0.5
			fit.touch = PAD_EDGE * k[i] > g - 0.5
		# The glow and shadow never reach into a neighbour's ring either.
		for p in pairs:
			if p[0] == i or p[1] == i:
				var o: int = p[1] if p[0] == i else p[0]
				fit.room = minf(fit.room, c[i].distance_to(c[o]) - _pad_r(k[o]) - 0.5)
		fit.room = maxf(fit.room, _pad_r(k[i]))
		_pad_fits.append(fit)
	return _pad_fits


## Where the tower standing at sim position `p` is drawn (its pad's
## centre), or `p` itself when no tower stands there.
func _drawn_at(p: Vector2) -> Vector2:
	for i in _pad_towers.size():
		if _pad_towers[i].pos == p and i < _pad_fits.size():
			return _pad_fits[i].c
	return p


func _pad_fit(t: Dictionary) -> Dictionary:
	var fits := _pad_layout()
	for i in _pad_towers.size():
		if is_same(_pad_towers[i], t):
			return fits[i]
	return {"c": t.pos, "k": 1.0, "room": INF, "away": Vector2.ZERO, "touch": false}


var clip_pads := true        ## Off only for art line-ups that stand towers on the road.
var pad_room := INF          ## While a field pad draws: how far its glow and shadow may reach.


## Purely visual ground detail on top of the painted lawn: worn, trodden
## dirt on the inside of each bend, where walkers cut the corner, and a
## few small painted pebbles. Placed off the path and away from the base
## and the blocking decor. They sit under everything, so towers can be
## built over them and they never hide units.
func _draw_scatter(s: Side) -> void:
	if not scatter.has(s.id):
		scatter[s.id] = _make_scatter(s)
	for d in scatter[s.id]:
		if d.kind in ["tuft", "flowers", "stones", "prop"]:
			_draw_ground_detail(d)
			continue
		if d.kind == "scuff":
			# One merged outline per layer, so overlapping blobs never
			# double-darken into a smudge (a soft core and edge, at most 0.14).
			for poly in d.polys:
				draw_colored_polygon(poly, Color(biome.scuff, 0.07))
		else:
			_spr(self, tex[d.tex], d.pos + Vector2(1, 2), d.angle, d.scale, Color(0, 0, 0, 0.2))
			_spr(self, tex[d.tex], d.pos, d.angle, d.scale, d.color)


func _make_scatter(s: Side) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.map_index * 31 + s.id * 7 + 3
	var out := []
	var field: Rect2 = s.field.grow(-14.0)
	var pts := s.lane.points
	for i in range(1, pts.size() - 1):
		var into := ((pts[i - 1] - pts[i]).normalized() + (pts[i + 1] - pts[i]).normalized()).normalized()
		var c: Vector2 = pts[i] + into * (Balance.PATH_WIDTH / 2.0 + 13.0)
		var blobs := []
		for k in rng.randi_range(5, 7):
			blobs.append([c + Vector2(rng.randf_range(-13, 13), rng.randf_range(-13, 13)), rng.randf_range(7.0, 14.0)])
		var polys := []
		for grow in [1.0, 0.6]:
			var merged := []
			for b in blobs:
				var circle := PackedVector2Array()
				for q in 20:
					circle.append(b[0] + Vector2.RIGHT.rotated(q * TAU / 20.0) * b[1] * grow)
				merged = _union(merged, circle)
			polys.append_array(merged)
		out.append({"kind": "scuff", "pos": c, "polys": polys})
	var n_scuff := out.size()
	var tries := 0
	while out.size() < 4 + n_scuff and tries < 1200:
		tries += 1
		var p := Vector2(rng.randf_range(field.position.x, field.end.x), rng.randf_range(field.position.y, field.end.y))
		if s.lane.distance_to(p) < Balance.PATH_WIDTH / 2.0 + 16.0:
			continue
		if p.distance_to(s.base_pos()) < 56.0:
			continue
		var clear := true
		for d in s.decor:
			if p.distance_to(d.pos) < d.radius + 14.0:
				clear = false
		for o in out:
			if p.distance_to(o.pos) < 90.0:
				clear = false
		if not clear:
			continue
		out.append({"kind": "pebble", "pos": p, "angle": rng.randf_range(-0.3, 0.3),
			"tex": ["rock_a", "rock_c"][rng.randi() % 2], "scale": rng.randf_range(0.11, 0.15),
			"color": Color(0.9, 0.9, 0.86)})
	out.append_array(_make_props(s, rng, out))
	out.append_array(_make_ground_detail(s, out))
	return out


## Low ground detail for the open lawn inside the path loops: painted
## grass tufts (filled blades, darker green at the root to yellow-green at
## the tip), a few small flower clusters and flat stones. Purely visual and flat (only a faint shadow), at low contrast,
## drawn under everything: towers build right over them and troops walk
## over them, so they may sit on buildable lawn. Never on the road or its
## trodden edge, near a base or on the map's decor.
func _make_ground_detail(s: Side, taken: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.map_index * 53 + s.id * 11 + 5
	var out := []
	var field: Rect2 = s.field.grow(-18.0)
	var half := Balance.PATH_WIDTH / 2.0
	var kinds := ["tuft", "flowers", "tuft", "stones", "prop", "tuft", "prop", "tuft"]
	var flower_cols := [Color("f4efe0"), Color("f2d65c"), Color("e9b7d0"), Color("c9b8f0")]
	var lane_gap := func(p: Vector2) -> float:
		var d := INF
		for o in sim.sides:
			d = minf(d, o.lane.distance_to(p))
		return d
	for tries in 1500:
		if out.size() >= 24:
			break
		var p := Vector2(rng.randf_range(field.position.x, field.end.x), rng.randf_range(field.position.y, field.end.y))
		if lane_gap.call(p) < half + 20.0 or p.distance_to(s.base_pos()) < 64.0 \
				or p.distance_to(s.lane.points[0]) < 50.0:
			continue
		var kind: String = kinds[out.size() % kinds.size()]
		var props: Array = biome.props.filter(func(n): return tex.get(n) != null)
		if kind == "flowers" and not biome.flowers:
			kind = "prop"
		if kind == "prop" and props.is_empty():
			kind = "tuft"
		var clear := true
		for d in s.decor:
			if p.distance_to(d.pos) < d.radius + 12.0:
				clear = false
		for o in taken:
			if p.distance_to(o.pos) < 30.0:
				clear = false
		for o in out:
			if p.distance_to(o.pos) < 50.0:
				clear = false
		if not clear:
			continue
		var it := {"kind": kind, "pos": p}
		match kind:
			"prop":
				it.tex = props[rng.randi() % props.size()]
				it.angle = rng.randf_range(-0.6, 0.6)
				it.scale = rng.randf_range(0.19, 0.25)
			"tuft":
				# 6-9 tapered blades fanning up from one root, 10-14 px.
				var blades := []
				var n := rng.randi_range(6, 9)
				for k in n:
					var b := p + Vector2(rng.randf_range(-4.5, 4.5), rng.randf_range(-1.0, 1.5))
					var a := lerpf(-0.75, 0.75, (k + rng.randf_range(0.0, 1.0)) / n)
					var tip := b + Vector2(sin(a), -cos(a)) * rng.randf_range(6.5, 11.0)
					blades.append([b, tip, rng.randf_range(1.8, 2.6), rng.randf() < 0.35])
				it.blades = blades
			"flowers":
				# 3-5 small flowers: round petals and a warm centre.
				var dots := []
				var col: Color = flower_cols[rng.randi() % flower_cols.size()]
				for k in rng.randi_range(3, 5):
					dots.append([p + Vector2(rng.randf_range(-9.0, 9.0), rng.randf_range(-6.0, 6.0)),
						rng.randf_range(2.6, 3.4), col if rng.randf() < 0.75 else flower_cols[0], rng.randf() * TAU])
				it.dots = dots
			"stones":
				var st := []
				for k in rng.randi_range(2, 3):
					st.append([p + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-4.0, 4.0)),
						rng.randf_range(0.07, 0.1), rng.randf_range(-0.5, 0.5), ["rock_a", "rock_c"][rng.randi() % 2]])
				it.stones = st
		out.append(it)
	return out


func _draw_ground_detail(d: Dictionary) -> void:
	match d.kind:
		"prop":
			var t: Texture2D = tex.get(d.tex)
			if t != null:
				_spr(self, t, d.pos + Vector2(1.5, 2.5), d.angle, d.scale, Color(0, 0, 0, 0.22))
				_spr(self, t, d.pos, d.angle, d.scale, Color(0.96, 0.96, 0.96))
		"tuft":
			# A faint soft shadow under the root, then each blade as a filled
			# taper: #5E9A34 body (a few darker #4A7F2A) to a #A8D45A tip.
			draw_set_transform(d.pos + Vector2(1.0, 1.5), 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, 7.0, Color(0.08, 0.16, 0.04, 0.08), true, -1.0, true)
			draw_set_transform(Vector2.ZERO)
			for b in d.blades:
				var root: Vector2 = b[0]
				var tip: Vector2 = b[1]
				var side: Vector2 = (tip - root).normalized().orthogonal() * (b[2] / 2.0)
				var body: Color = biome.tuft[0] if b[3] else biome.tuft[1]
				draw_polygon(PackedVector2Array([root - side, root + side, tip]),
					PackedColorArray([Color(body, 0.8), Color(body, 0.8), Color(biome.tuft[2], 0.8)]))
		"flowers":
			for f in d.dots:
				var c: Vector2 = f[0]
				var r: float = f[1]
				draw_circle(c + Vector2(0.6, 1.0), r + 0.4, Color(Color("27461a"), 0.22), true, -1.0, true)
				for q in 5:
					var pc := c + Vector2.RIGHT.rotated(f[3] + q * TAU / 5.0) * r * 0.5
					draw_circle(pc, r * 0.55, Color(f[2], 0.85), true, -1.0, true)
				draw_circle(c, r * 0.36, Color(Color("e8a93a"), 0.9), true, -1.0, true)
		"stones":
			for st in d.stones:
				_spr(self, tex[st[3]], st[0] + Vector2(0.5, 0.8), st[2], st[1], Color(0, 0, 0, 0.12))
				_spr(self, tex[st[3]], st[0], st[2], st[1], Color(0.86, 0.86, 0.8, 0.7))


## Small painted props (a low bush, a pair of pebbles, a sapling) so the
## lawns inside the path loops are not bare. Visual only, and only where
## no tower can stand anyway: in the ring round a map's decor (inside its
## blocking radius plus Balance.TOWER_RADIUS) or in the lawn strip beside
## the road (closer than Balance.TOWER_RADIUS to its edge). Never on the
## road, near a base or a gate, or in the HUD band.
func _make_props(s: Side, rng: RandomNumberGenerator, taken: Array) -> Array:
	var out := []
	var field: Rect2 = s.field.grow(-16.0)
	var half := Balance.PATH_WIDTH / 2.0
	var spots := []
	for d in s.decor:
		# Just out from under the decor's crown, inside its blocking ring.
		var r0: float = maxf(d.radius + 2.0, DECOR_PX[d.kind] * 0.42)
		var r1: float = maxf(r0 + 1.0, d.radius + Balance.TOWER_RADIUS - 3.0)
		var a0 := rng.randf() * TAU
		for i in 3:
			var a := a0 + i * TAU / 3.0 + rng.randf_range(-0.5, 0.5)
			spots.append([d.pos + Vector2.RIGHT.rotated(a) * rng.randf_range(r0, r1), "near"])
	for i in 24:
		var seg := rng.randi_range(0, s.lane.points.size() - 2)
		var a: Vector2 = s.lane.points[seg]
		var b: Vector2 = s.lane.points[seg + 1]
		var q := a.lerp(b, rng.randf_range(0.2, 0.8))
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		spots.append([q + (b - a).normalized().orthogonal() * side * rng.randf_range(half + 7.0, half + 11.0),
			"edge"])
	var n_edge := 0
	for sp in spots:
		var p: Vector2 = sp[0]
		if not field.has_point(p) or p.distance_to(s.base_pos()) < 70.0 \
				or p.distance_to(s.lane.points[0]) < 60.0:
			continue
		# Off every road (props stay on the lawn), and somewhere no tower can
		# be built: by the road, or inside a decor's blocking ring.
		var lane_d := INF
		for o in sim.sides:
			lane_d = minf(lane_d, o.lane.distance_to(p))
		if lane_d < half + 7.0:
			continue
		var blocked := lane_d < half + Balance.TOWER_RADIUS
		for d in s.decor:
			if p.distance_to(d.pos) < d.radius + Balance.TOWER_RADIUS:
				blocked = true
		if not blocked:
			continue
		var clear := true
		for o in taken + out:
			if p.distance_to(o.pos) < (34.0 if o.kind == "prop" else 22.0):
				clear = false
		if not clear:
			continue
		if sp[1] == "edge":
			if n_edge >= 4:
				continue
			n_edge += 1
		# Edge props stay small (inside the 16px strip); by the decor a
		# sapling or a bigger bush may stand.
		var pick := rng.randi() % 3
		if sp[1] == "edge":
			pick = rng.randi() % 2
		match pick:
			0:
				out.append({"kind": "prop", "pos": p, "tex": "bush", "angle": rng.randf_range(-0.5, 0.5),
					"scale": rng.randf_range(0.14, 0.17) if sp[1] == "edge" else rng.randf_range(0.19, 0.23),
					"color": decor_tint.get("bush", Color.WHITE)})
			1:
				for k in 2:
					out.append({"kind": "prop", "pos": p + Vector2(k * 7.0 - 3.5, k * 3.0 - 1.5),
						"tex": ["rock_a", "rock_c"][(k + rng.randi()) % 2], "angle": rng.randf_range(-0.4, 0.4),
						"scale": rng.randf_range(0.13, 0.16) * (1.0 - k * 0.25), "color": Color(0.9, 0.9, 0.86)})
			2:
				out.append({"kind": "prop", "pos": p, "tex": "tree_small", "angle": rng.randf_range(-0.4, 0.4),
					"scale": rng.randf_range(0.36, 0.42), "color": decor_tint.get("tree_small", Color.WHITE)})
	return out


## `polys` (outlines, no holes) united with `p`.
func _union(polys: Array, p: PackedVector2Array) -> Array:
	var out := []
	for q in polys:
		var m := Geometry2D.merge_polygons(q, p)
		# Joined: one outline (plus any holes inside it, which are filled).
		m.sort_custom(func(a, b): return _area(a) > _area(b))
		if m.size() == 1 or Geometry2D.is_point_in_polygon(m[1][0], m[0]):
			p = m[0]
		else:
			out.append(q)
	out.append(p)
	return out


func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) / 2.0


## Framing greenery: clusters of painted trees, bushes and rocks that make
## the field look lush without getting in the way. They are purely visual,
## and every one sits only where nobody can build or walk: off the world
## (the margins wide and tall screens show), in the thin strips along the
## world edges and the river banks, and in the ring round each tree or
## rock that Maps already marks as blocking. _frame_clear() checks each
## sprite's whole footprint against the same rules as Sim.is_valid_spot.
func _draw_frame() -> void:
	# Only sprites that show enough of themselves on screen (above the
	# tray, when it is up): no slivers or clipped blobs at the edges.
	var view := _view_world()
	# The hedge only lines a world edge that is the screen edge; where the
	# margins show (wide screens), their tree clusters frame the field.
	var hedges := absf(base_offset.x) < 12.0
	# Small bushes, stars and stones only show whole (a cut one reads as a
	# sliver); big tree crowns may be cut, down to 40% on screen.
	var shown := frame_decor.filter(func(d): return _clear_of_hud(d) and (hedges if d.hedge else (
		_visible_part(view, d.pos, d.r) >= 0.4 if d.r >= 20.0 else _visible_part(view, d.pos, d.r * 1.25) >= 0.95)))
	# The hedge's dark bed, a 12px strip under its bushes.
	for d in shown:
		if d.hedge:
			var x0: float = 0.0 if d.pos.x < Sim.WORLD.x / 2.0 else Sim.WORLD.x - 12.0
			draw_rect(Rect2(x0, d.pos.y - 7.0, 12.0, 14.0), biome.get("hedge_bed", Color("2f5a23")))
	for d in shown:
		_shadow(self, d.pos + Vector2(4, 6) * minf(d.r / 20.0, 1.5), d.r * 0.9,
			0.08 if d.hedge else (0.3 if d.kind.begins_with("tree") else 0.22))
	for d in shown:
		var w := _sway_of(d.kind, d.pos)
		_spr(self, tex[d.kind], d.pos, d.angle + w.x, d.scale * w.y, d.tint)


## Framing decor stays out from under the HUD: out of the top 70 UI px
## and 60 UI px round the drop dial (for this layout), so the chips and
## the dial sit on clean lawn.
func _clear_of_hud(d: Dictionary) -> bool:
	var top: float = d.pos.y + base_offset.y - d.r * 0.8
	if top < 70.0 * ui_k:
		return false
	var dial := Vector2(get_viewport_rect().size.x / 2.0, 28.0 * ui_k) - base_offset
	return d.pos.distance_to(dial) > 60.0 * ui_k + d.r * 0.8


## Gentle wind on tree crowns: a turn of up to 1.5 degrees and a 2%
## swell on a 3s swing, phased by position so the field breathes in a soft
## wave (bushes at half that; rocks stay still).
func _sway(p: Vector2, amount := 1.0) -> Vector2:
	var ph := anim * 2.1 - p.x * 0.006 + p.y * 0.002
	return Vector2(sin(ph) * 0.026 * amount, 1.0 + 0.02 * amount * sin(ph * 1.3 + 0.7))


func _sway_of(kind: String, p: Vector2) -> Vector2:
	if kind.begins_with("tree"):
		return _sway(p)
	if kind == "bush":
		return _sway(p, 0.5)
	return Vector2(0.0, 1.0)


## The part of the world the player can see: the whole screen, minus the
## tray band while the tray shows.
func _view_world() -> Rect2:
	var vp := get_viewport_rect().size
	var bottom := vp.y
	if hud != null and hud.visible and not tray_groups.is_empty():
		bottom = _tray_band().position.y * ui_k
	return Rect2(-base_offset, Vector2(vp.x, bottom))


## Rough share (0..1) of a disc of radius `r` at `p` inside `view`.
func _visible_part(view: Rect2, p: Vector2, r: float) -> float:
	var n := 0
	var inside := 0
	for i in 7:
		for j in 7:
			var q := Vector2(i - 3, j - 3) / 3.0
			if q.length() > 1.0:
				continue
			n += 1
			if view.has_point(p + q * r):
				inside += 1
	return float(inside) / n


## Visual radius of each framing sprite per unit of draw scale.
const FRAME_R := {"tree_big": 64.0, "tree_round": 64.0, "tree_small": 31.0, "bush": 52.0,
	"rock_a": 35.0, "rock_b": 50.0, "rock_c": 41.0}


func _frame_item(rng: RandomNumberGenerator, kind: String, pos: Vector2, scale: float) -> Dictionary:
	var tint: Color = decor_tint.get(kind, Color(0.9, 0.9, 0.88) if biome_name == "meadow" else Color(0.95, 0.95, 0.95))
	# Each half's greens lean toward its own grass.
	if pos.y < Sim.WORLD.y / 2.0 and kind.begins_with("tree") or kind == "bush" and pos.y < 344.0:
		tint = tint * Color(1.04, 1.0, 0.9)
	tint = tint.lightened(rng.randf_range(-0.04, 0.05))
	# Painted art is lit from the top left: only a small turn, so the light agrees.
	return {"kind": kind, "pos": pos, "scale": scale, "angle": rng.randf_range(-0.25, 0.25),
		"r": FRAME_R[kind] * scale, "tint": tint, "hedge": false}


## True if a sprite of radius `r` at `p` touches nothing playable: no spot
## either side could build on, no path, gate or base, and no open water.
func _frame_clear(p: Vector2, r: float) -> bool:
	var tr := Balance.TOWER_RADIUS
	var pts := [p]
	for i in 8:
		pts.append(p + Vector2.RIGHT.rotated(i * TAU / 8.0) * r * 0.85)
	for q in pts:
		if absf(q.y - 344.0) < 10.0:
			return false
		for s in sim.sides:
			var lane_d: float = s.lane.distance_to(q)
			if lane_d < Balance.PATH_WIDTH / 2.0 + 6.0:
				return false
			if q.distance_to(s.base_pos()) < 46.0 or q.distance_to(s.spawn_pos()) < 42.0:
				return false
			if not s.field.grow(-tr).has_point(q) or lane_d < Balance.PATH_WIDTH / 2.0 + tr:
				continue
			if q.distance_to(s.base_pos()) < 30.0 + tr:
				continue
			var blocked := false
			for d in s.decor:
				if q.distance_to(d.pos) < d.radius + tr:
					blocked = true
			if not blocked:
				return false  # Someone could build right here.
	return true


func _make_frame() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.map_index * 97 + 11
	var out := []
	# 1. Around the trees and rocks the map already blocks: one or two
	# small bushes or stones at their foot, inside the blocked ring.
	for s in sim.sides:
		for d in s.decor:
			var want := 1 + rng.randi() % 2
			var base_a := rng.randf() * TAU
			for tries in 24:
				if want <= 0:
					break
				var kind: String = ["tree_small", "tree_small", "rock_a", "bush"][rng.randi() % 4]
				if d.kind.begins_with("rock") and kind == "rock_a":
					kind = "rock_c"
				var sc := rng.randf_range(0.26, 0.34) if kind == "tree_small" else rng.randf_range(0.17, 0.22)
				var it := _frame_item(rng, kind, Vector2.ZERO, sc)
				var a := base_a + tries * 2.4
				var dist: float = d.radius * rng.randf_range(0.7, 1.0)
				it.pos = d.pos + Vector2.RIGHT.rotated(a) * dist
				if _frame_clear(it.pos, it.r) and _frame_spaced(out, it, 0.7):
					out.append(it)
					want -= 1
	# 2. Clusters of two to four along the world edges and in the margins
	# past them: a big tree, then smaller bushes and a rock at its foot.
	# The left and right screen edges come first, walked in even steps
	# with trees half off-screen so they frame the lanes; then random
	# spots fill the margins wide and tall screens show.
	var anchors := []
	var cands := []
	for edge in [0.0, Sim.WORLD.x]:
		var y := 70.0 + rng.randf_range(0.0, 40.0)
		while y < 640.0:
			cands.append([Vector2(edge, y), edge])
			y += rng.randf_range(85.0, 125.0)
	for tries in 2500:
		cands.append([Vector2(rng.randf_range(-190.0, 1470.0), rng.randf_range(-70.0, 790.0)), -1.0])
	for c in cands:
		var p: Vector2 = c[0]
		var kind: String = ["tree_big", "tree_round", "tree_big"][rng.randi() % 3]
		var it := _frame_item(rng, kind, p, rng.randf_range(0.56, 0.62))
		if c[1] >= 0.0:
			# Pushed out until only its inner part shows.
			p.x += (it.r * rng.randf_range(0.42, 0.6)) * (-1.0 if c[1] == 0.0 else 1.0)
			p.y += rng.randf_range(-12.0, 12.0)
			it.pos = p
		var far := true
		for a in anchors:
			if a.pos.distance_to(p) < (130.0 if c[1] >= 0.0 else 165.0):
				far = false
		if not far or not _frame_clear(p, it.r):
			continue
		anchors.append(it)
		out.append(it)
		var extra := 1 + rng.randi() % 3
		for k in 16:
			if extra <= 0:
				break
			var sk: String = ["tree_small", "tree_small", "bush", "rock_b", "rock_a"][rng.randi() % 5]
			var sc: float = rng.randf_range(0.3, 0.42) if sk == "tree_small" else rng.randf_range(0.2, 0.28)
			var sat := _frame_item(rng, sk, Vector2.ZERO, sc)
			sat.pos = p + Vector2.RIGHT.rotated(rng.randf() * TAU) * (it.r * 0.8 + sat.r * rng.randf_range(0.3, 0.9))
			if _frame_clear(sat.pos, sat.r) and _frame_spaced(out, sat, 0.75):
				out.append(sat)
				extra -= 1
	# 3. A low hedge along the left and right world edges: dark painted
	# bushes packed in the 16px strip nobody can build on (towers at the
	# edge simply draw over it), with gaps for the gates, the bases and the
	# river, and a small tree crown poking out here and there.
	for edge in [0.0, Sim.WORLD.x]:
		var y := 52.0
		var inward := 1.0 if edge == 0.0 else -1.0
		while y < 650.0:
			var p := Vector2(edge + inward * rng.randf_range(4.0, 8.0), y)
			var gap := absf(y - 344.0) < 18.0
			for s in sim.sides:
				if p.distance_to(s.base_pos()) < 60.0 or p.distance_to(s.spawn_pos()) < 46.0 \
						or s.lane.distance_to(p) < Balance.PATH_WIDTH / 2.0 + 14.0:
					gap = true
			if not gap:
				var big := rng.randf() < 0.14
				var it := _frame_item(rng, "tree_small" if big else "bush", p,
					rng.randf_range(0.36, 0.42) if big else rng.randf_range(0.2, 0.26))
				it.hedge = true
				if biome_name == "meadow" and not big:
					it.tint = it.tint * Color(0.8, 0.88, 0.74)
				if big:
					it.pos.x += inward * 2.0
				out.append(it)
			y += rng.randf_range(10.0, 14.0)
	# 4. A few stones along the river banks.
	for tries in 400:
		var top := rng.randf() < 0.5
		var p := Vector2(rng.randf_range(20.0, 1260.0), 344.0 + (-1.0 if top else 1.0) * rng.randf_range(14.0, 17.0))
		var it := _frame_item(rng, ["rock_a", "rock_c"][rng.randi() % 2], p, rng.randf_range(0.13, 0.18))
		var near := 0
		for o in out:
			if o.pos.distance_to(p) < 160.0:
				near += 1
		if near == 0 and _frame_clear(p, it.r):
			out.append(it)
	# Back to front, so lower sprites overlap the ones behind them.
	out.sort_custom(func(a, b): return a.pos.y < b.pos.y)
	return out


## Not buried under another framing sprite (`k`: allowed overlap).
func _frame_spaced(items: Array, it: Dictionary, k: float) -> bool:
	for o in items:
		if o.pos.distance_to(it.pos) < (o.r + it.r) * k and o.r <= it.r * 1.5:
			return false
	return true


## A few small stones along the path's inner edges. Visual only.
func _make_path_fx(s: Side) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.map_index * 13 + s.id * 5 + 2
	var pts := s.lane.points
	var stones := []
	var half := Balance.PATH_WIDTH / 2.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var dir := (b - a).normalized()
		var d := rng.randf_range(20.0, 50.0)
		while d < a.distance_to(b) - 20.0:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			stones.append({"pos": a + dir * d + dir.orthogonal() * side * (half - 6.0),
				"tex": ["rock_a", "rock_c"][rng.randi() % 2], "scale": rng.randf_range(0.06, 0.085),
				"angle": rng.randf_range(-0.4, 0.4)})
			d += rng.randf_range(70.0, 130.0)
	return {"stones": stones}


## Lily pads on the water and reed tufts on both banks. Visual only.
func _make_river() -> Array:
	if biome.water_mode != 0:
		return []  # No lilies or reeds on ice or lava.
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.map_index * 41 + 9
	var out := []
	var used := []
	for i in 4:
		var x := rng.randf_range(60.0, 1220.0)
		for tries in 30:
			var ok := true
			for u in used:
				if absf(u - x) < 170.0:
					ok = false
			if ok:
				break
			x = rng.randf_range(60.0, 1220.0)
		used.append(x)
		for k in rng.randi_range(1, 3):
			out.append({"kind": "lily", "pos": Vector2(x + k * rng.randf_range(9.0, 12.0), 344.0 + rng.randf_range(-3.5, 3.5)),
				"r": rng.randf_range(3.6, 4.8), "angle": rng.randf() * TAU, "flower": k == 0 and rng.randf() < 0.5})
	for i in 6:
		var x := rng.randf_range(40.0, 1240.0)
		for tries in 30:
			var ok := true
			for u in used:
				if absf(u - x) < 90.0:
					ok = false
			if ok:
				break
			x = rng.randf_range(40.0, 1240.0)
		used.append(x)
		var top := i % 2 == 0
		var base := Vector2(x, 344.0 + (-13.0 if top else 15.0))
		var blades := []
		for k in rng.randi_range(4, 6):
			var bx := (k - 2.5) * 3.2 + rng.randf_range(-1.0, 1.0)
			var h := rng.randf_range(9.0, 14.0)
			blades.append([base + Vector2(bx, 0), base + Vector2(bx * 1.6 + rng.randf_range(-1.5, 1.5), -h)])
		out.append({"kind": "reed", "pos": base, "blades": blades})
	return out


func _draw_river() -> void:
	# Three sun glints riding the current (8px/s): a small four-point star
	# that twinkles but never fully goes, so a still frame shows them too.
	var span := Sim.WORLD.x + 80.0
	for i in (3 if biome.water_mode != 2 else 0):
		var x := fmod(i * span / 3.0 + 170.0 + anim * 8.0, span) - 40.0
		var p := Vector2(x, 344.0 + [-2.0, 2.5, 0.0][i])
		var tw := 0.55 + 0.45 * sin(anim * 2.3 + i * 2.1)
		var r := 2.5 + 1.5 * tw
		var c := Color(1.0, 1.0, 0.95, 0.35 + 0.4 * tw)
		draw_circle(p, r * 0.9, Color(1, 1, 1, 0.12 * tw))
		draw_line(p - Vector2(r, 0), p + Vector2(r, 0), c, 1.2, true)
		draw_line(p - Vector2(0, r * 0.7), p + Vector2(0, r * 0.7), c, 1.0, true)
		draw_circle(p, 1.0, Color(1, 1, 1, 0.8))
	for d in river_fx:
		match d.kind:
			"lily":
				# A round pad with a notch, a lighter vein, maybe a flower.
				var poly := PackedVector2Array()
				poly.append(d.pos)
				for i in 13:
					var a: float = d.angle + 0.5 + i * (TAU - 1.0) / 12.0
					poly.append(d.pos + Vector2.RIGHT.rotated(a) * d.r)
				draw_colored_polygon(_offset(poly, Vector2(0.6, 1.0)), Color(0.05, 0.15, 0.2, 0.25))
				draw_colored_polygon(poly, Color("5f9440"))
				draw_line(d.pos, d.pos + Vector2.RIGHT.rotated(d.angle + PI) * d.r * 0.7, Color("7cae4f"), 1.0, true)
				if d.flower:
					draw_circle(d.pos + Vector2(-1, -1), 1.8, Color("f6d6e4"))
					draw_circle(d.pos + Vector2(-1, -1), 0.8, Color("f2c94c"))
			"reed":
				for b in d.blades:
					draw_line(b[0] + Vector2(1, 1), b[1] + Vector2(1, 1), Color(0, 0, 0, 0.12), 2.0, true)
				for b in d.blades:
					draw_line(b[0], b[1], biome.tuft[0].darkened(0.1), 2.0, true)
				# Two cattail heads.
				for b in [d.blades[1], d.blades[-2]]:
					var tip: Vector2 = b[1]
					var dir: Vector2 = (b[1] - b[0]).normalized()
					draw_line(tip - dir * 4.0, tip, Color("7a5230"), 3.0, true)


func _offset(poly: PackedVector2Array, o: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in poly:
		out.append(q + o)
	return out


## Two or three faint cloud shadows drifting slowly across the field, under
## the towers and troops.
func _draw_clouds() -> void:
	if cloud_tex == null:
		cloud_tex = _make_cloud_tex()
	var span := Sim.WORLD.x + 2.0 * absf(base_offset.x) + 700.0
	for i in 3:
		var w := 300.0 + i * 40.0
		var h := w * 0.62
		var x := fmod(i * span / 3.0 + anim * 20.0, span) - 350.0 - absf(base_offset.x)
		var y: float = [120.0, 470.0, 280.0][i] + sin(anim * 0.05 + i) * 30.0
		draw_texture_rect(cloud_tex, Rect2(x, y - h / 2.0, w, h), false, Color(0, 0, 0, 0.08))


func _make_cloud_tex() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.035
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var q := Vector2(x, y) / (n - 1.0) * 2.0 - Vector2.ONE
			var fall := 1.0 - smoothstep(0.35, 1.0, q.length() + noise.get_noise_2d(x, y) * 0.45)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(fall, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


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
	if not s.queue.is_empty() and sim.winner < 0:
		# Troops waiting to come out: the gate glows in their team color.
		var g := 0.5 + 0.5 * sin(anim * 5.0)
		for i in 3:
			var rr := 14.0 + i * 7.0 + g * 3.0
			draw_circle(back + dir * 8.0, rr, Color(tint, (0.16 - i * 0.045) * (0.7 + 0.3 * g)))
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
	var waiting: int = s.queue.size() + gate_extra.get(s.id, 0)
	if waiting > 0 and sim.winner < 0:
		# "+N" waiting: a dark pill edged in the team color, 10px beyond the
		# gate post on the side away from the river, clear of the path and
		# its tokens, never on the water or the world edge.
		var outer := side if absf((back + side * w).y - 344.0) > absf((back - side * w).y - 344.0) else -side
		var post: Vector2 = back + outer * w
		var txt := "+%d" % waiting
		var pw := Gfx.width(txt, 16, Gfx.title_font) + 12.0
		var pr := Rect2(Vector2.ZERO, Vector2(pw, 26))
		var c: Vector2 = post + outer * (8.0 + 10.0 + (13.0 if absf(outer.y) > 0.5 else pw / 2.0)) + dir * 4.0
		c.x = clampf(c.x, pw / 2.0 + 4.0, Sim.WORLD.x - pw / 2.0 - 4.0)
		c.y = clampf(c.y, 344.0 + 30.0, 640.0 - 16.0) if c.y > 344.0 else clampf(c.y, 48.0 + 16.0, 344.0 - 30.0)
		pr.position = c - pr.size / 2.0
		Gfx.rounded(self, pr.grow(3.0), Color(0, 0, 0, 0.4), 16)
		Gfx.rounded(self, pr.grow(2.0), tint, 15)
		Gfx.rounded(self, pr, Color("10151f"), 13)
		Gfx.text(self, Vector2(pr.get_center().x, Gfx.baseline(pr.get_center().y, 16, Gfx.title_font)),
			txt, 16, Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)


## Base: the painted keep (its banners in the team color) on a dark
## ground pad ringed by its HP: the ring empties as lives go and turns red
## when low. The lives number sits on a pill at the keep's foot (drawn
## later, over the troops; see _draw_lives).
func _draw_base(s: Side) -> void:
	var b := s.base_pos()
	var team := Gfx.YOU if s == me else Gfx.FOE
	_shadow(self, b + Vector2(4, 8), 36.0, 0.3)
	draw_circle(b, 36.0, Color(Gfx.INK, 0.85))
	draw_arc(b, 33.0, 0, TAU, 48, Color(0, 0, 0, 0.45), 5.0, true)
	var frac := clampf(float(s.lives) / Balance.START_LIVES, 0.0, 1.0)
	var ring := team.lightened(0.15) if frac > 0.3 else Gfx.BAD
	draw_arc(b, 33.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, ring, 5.0, true)
	draw_circle(b, 30.0, Color(team.darkened(0.55), 0.9))
	var keep: Texture2D = tex["hq_you" if s == me else "hq_foe"]
	var bob := 1.0 + 0.012 * sin(anim * 1.7 + b.x)
	# About 90px across: the keep out-ranks every tower.
	_spr(self, keep, b + Vector2(0, -8), 0.0, 1.06 / PAINT_PX * bob)


## Lives on a dark pill with a team rim under the keep.
func _draw_lives(s: Side) -> void:
	var b := s.base_pos() + Vector2(0, 36)
	var team := Gfx.YOU if s == me else Gfx.FOE
	var txt := str(s.lives)
	var w := maxf(Gfx.width(txt, 22, Gfx.title_font) + 14.0, 30.0)
	var r := Rect2(b - Vector2(w / 2.0, 13.0), Vector2(w, 26.0))
	Gfx.rounded(self, r.grow(3.0), Color(0, 0, 0, 0.35), 15)
	Gfx.rounded(self, r.grow(2.0), team, 14)
	Gfx.rounded(self, r, Color("1e2530"), 12)
	Gfx.text(self, Vector2(b.x, Gfx.baseline(b.y, 22, Gfx.title_font)), txt, 22,
		Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)


## Level pips set into the bottom of the tower's own level rim, along its
## curve, so at the closest spacing they stay on this tower and never sit
## on the rim of the tower below.
## Level pips set into the rim along its bottom curve; while the barrel
## points down (60-120 degrees) they move to the top curve, off the barrel.
func _rim_pips(c: Vector2, level: int, aim: Vector2, k := 1.0, away := Vector2.ZERO) -> void:
	var down := aim.angle() > deg_to_rad(60.0) and aim.angle() < deg_to_rad(120.0)
	# Beside a road: on the side of the rim away from it.
	var mid := away.angle() if away != Vector2.ZERO else (-PI / 2.0 if down else PI / 2.0)
	var step := 0.47 / maxf(k, 0.6)
	for i in Balance.MAX_LEVEL:
		var a := mid + (i - 1.0) * step * (1.0 if down and away == Vector2.ZERO else -1.0)
		var p := c + Vector2(cos(a), sin(a)) * (RIM_BAND + 0.2) * k
		draw_circle(p, 4.3, Gfx.INK)
		draw_circle(p, 2.9, Gfx.GOLD if i < level else Color(1, 1, 1, 0.22))


## Turret scale for a tower with a close neighbour: at the closest legal
## spacing the turret is drawn 0.9x, so barrels overlap neighbours less.
func _crowd_k(t: Dictionary, towers: Array) -> float:
	var d := INF
	for pair in towers:
		if pair[1] != t:
			d = minf(d, t.pos.distance_to(pair[1].pos))
	return lerpf(0.9, 1.0, clampf((d - Balance.TOWER_SPACING) / 12.0, 0.0, 1.0))


## A tower on the field: `part` 1 is the pad (and range ring), 2 the
## turret, scaled by `tk` (see _crowd_k), both on the pad's centre `fit`
## (see _pad_fit).
func _draw_tower(s: Side, t: Dictionary, part: int, tk := 1.0, fit := {}) -> void:
	var spec := Balance.tower_stats(t.type, t.level)
	# Build: the tower drops onto its spot and settles (0.6x -> 1.08x -> 1x
	# over 0.4s); an upgrade pulses it.
	var pop := _tower_pop(t)
	if pop != 1.0 and not fit.is_empty():
		fit = fit.duplicate()
		fit.k = fit.k * pop
	var vang: float = t.get("va", t.aim.angle() + PI / 2.0)
	if t == selected_tower and part == 1:
		draw_circle(t.pos, spec.range, Color(1, 1, 1, 0.1))
		draw_arc(t.pos, spec.range, 0, TAU, 72, Color(1, 1, 1, 0.7), 2.0, true)
	# Recoil: the turret kicks back a touch right after firing.
	var spec_cd: float = spec.cooldown
	var recoil := clampf((t.cooldown - spec_cd + 0.12) / 0.12, 0.0, 1.0)
	if part == 1:
		if fit.is_empty():
			fit = _pad_fit(t)
		if fit.touch:
			# Resting on the road's dark edge: a thin contact shadow
			# (#2A1A10) under the ring, so it reads as standing on the verge.
			draw_circle(fit.c, PAD_EDGE * fit.k + 1.6, Color(Color("2a1a10"), 0.6), true, -1.0, true)
		pad_room = fit.room
		_tower_art(self, fit.c, t.type, fit.k, s == me, vang,
			recoil, 1.0, t == selected_tower, 1.0, false, t.level, false, part, tk)
		pad_room = INF
		return
	_tower_art(self, fit.get("c", t.pos), t.type, pop, s == me, vang,
		recoil, 1.0, t == selected_tower, 1.0, false, t.level, false, part, tk)
	if part == 2:
		_tower_charge(s, t, fit.get("c", t.pos), vang, spec, pop * tk)


func _tower_pop(t: Dictionary) -> float:
	var age: float = anim - t.get("born", -10.0)
	var pop := 1.0
	if age < 0.4:
		var u := age / 0.4
		pop = lerpf(0.6, 1.0, ease(u, 0.4)) + 0.08 * sin(u * PI)
	var up: float = anim - t.get("up_at", -10.0)
	if up < 0.35:
		pop *= 1.0 + 0.12 * sin(up / 0.35 * PI)
	return pop


## Before a shot: a Frost tower's crystal gathers a glow as it recharges,
## and a Sniper paints its target with a thin laser for its last 0.7s.
func _tower_charge(s: Side, t: Dictionary, c: Vector2, ang: float, spec: Dictionary, k: float) -> void:
	var tgt = t.get("vt", null)
	if tgt == null or not s.troops.has(tgt):
		return
	var key := "%s_%d" % [t.type, clampi(t.level, 1, 3)]
	var dir := Vector2.UP.rotated(ang)
	var tip: Vector2 = c + dir * muzzle[key] * LEVEL_STEP[clampi(t.level, 1, 3) - 1] * k
	match t.type:
		"frost":
			var ch := 1.0 - clampf(t.cooldown / spec.cooldown, 0.0, 1.0)
			var pulse := 0.85 + 0.15 * sin(anim * 18.0)
			draw_circle(tip, (2.0 + 5.0 * ch) * k, Color(0.6, 0.95, 1.0, 0.35 * ch * pulse))
			draw_circle(tip, (1.0 + 2.2 * ch) * k, Color(0.92, 1.0, 1.0, 0.8 * ch))
		"sniper":
			if t.cooldown < 0.7:
				var a: float = (0.7 - t.cooldown) / 0.7
				var to: Vector2 = tgt.get("vis", {}).get("last", tgt.pos)
				draw_line(tip, to, Color(1.0, 0.3, 0.25, 0.18 + 0.35 * a), 1.2, true)
				draw_circle(to, 2.0 + 2.0 * (1.0 - a), Color(1.0, 0.35, 0.3, 0.6 * a))


## Visual tower state, each frame: the turret turns smoothly toward its
## current target (the one the Sim would shoot) at a turret's pace, and
## idles in a slow scan when nothing is in range; a shot snaps it on
## target, kicks smoke out of the Cannon and casings out of the Gun.
func _animate_towers(delta: float) -> void:
	if sim == null:
		return
	for s in sim.sides:
		for t in s.towers:
			if not t.has("born"):
				t.born = anim if sim.time > 0.1 else -10.0
				t.va = t.aim.angle() + PI / 2.0
				t.lv_seen = t.level
				t.vcd = t.cooldown
			if t.level != t.lv_seen:
				t.lv_seen = t.level
				t.up_at = anim
			var spec := Balance.tower_stats(t.type, t.level)
			var tgt = sim._pick_target(s, t.pos, spec.range, t.type == "frost",
				"medic" if t.type == "sniper" else "")
			t.vt = tgt
			var want: float
			if tgt != null:
				want = (tgt.pos - t.pos).angle() + PI / 2.0
			else:
				# Idle scan: a slow look left and right around its last aim.
				want = t.aim.angle() + PI / 2.0 + sin(anim * 0.7 + t.pos.x * 0.05) * 0.6
			var turn_rate := 9.0 if tgt != null else 1.5
			if t.type == "cannon":
				turn_rate *= 0.6
			var diff := wrapf(want - t.va, -PI, PI)
			t.va += clampf(diff, -turn_rate * delta, turn_rate * delta)
			if t.cooldown > t.vcd + 0.05:
				# Just fired: on target, and the per-type kick.
				t.va = t.aim.angle() + PI / 2.0
				_on_tower_fired(s, t)
			t.vcd = t.cooldown


func _on_tower_fired(s: Side, t: Dictionary) -> void:
	var fit := _pad_fit(t) if _pad_towers.has(t) else {}
	var c: Vector2 = fit.get("c", t.pos)
	var lv := clampi(t.level, 1, 3)
	var key := "%s_%d" % [t.type, lv]
	var dir := Vector2.UP.rotated(t.va)
	var tip: Vector2 = c + dir * muzzle[key] * LEVEL_STEP[lv - 1]
	vfx.muzzle(t.type, tip, dir, lv)
	match t.type:
		"gun":
			t.barrel = 1 - t.get("barrel", 0)
			fx.append({"kind": "shell", "pos": c + dir.orthogonal() * 6.0,
				"vel": dir.orthogonal() * randf_range(26, 40) - dir * 6.0, "t": 0.0, "life": 0.35})
		"frost":
			for i in 4:
				fx.append({"kind": "drop", "pos": tip, "vel": dir.rotated(randf_range(-0.9, 0.9)) * randf_range(10, 22),
					"t": 0.0, "life": 0.35, "r": 1.8, "col": Color(0.85, 0.98, 1.0)})


## A tower as drawn on the field, on buttons and in the upgrade panel:
## soft drop shadow, a soft team glow, a dark outline, the level rim
## (LEVEL_RIM), the sloped skirt and raised face of the stone pad, and the
## type's painted turret for its level, turned to `angle`. On a Build card (`card`) there is no pad: the
## bare turret on the card's badge. `part`: 0 all, 1 pad only, 2 turret
## only (scaled by `tscale`).
func _tower_art(ci: CanvasItem, c: Vector2, type: String, k: float, ours: bool,
		angle := 0.0, recoil := 0.0, alpha := 1.0, glow := false, dim := 1.0,
		grey := false, level := 1, card := false, part := 0, tscale := 1.0) -> void:
	var g := "_grey" if grey else ""
	var lv := clampi(level, 1, 3)
	var key := "%s_%d" % [type, lv]
	var turret: Texture2D = tex[key + g] if grey and lv <= 1 else tex[key]
	var team := DISC_YOU if ours else DISC_FOE
	var rim: Color = TURRET_ART[type].accent if card else LEVEL_RIM[lv - 1]
	if grey:
		team = team.lerp(Color(team.get_luminance(), team.get_luminance(), team.get_luminance()), 0.5)
		rim = rim.lerp(Color(rim.get_luminance(), rim.get_luminance(), rim.get_luminance()), 0.5)
	var mod := Color(dim, dim, dim, alpha)
	if part == 2:
		_turret_art(ci, c, type, k * tscale, angle, recoil, alpha, mod, turret, key, lv)
		return
	# Beside the road (pad_room, see _pad_fit) the shadow and the faint
	# glow stay inside the gap, so nothing of the pad reaches the road.
	var room := pad_room if ci == self else INF
	if alpha >= 1.0:
		for sh in [[Vector2(1.5, 4.0), 1.0, 0.26], [Vector2(2.0, 6.0), 2.0, 0.1]]:
			var o: Vector2 = sh[0] * k
			var r := minf((RIM_OUT + sh[1]) * k, room - o.length())
			if r > RIM_OUT * k * 0.8:
				ci.draw_circle(c + o, r, Color(0, 0, 0, sh[2]), true, -1.0, true)
	if glow:
		ci.draw_circle(c, minf((RIM_OUT + 5.0) * k, room), Color(Gfx.GOLD, 0.95), true, -1.0, true)
	elif not card:
		# Team glow: soft bands fading out past the outline, then the solid
		# team ring with a thin dark edge, so two close pads never fuse.
		ci.draw_circle(c, minf((RIM_OUT + 6.5) * k, room), Color(team, 0.14 * alpha), true, -1.0, true)
		ci.draw_circle(c, minf((RIM_OUT + 5.0) * k, room), Color(team, 0.3 * alpha), true, -1.0, true)
		if ci == self:
			ci.draw_circle(c, (RIM_OUT + 3.8) * k + 0.8, Color(TOWER_OUTLINE, 0.7 * alpha), true, -1.0, true)
		ci.draw_circle(c, (RIM_OUT + 3.8) * k, Color(team.lightened(0.12), 0.95 * alpha), true, -1.0, true)
	if card:
		# Build card: the bare turret on its type badge (drawn by the card),
		# its whole silhouette (mount back to barrel tip) centred and fitted
		# to the badge, so the barrel just touches the rim.
		var ct: Texture2D = tex["%s_1%s" % [type, g]]
		var tip: float = muzzle[type + "_1"]
		var back: float = mount_r[type + "_1"] + 1.0
		var fk := k * CARD_TURRET / (tip + back)
		var cc := c + Vector2(0, (tip - back) / 2.0 * fk).rotated(angle)
		_spr(ci, ct, cc + Vector2(1.0, 2.0) * k, angle, turret_k[type + "_1"] * fk / PAINT_PX,
			Color(0, 0, 0, 0.3 * alpha))
		_spr(ci, ct, cc, angle, turret_k[type + "_1"] * fk / PAINT_PX, mod)
		return
	var painted: Texture2D = tex.get("tower_base_l%d" % lv)
	if painted != null:
		# The painted platform for this level (wooden palisade, stone
		# battlements, gilded marble), a dark outline and the level's rim
		# color as a thin band round it.
		ci.draw_circle(c, (RIM_OUT + 1.5) * k, Color(TOWER_OUTLINE * mod, alpha), true, -1.0, true)
		ci.draw_circle(c, (RIM_OUT + 0.4) * k, Color(rim * mod, alpha), true, -1.0, true)
		var pm := mod
		if grey:
			pm = Color(mod.r * 0.8, mod.g * 0.8, mod.b * 0.8, mod.a)
		_spr(ci, painted, c, 0.0, k * (RIM_OUT - 0.6) * 2.0 / painted.get_width(), Color(pm, alpha))
	else:
		ci.draw_circle(c, (RIM_OUT + 1.5) * k, Color(TOWER_OUTLINE * mod, alpha), true, -1.0, true)
		ci.draw_circle(c, RIM_OUT * k, Color(rim * mod, alpha), true, -1.0, true)
		# A thin dark line between the rim and the pad's skirt.
		ci.draw_circle(c, (RIM_BAND + 0.6) * k, Color(TOWER_OUTLINE * mod, alpha * 0.8), true, -1.0, true)
		# The skirt slopes down from the face: lit up-left, shaded down-right.
		var skirt := PAD_SKIRT
		if grey:
			skirt = skirt.lerp(Color(skirt.get_luminance(), skirt.get_luminance(), skirt.get_luminance()), 0.5)
		ci.draw_circle(c, RIM_BAND * k, Color(skirt * mod, alpha), true, -1.0, true)
		ci.draw_circle(c + Vector2(-1.3, -1.3) * k, (RIM_IN + 1.6) * k, Color(skirt.lightened(0.24) * mod, alpha),
			true, -1.0, true)
		ci.draw_circle(c + Vector2(1.2, 1.7) * k, (RIM_IN + 1.6) * k, Color(skirt.darkened(0.42) * mod, alpha),
			true, -1.0, true)
		# The raised face: the painted stone, toned to PAD_FACE, with a thin
		# lit edge up-left.
		var base: Texture2D = tex["tower_base" + g]
		ci.draw_circle(c, (RIM_IN + 0.4) * k, Color(TOWER_OUTLINE * mod, alpha * 0.5), true, -1.0, true)
		_spr(ci, base, c, 0.0, k * RIM_IN * 2.0 / base.get_width(), Color(pad_tint * mod, alpha))
		ci.draw_arc(c, (RIM_IN - 0.7) * k, PI * 0.9, PI * 1.6, 16, Color(1, 1, 1, 0.18 * alpha), 1.3 * k, true)
	if part == 0:
		_turret_art(ci, c, type, k, angle, recoil, alpha, mod, turret, key, lv)


## The turret of a tower (see _tower_art), at scale `k`: its contact
## shadow on the pad, the turret kicked back by `recoil`, and the muzzle
## flash right after a shot. (The level shows in the rim, the pips and
## the art itself: no cap marker on top of the turret.)
func _turret_art(ci: CanvasItem, c: Vector2, type: String, k: float, angle: float, recoil: float,
		alpha: float, mod: Color, turret: Texture2D, key: String, lv: int) -> void:
	var dir := Vector2.UP.rotated(angle)
	var tk: float = turret_k[key] * LEVEL_STEP[lv - 1] * k / PAINT_PX
	# The turret's own contact shadow on the pad.
	_spr(ci, turret, c + Vector2(1.0, 2.0) * k, angle, tk, Color(0, 0, 0, 0.3 * alpha))
	var at := c - dir * recoil * 2.5 * k
	_spr(ci, turret, at, angle, (1.0 - recoil * 0.04) * tk, mod)
	if glow_tips.has(key) and ci == self:
		# Sniper L3: an amber glow at each rail tip, a #FFD27A halo (7 px,
		# 45%) round a 3 px pale core, pulsing +-15% every 1.2 s.
		var pulse := 1.0 + 0.15 * sin(anim * TAU / 1.2)
		for tp in glow_tips[key]:
			var g: Vector2 = at + (tp as Vector2).rotated(angle) * LEVEL_STEP[lv - 1] * k
			ci.draw_circle(g, 7.0 * k, Color(1.0, 0.82, 0.48, 0.2 * alpha * pulse), true, -1.0, true)
			ci.draw_circle(g, 5.0 * k, Color(1.0, 0.82, 0.48, 0.45 * alpha * pulse), true, -1.0, true)
			ci.draw_circle(g, 3.0 * k, Color(1.0, 0.9, 0.62, 0.9 * alpha), true, -1.0, true)
			ci.draw_circle(g, 1.6 * k, Color(1.0, 0.97, 0.88, alpha), true, -1.0, true)
	if recoil > 0.55 and ci == self:
		# 40ms muzzle flash.
		var tip: Vector2 = c + dir * muzzle[key] * LEVEL_STEP[lv - 1] * k
		var f := (recoil - 0.55) / 0.45
		var col := Color(0.75, 0.95, 1.0) if type == "frost" else Color(1.0, 0.82, 0.45)
		ci.draw_circle(tip, (3.0 + 4.0 * f) * k, Color(col, 0.55 * f))
		ci.draw_circle(tip, (1.5 + 2.0 * f) * k, Color(1, 1, 0.92, f))


## The topmost solid pixel in the left and in the right half of a turret
## bitmap (world px from its centre, unscaled): the muzzles of twin rails
## splayed in a V, pulled 1.5 px back inside the outline.
func _rail_tips(t: Texture2D) -> Array:
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	var c := Vector2(img.get_size()) / 2.0
	var out := []
	for half in [0, 1]:
		var x0: int = 0 if half == 0 else int(c.x)
		var x1: int = int(c.x) if half == 0 else img.get_width()
		var found := false
		for y in int(c.y):
			for x in range(x0, x1):
				if img.get_pixel(x, y).a >= 0.8:
					var p := (Vector2(x, y) - c) / PAINT_PX
					out.append(p - p.normalized() * 1.5)
					found = true
					break
			if found:
				break
	return out


## Distance (world px, unscaled) from a turret bitmap's centre to its
## barrel tip, straight up (the turret art points up).
func _muzzle_reach(t: Texture2D) -> float:
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	# Scan the middle third of each row from the top: a twin-barrelled Gun
	# has a gap down its centre line.
	var c := img.get_size() / 2
	var half := img.get_width() / 6
	for y in c.y:
		for x in range(c.x - half, c.x + half + 1):
			if img.get_pixel(x, y).a >= 0.5:
				return (c.y - y - 1.0) / PAINT_PX
	return 0.0


## Radius (world px) of the solid disc round a turret bitmap's centre: its
## swivel plate, outline included.
func _plate_radius(t: Texture2D) -> float:
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	var c := img.get_size() / 2.0
	var best := c.x
	for i in 48:
		var d := Vector2.RIGHT.rotated(i * TAU / 48.0)
		var r := 0.0
		while r < best:
			var q := c + d * r
			if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height() \
					or img.get_pixelv(Vector2i(q)).a < 0.5:
				break
			r += 1.0
		best = minf(best, r)
	return maxf(best, 4.0) / PAINT_PX


## Painted turret art recolored to cool steel (#5F6D80 body, #C9D2DC
## highlights, dark enough to stand off the #8E9296 pad), keeping its
## shading, so Gun and Cannon differ by material.
func _steel(t: Texture2D, trim_path := "") -> Texture2D:
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	# Parts that keep their brass (the Gun L2 ammo drum): laid over the
	# steel afterwards (tools/process_painted.py BRASS_TRIM).
	var trim: Image = null
	if trim_path != "" and ResourceLoader.exists(trim_path):
		var tt: Texture2D = load(trim_path)
		trim = tt.get_image()
		if trim.is_compressed():
			trim.decompress()
		trim.convert(Image.FORMAT_RGBA8)
		trim.clear_mipmaps()
	# Darker and bluer than the stone pad, so it stands off it.
	var dark := Color("141a23")
	var body := Color("5f6d80")
	var hi := Color("c9d2dc")
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a <= 0.0:
				continue
			var l := clampf((p.r * 0.299 + p.g * 0.587 + p.b * 0.114 - 0.45) * 1.3 + 0.5, 0.0, 1.0)
			var s := dark.lerp(body, l / 0.5) if l < 0.5 else body.lerp(hi, (l - 0.5) / 0.5)
			# Painted brass trim (rivets, the L2/L3 copper parts) keeps some
			# warmth, so the levels differ by more than size.
			s = p.lerp(s, lerpf(0.88, 0.55, clampf((p.s - 0.3) / 0.3, 0.0, 1.0)))
			s.a = p.a
			img.set_pixel(x, y, s)
	if trim != null:
		img.clear_mipmaps()
		img.blend_rect(trim, Rect2i(Vector2i.ZERO, trim.get_size()), Vector2i.ZERO)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A sprite with a dark outline `w` texels wide round its silhouette
## (made once at load: the alpha grown by a disc, filled with `col`, under
## the sprite).
func _outlined(t: Texture2D, w: float, col: Color) -> Texture2D:
	var src := t.get_image()
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var pad := int(ceilf(w)) + 1
	var size := src.get_size() + Vector2i(pad * 2, pad * 2)
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var offs := []
	for dy in range(-pad, pad + 1):
		for dx in range(-pad, pad + 1):
			var d := Vector2(dx, dy).length()
			if d <= w + 0.5:
				offs.append([dx, dy, clampf(w + 0.5 - d, 0.0, 1.0)])
	for y in size.y:
		for x in size.x:
			var a := 0.0
			for o in offs:
				var sx: int = x - pad + o[0]
				var sy: int = y - pad + o[1]
				if sx >= 0 and sy >= 0 and sx < src.get_width() and sy < src.get_height():
					a = maxf(a, src.get_pixel(sx, sy).a * o[2])
					if a >= 1.0:
						break
			var c := Color(col, a)
			var sx0 := x - pad
			var sy0 := y - pad
			if sx0 >= 0 and sy0 >= 0 and sx0 < src.get_width() and sy0 < src.get_height():
				c = c.blend(src.get_pixel(sx0, sy0))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A troop as drawn on the field and on the Send cards: a soft shadow, the
## team ring on the ground, then the painted unit facing `angle`, with a
## little code animation when `moving`: walkers bob and sway, the tank's
## treads wobble, a plane banks and trails a short contrail (its shadow
## falls further off, as it flies). `ph` phases the animation per troop.
## Art entry of anything on a lane (troop or monster).
func _ua(type: String) -> Dictionary:
	return TROOP_ART[type] if TROOP_ART.has(type) else MONSTER_ART[type]


func _troop_art(ci: CanvasItem, pos: Vector2, type: String, ours: bool, angle: float,
		k := 1.0, mod := Color.WHITE, alpha := 1.0, moving := false, card := false, gait := 0.0) -> void:
	if MONSTER_ART.has(type):
		_monster_art(ci, pos, type, angle, k, mod, alpha, moving, gait)
		return
	var art: Dictionary = TROOP_ART[type]
	var r: float = art.disc * k
	var t: Texture2D = tex["troop_%s_%s" % [type, "you" if ours else "foe"]]
	var sc: float = art.size * k / PAINT_PX
	var heading := Vector2.RIGHT.rotated(angle)
	var team := DISC_YOU if ours else DISC_FOE
	var turn := 0.0
	var sx := 1.0
	var sy := 1.0
	var off := Vector2.ZERO
	var half := t.get_width() / PAINT_PX / 2.0 * k
	if not moving and not card:
		gait = anim * 2.0  # Idle: a slow breath.
	if moving or not card:
		match type:
			"runner", "knight", "medic":
				# Walk cycle: shoulders swing against the stride, the body
				# bobs twice a cycle (each footfall) and leans into the walk.
				turn = sin(gait) * (0.11 if type == "runner" else 0.08)
				var bob := absf(sin(gait))
				sx = 1.0 + 0.045 * bob
				sy = 1.0 - 0.02 * bob
				off = heading * (1.5 * k if type == "runner" else 0.8 * k)
				if not moving:
					turn *= 0.15
					sx = 1.0 + 0.012 * sin(gait)
					sy = sx
					off = Vector2.ZERO
			"brute":
				# Treads: an engine shiver and a slow rock on the suspension.
				turn = sin(anim * 23.0) * 0.012 + sin(gait * 0.5) * 0.02
				off = heading.orthogonal() * sin(anim * 31.0) * 0.35 * k
			"swarm":
				# Banking: the wings foreshorten as the plane rolls.
				sy = 0.86 + 0.14 * cos(anim * 2.2 + gait)
	if type == "swarm" and not card:
		sc *= SWARM_K
		if moving:
			var tail := pos - heading * 9.0 * k
			ci.draw_line(tail, tail - heading * 8.0 * k, Color(1, 1, 1, 0.3 * alpha), 2.5 * k, true)
		# Its ground shadow, soft (a wide faint copy under a tighter one),
		# then a thin dark outline, so a crimson plane holds on the orange path.
		var sp := pos + Vector2(4, 8) * k
		_spr_xy(ci, t, sp, angle + turn, sc * sx * 1.12, sc * sy * 1.12, Color(0, 0, 0, 0.14 * alpha))
		_spr_xy(ci, t, sp, angle + turn, sc * sx, sc * sy, Color(0, 0, 0, 0.3 * alpha))
		_unit_outline(ci, t, pos, angle + turn, sc * sx, sc * sy, alpha, 1.1)
		_spr_xy(ci, t, pos, angle + turn, sc * sx, sc * sy, Color(mod, mod.a * alpha))
		# Propeller: a spinning blade over a faint blur disc at the nose.
		var nose := pos + heading * half * SWARM_K * 0.95
		ci.draw_circle(nose, 4.2 * k, Color(1, 1, 1, 0.22 * alpha))
		var blade := heading.orthogonal().rotated(anim * 40.0) * Vector2(1.0, 1.0)
		var bl := Vector2(blade.x * 0.35, blade.y) if absf(heading.x) > 0.5 else Vector2(blade.x, blade.y * 0.35)
		ci.draw_line(nose - bl * 4.5 * k, nose + bl * 4.5 * k, Color(0.12, 0.12, 0.14, 0.7 * alpha), 1.4 * k, true)
		return
	if card:
		# Send card: the unit on a soft team-colored disc.
		ci.draw_circle(pos + Vector2(0, 1.5) * k, r * 1.08, Color(0, 0, 0, 0.2 * alpha))
		ci.draw_circle(pos, r * 1.05, Color(Color("dfeafb"), alpha))
		ci.draw_arc(pos, r * 1.05 - 1.2 * k, 0, TAU, 32, Color(team, alpha), 2.4 * k, true)
		sc *= 1.05 if type != "swarm" else 1.15
	else:
		ci.draw_set_transform(pos + Vector2(2.0, 4.5) * k, 0.0, Vector2(1.0, 0.7))
		ci.draw_circle(Vector2.ZERO, r * 0.95, Color(0, 0, 0, 0.26 * alpha))
		ci.draw_set_transform(Vector2.ZERO)
		# Team ring on the ground: a faint fill and a crisp ring, outlined
		# dark outside (#1B2230) with a faint light line inside, so it holds
		# on lawn and on the orange path alike. Only summoned troops stand
		# on one: monsters never do.
		var rc := r - 1.2 * k
		ci.draw_circle(pos, r, Color(team, 0.2 * alpha))
		ci.draw_arc(pos, rc, 0, TAU, 32, Color(DISC_EDGE, 0.5 * alpha), 4.5 * k, true)
		ci.draw_arc(pos, rc + 2.0 * k, 0, TAU, 32, Color(TOWER_OUTLINE, 0.95 * alpha), 1.5 * k, true)
		ci.draw_arc(pos, rc, 0, TAU, 32, Color(team.lightened(0.08) if ours else team, alpha), 2.6 * k, true)
		ci.draw_arc(pos, rc - 1.5 * k, 0, TAU, 32, Color(1, 1, 1, 0.4 * alpha), 1.0 * k, true)
		if type == "runner" and moving:
			# Speed streaks trailing behind.
			var side := heading.orthogonal()
			for o in [-5.0, 0.0, 5.0]:
				var a: Vector2 = pos - heading * (r + 2.0) + side * o * k
				ci.draw_line(a, a - heading * (8.0 - absf(o) * 0.6) * k, Color(1, 1, 1, 0.6 * alpha), 2.0 * k, true)
		if type in ["runner", "knight", "medic"]:
			_feet(ci, pos + off, heading, gait if moving else 0.0, half, alpha,
				Color("4a3626"), 0.13 if type != "knight" else 0.15, moving)
		elif type == "brute":
			_treads(ci, pos + off, heading, gait, half, alpha, k)
		# The figure's own contact shadow.
		_spr_xy(ci, t, pos + off + Vector2(1.0, 2.0) * k, angle + turn, sc * sx, sc * sy, Color(0, 0, 0, 0.3 * alpha))
		_spr_xy(ci, t, pos + off + Vector2(1.5, 3.0) * k, angle + turn, sc * sx * 1.06, sc * sy * 1.06,
			Color(0, 0, 0, 0.12 * alpha))
		_unit_outline(ci, t, pos + off, angle + turn, sc * sx, sc * sy, alpha)
	_spr_xy(ci, t, pos + off, angle + turn, sc * sx, sc * sy, Color(mod, mod.a * alpha))
	if not card and ci == self:
		_pennant(pos + off, heading, half, team, alpha, gait, k)


## Two boots under a walking figure, stepping in turn: each swings from
## behind the body to in front of it and is lifted (smaller, lighter
## shadow) on the way forward, so a top-down figure reads as walking.
func _feet(ci: CanvasItem, pos: Vector2, heading: Vector2, gait: float, half: float, alpha: float,
		col: Color, size: float, moving: bool) -> void:
	var side := heading.orthogonal()
	for f in [-1.0, 1.0]:
		var g := gait + (PI if f > 0.0 else 0.0)
		var swing := sin(g) if moving else 0.0
		var lift := maxf(0.0, cos(g)) if moving else 0.0
		var p: Vector2 = pos + side * f * half * 0.32 + heading * swing * half * 0.72
		var fr := half * size * (1.0 - 0.18 * lift)
		ci.draw_set_transform(p + Vector2(0.6, 1.2), heading.angle(), Vector2(1.35, 0.85))
		ci.draw_circle(Vector2.ZERO, fr, Color(0, 0, 0, 0.25 * alpha * (1.0 - lift * 0.6)))
		ci.draw_set_transform(p, heading.angle(), Vector2(1.35, 0.85))
		ci.draw_circle(Vector2.ZERO, fr + 0.7, Color(Color("120c08"), 0.8 * alpha))
		ci.draw_circle(Vector2.ZERO, fr, Color(col.lightened(0.12 * lift), alpha))
		ci.draw_set_transform(Vector2.ZERO)


## Tank treads under the Brute: two dark bands either side with cleats
## that roll backwards at the ground speed.
func _treads(ci: CanvasItem, pos: Vector2, heading: Vector2, gait: float, half: float,
		alpha: float, k: float) -> void:
	var side := heading.orthogonal()
	var len := half * 1.7
	for f in [-1.0, 1.0]:
		var c: Vector2 = pos + side * f * half * 0.62
		ci.draw_line(c - heading * len / 2.0, c + heading * len / 2.0, Color(0.07, 0.06, 0.05, 0.9 * alpha),
			half * 0.34, true)
		var shift := fposmod(-gait / TAU, 1.0)
		for i in 6:
			var u := (float(i) + shift) / 6.0 - 0.5
			var q := c + heading * u * len * 0.92
			ci.draw_line(q - side * half * 0.14, q + side * half * 0.14, Color(0.42, 0.4, 0.36, 0.85 * alpha),
				1.3 * k, true)


## A small team banner on a pole carried behind every summoned troop
## (never on a monster), its cloth rippling as it marches: the clearest
## "this one was sent by a player" mark next to the team ring.
func _pennant(pos: Vector2, heading: Vector2, half: float, team: Color, alpha: float, gait: float,
		k: float) -> void:
	var base := pos - heading * half * 0.55 + heading.orthogonal() * half * 0.35
	var top := base + Vector2(0, -15.0 * k)
	draw_line(base, top, Color(0.1, 0.08, 0.06, 0.9 * alpha), 2.2 * k, true)
	draw_line(base, top, Color(0.78, 0.66, 0.46, alpha), 1.1 * k, true)
	var back := -heading.x if absf(heading.x) > 0.2 else 1.0
	var w := 9.0 * k * signf(back)
	var wave := sin(anim * 9.0 + gait) * 1.6 * k
	var pts := PackedVector2Array([top, top + Vector2(w, 2.0 + wave * 0.4),
		top + Vector2(w * 0.8, 4.0 + wave), top + Vector2(0, 7.0 * k)])
	var outline := PackedVector2Array(pts)
	outline.append(top)
	draw_colored_polygon(pts, Color(team.lightened(0.1), alpha))
	draw_polyline(outline, Color(0.06, 0.08, 0.12, 0.85 * alpha), 1.1, true)
	draw_circle(top, 1.4 * k, Color(Gfx.GOLD, alpha))


## A wild monster on a lane: no team ring and no banner, a dark soft
## shadow, and its own way of moving: the Slime hops and squashes, the
## Wolf gallops, the Beetle skitters on six legs, the Bat flaps over its
## shadow, the Ogre and Troll Chief stomp (with dust at each footfall).
func _monster_art(ci: CanvasItem, pos: Vector2, type: String, angle: float, k: float, mod: Color,
		alpha: float, moving: bool, gait: float) -> void:
	var t: Texture2D = tex["monster_" + type]
	var heading := Vector2.RIGHT.rotated(angle)
	var half := t.get_width() / PAINT_PX / 2.0 * k
	var sc := k / PAINT_PX
	var sa := 1.0   # Scale along the heading...
	var sp := 1.0   # ...and across it.
	var turn := 0.0
	var lift := 0.0  # Height off the ground (world px): the sprite rises off its shadow.
	if not moving:
		gait = anim * 3.0
	match type:
		"slime":
			var u := fposmod(gait / TAU, 1.0)
			var hop := sin(u * PI)
			var land := pow(1.0 - hop, 6.0)
			sa = 1.0 + 0.16 * hop - 0.1 * land
			sp = 1.0 - 0.1 * hop + 0.16 * land
			lift = hop * 5.0 * k
		"wolf":
			var g := sin(gait)
			sa = 1.0 + 0.1 * g
			sp = 1.0 - 0.05 * g
			turn = sin(gait * 0.5) * 0.06
			lift = absf(cos(gait)) * 1.5 * k
		"beetle":
			turn = sin(gait * 2.0) * 0.03
			sp = 1.0 + 0.02 * sin(gait * 2.0)
		"bat":
			var f := sin(anim * 16.0 + gait)
			sp = 0.6 + 0.4 * absf(f)
			sa = 1.0 - 0.06 * absf(f)
			lift = (10.0 + 2.5 * f) * k
		"ogre", "troll":
			turn = sin(gait) * 0.07
			var bob := absf(sin(gait))
			sa = 1.0 + 0.03 * bob
			sp = 1.0 + 0.03 * bob
	# Sprites face +x: "along" is x, "across" is y in the sprite's own frame.
	var sx := sc * sa
	var sy := sc * sp
	var ground_r: float = MONSTER_ART[type].disc * k
	var sh := pos + Vector2(2.0, 4.0) * k + Vector2(lift * 0.5, lift)
	if type == "bat":
		sh = pos + Vector2(4, 8) * k + Vector2(lift * 0.3, lift * 0.4)
	var shk := 1.0 - clampf(lift / (30.0 * k), 0.0, 0.4)
	ci.draw_set_transform(sh, 0.0, Vector2(1.0, 0.7))
	ci.draw_circle(Vector2.ZERO, ground_r * 0.9 * shk, Color(WILD_DARK, 0.3 * alpha))
	ci.draw_circle(Vector2.ZERO, ground_r * 0.6 * shk, Color(0, 0, 0, 0.18 * alpha))
	ci.draw_set_transform(Vector2.ZERO)
	if type == "beetle":
		_beetle_legs(ci, pos, heading, gait, half, alpha, k, moving)
	elif type in ["ogre", "troll"]:
		_feet(ci, pos, heading, gait if moving else 0.0, half, alpha, Color("4a5a2a"), 0.16, moving)
	var at := pos + Vector2(-lift * 0.25, -lift * 0.6)
	var a := angle + turn
	_spr_xy(ci, t, at + Vector2(1.0, 2.0) * k, a, sx, sy, Color(0, 0, 0, 0.3 * alpha))
	_unit_outline(ci, t, at, a, sx, sy, alpha)
	_spr_xy(ci, t, at, a, sx, sy, Color(mod, mod.a * alpha))


## Six thin legs under the Beetle's shell, three a side, moving in the
## insect tripod gait (front and back of one side with the middle of the
## other).
func _beetle_legs(ci: CanvasItem, pos: Vector2, heading: Vector2, gait: float, half: float,
		alpha: float, k: float, moving: bool) -> void:
	var side := heading.orthogonal()
	for f in [-1.0, 1.0]:
		for i in 3:
			var along := (float(i) - 1.0) * half * 0.42
			var phase := gait * 2.0 + (PI if (i % 2 == 0) == (f > 0.0) else 0.0)
			var swing := sin(phase) * half * 0.16 if moving else 0.0
			var hip: Vector2 = pos + heading * along + side * f * half * 0.3
			var knee: Vector2 = hip + side * f * half * 0.42 + heading * (swing * 0.5 + (float(i) - 1.0) * half * 0.12)
			var foot: Vector2 = knee + side * f * half * 0.18 + heading * (swing + (float(i) - 1.0) * half * 0.18)
			var pts := PackedVector2Array([hip, knee, foot])
			ci.draw_polyline(pts, Color(0.05, 0.03, 0.06, 0.9 * alpha), 2.6 * k, true)
			ci.draw_polyline(pts, Color(0.33, 0.22, 0.3, alpha), 1.3 * k, true)


## A thin, soft dark outline (#1A1410, about 70%) round a unit on the
## field, its width scaled to the sprite: 1.5 px round small figures,
## down to 1.0 px round big ones (40 px and up, the tanks), and at most
## `w` (the thin-winged planes). The sprite is drawn dark twelve times,
## faint, offset round a circle under it: where the copies overlap the
## line builds to full strength, at its outer edge it fades, so the
## line is smooth and never stepped.
func _unit_outline(ci: CanvasItem, t: Texture2D, pos: Vector2, angle: float, sx: float, sy: float,
		alpha: float, w := 1.5) -> void:
	var px := maxf(t.get_width(), t.get_height()) * maxf(absf(sx), absf(sy))
	var ow := minf(w, lerpf(1.5, 1.0, clampf((px - 28.0) / 12.0, 0.0, 1.0)))
	var col := Color(0.102, 0.078, 0.063, 0.27 * alpha)
	for i in 12:
		_spr_xy(ci, t, pos + Vector2.RIGHT.rotated((i + 0.5) * TAU / 12.0) * ow, angle, sx, sy, col)


## Visual-only data for a troop (never read by the sim), made once, front
## troops first so a summon's planes take their V places in spawn order.
func _ensure_vis(s: Side, t: Dictionary) -> void:
	if t.has("vis"):
		return
	var team := Gfx.YOU if sim.opponent(s) == me else Gfx.FOE
	if t.get("wild", false):
		team = WILD
	# Visual-only data (never read by the sim). Each troop keeps a small
	# sideways offset inside the path, alternating side to side, so a
	# queue of identical troops reads as a marching column instead of
	# one smeared pile; plus a touch of size and turn variety. Swarm
	# planes of one summon fly a V instead: lead in the middle, wings out.
	var n: int = lane_count.get(s.id, 0)
	lane_count[s.id] = n + 1
	var j := 1.0 if n % 2 == 0 else -1.0
	var spread := 7.0
	var fwd := 0.0
	var v := -1
	if t.type == "swarm":
		# Planes of one summon leave the gate back to back, so every three
		# in spawn order are one V (see _plan_swarms).
		var sc: int = swarm_count.get(s.id, 0)
		v = sc / 3
		swarm_count[s.id] = sc + 1
		j = 0.0
	t.vis = {"j": j * spread, "ph": vrng.randf() * TAU, "k": vrng.randf_range(0.96, 1.04),
		"tilt": vrng.randf_range(-0.12, 0.12), "fwd": fwd, "v": v}
	if t.type == "swarm":
		t.vis.tilt = 0.0
		t.vis.k = 1.0
	if t.dist < 30.0:
		fx.append({"kind": "gate", "pos": s.lane.points[0], "team": team, "t": 0.0, "life": 0.4})


## Ground tokens, drawing only. Each walks a fixed 6px to one
## side of the centre line, alternating, so a stream reads as two clean
## interleaved files. A token that sits almost exactly on one already
## drawn (centres closer than STACK_K of a disc diameter: a frost pile-up,
## a bunch round a bend) is not drawn; the front token of that stack
## carries an "xN" badge instead. Tokens that are apart at all are always
## drawn, as the towers shoot at them.
func _plan_ground(hidden: Dictionary) -> void:
	stack_n.clear()
	var boost := clampf(1.0 / px_scale, 1.0, 1.2)
	for s in sim.sides:
		var list: Array = s.troops.filter(func(t): return t.type != "swarm" and not hidden.has(t))
		list.sort_custom(func(a, b): return a.dist > b.dist)
		var shown := []
		var prev = null
		var prev_cold := []
		for t in list:
			# Convoy taper: a token hard on the heels of the one ahead (along
			# the path, under 0.8 of a disc diameter) is drawn smaller, down
			# to 0.72 at under 0.45, so a dense stream reads as two neat
			# files of small tokens behind a full-size leader, not a chain.
			t.vis.gk = 1.0
			t.vis.ring = t.slow_time > 0.0
			if prev != null:
				var d: float = 2.0 * maxf(_ua(t.type).disc, _ua(prev.type).disc) * boost
				var gap: float = prev.dist - t.dist
				t.vis.gk = lerpf(0.64, 1.0, clampf((gap - 0.45 * d) / (0.35 * d), 0.0, 1.0))
			var along := (s.lane.position_at(t.dist + 10.0) - s.lane.position_at(t.dist - 10.0)).normalized()
			t.vis.gpos = t.pos + along.orthogonal() * t.vis.j + along * t.vis.fwd
			if prev != null:
				# Hard on the heels of the token ahead: step a little wider
				# (to 8.5px) and up to 4px back, so the two discs part.
				# Never more than ~9.5px from the real position.
				var need: float = 1.7 * maxf(_ua(t.type).disc, _ua(prev.type).disc) * boost \
					* t.vis.gk - prev.vis.gpos.distance_to(t.vis.gpos)
				if need > 0.0:
					var side := signf(t.vis.j) if t.vis.j != 0.0 else 1.0
					if signf(prev.vis.j) == side:
						side = -side
					t.vis.gpos = t.pos + along.orthogonal() * side * 8.5 - along * minf(need, 4.0)
			var r: float = _ua(t.type).disc
			var host = null
			for i in range(shown.size() - 1, maxi(-1, shown.size() - 9), -1):
				var o: Dictionary = shown[i]
				var lim: float = 2.0 * maxf(r, _ua(o.type).disc) * boost * STACK_K
				if o.vis.gpos.distance_to(t.vis.gpos) < lim:
					host = o
					break
			if host != null:
				hidden[t] = true
				stack_n[host] = stack_n.get(host, 1) + 1
				continue
			shown.append(t)
			prev = t
			# Frosted tokens bunched together share the front one's ring.
			if t.vis.ring:
				for q in prev_cold:
					if q.distance_to(t.vis.gpos) < 2.0 * _ua(t.type).disc * boost:
						t.vis.ring = false
						break
				if t.vis.ring:
					prev_cold.append(t.vis.gpos)
					if prev_cold.size() > 6:
						prev_cold.pop_front()


## Swarm formation, drawing only. The planes of a summon fly about 10px
## apart in single file on the path's centre line; each three are drawn as
## a V (SWARM_V: lead on the centre line, wings SWARM_V_SIDE either side
## SWARM_V_BACK behind it), slid along the path to where it sits closest
## to the real planes. A plane is never drawn more than MAX_DRAW_OFF
## from its real position, so shots still visibly hit it. A V that has
## broken up (a plane frosted or killed apart from the rest) is drawn as
## it really flies. A V right over a ground token slides 5px aside so the
## token stays readable. In a long stream the fifth V on is drawn a
## little smaller and fainter, so it reads as one squadron tapering off.
const MAX_DRAW_OFF := 10.0
const SWARM_V_BACK := 11.0
const SWARM_V_SIDE := 8.5
const SWARM_K := 0.8       ## Plane size: smaller, so a V reads as three planes.
func _plan_swarms(hidden: Dictionary) -> void:
	swarm_vs.clear()
	var boost := clampf(1.0 / px_scale, 1.0, 1.2)
	for s in sim.sides:
		var groups := {}
		var ground := []
		for t in s.troops:
			if t.type != "swarm":
				if not hidden.has(t):
					ground.append(t)
				continue
			t.vis.dpos = t.pos
			t.vis.lead = false
			t.vis.disc = false
			t.vis.taper = 0
			t.vis.over = false
			if hidden.has(t):
				continue
			if not groups.has(t.vis.v):
				groups[t.vis.v] = []
			groups[t.vis.v].append(t)
		var list := []
		for key in groups:
			var m: Array = groups[key]
			m.sort_custom(func(a, b): return a.dist > b.dist)
			list.append({"side": s, "m": m, "front": m[0].dist,
				"together": m.size() > 1 and m[0].dist - m[-1].dist <= 16.0 * (m.size() - 1)})
		list.sort_custom(func(a, b): return a.front > b.front)
		var rank := 0
		var prev := INF
		for g in list:
			rank = rank + 1 if prev - g.front <= 45.0 else 0
			prev = g.front
			g.taper = rank >= 4
			var m: Array = g.m
			# One team disc per V, under its front plane, whether or not
			# the V still flies together.
			m[0].vis.disc = true
			for t in m:
				t.vis.grouped = g.together
			var c := 0.0
			for t in m:
				c += t.dist
				t.vis.taper = 1 if g.taper else 0
			c /= m.size()
			if g.together:
				var shift := 0.0
				for o in ground:
					if absf(o.dist - c) < 22.0:
						shift = 5.0 if o.vis.j <= 0.0 else -5.0
				# Slots relative to the lead: [along, sideways].
				var slots := [[0.0, 0.0], [-SWARM_V_BACK, -SWARM_V_SIDE], [-SWARM_V_BACK, SWARM_V_SIDE]] \
					if m.size() == 3 else [[0.0, -SWARM_V_SIDE * 0.6], [-SWARM_V_BACK * 0.6, SWARM_V_SIDE * 0.6]]
				# Slide the V along the path to where its worst plane moves least.
				var best := INF
				for step in 25:
					var a: float = lerpf(m[-1].dist, m[0].dist + 4.0, step / 24.0)
					var worst := 0.0
					for i in m.size():
						worst = maxf(worst, Vector2(a + slots[i][0] - m[i].dist, slots[i][1] + shift).length())
					if worst < best:
						best = worst
						c = a
				m[0].vis.lead = true
				for i in m.size():
					var t: Dictionary = m[i]
					var want := Vector2(c + slots[i][0] - t.dist, slots[i][1] + shift)
					want = want.limit_length(MAX_DRAW_OFF)
					var along := (s.lane.position_at(t.dist + 10.0) - s.lane.position_at(t.dist - 10.0)).normalized()
					var p: Vector2 = s.lane.position_at(t.dist + want.x) + along.orthogonal() * want.y
					t.vis.dpos = t.pos + (p - t.pos).limit_length(MAX_DRAW_OFF)
				# Still over a disc: the V goes see-through (75%) so the
				# token's icon shows, and its bar stacks on the token's.
				var vc := Vector2.ZERO
				for t in m:
					vc += t.vis.dpos
				vc /= m.size()
				g.over = null
				for o in ground:
					if o.vis.gpos.distance_to(vc) < _ua(o.type).disc * boost + 8.0:
						g.over = o
						for t in m:
							t.vis.over = true
						break
			swarm_vs.append(g)


## One status ring and one HP bar per Swarm V that flies together: the
## ring (frost) round the whole V, the bar (mean HP of its planes, only once
## hurt) above the lead plane.
func _draw_swarm_vs() -> void:
	if sim.winner >= 0:
		return
	var boost := clampf(1.0 / px_scale, 1.0, 1.2)
	# V's that bunch up (in a frost, round a bend) share one ring and one
	# bar: the front V's, so overlapping V's never knot into rings.
	var rings := []
	var bars := []
	for g in swarm_vs:
		if not g.together:
			continue
		var m: Array = g.m
		var c := Vector2.ZERO
		var frac := 0.0
		var hurt := false
		var slow := false
		for t in m:
			c += t.vis.dpos
			frac += clampf(t.hp / t.max_hp, 0.0, 1.0)
			hurt = hurt or t.hp < t.max_hp
			slow = slow or t.slow_time > 0.0
		c /= m.size()
		frac /= m.size()
		var a := 0.8 if g.taper else 1.0
		var over = g.get("over")
		var over_slow: bool = over != null and over.slow_time > 0.0
		if slow and not over_slow and rings.all(func(q): return q.distance_to(c) > 24.0):
			rings.append(c)
			var rr := 17.0 * boost
			draw_arc(c, rr, 0, TAU, 32, Color(0.75, 0.95, 1.0, 0.85 * a), 2.0, true)
			for i in 3:
				var ang: float = anim * 1.5 + i * TAU / 3.0 + m[0].vis.ph
				draw_circle(c + Vector2(cos(ang), sin(ang)) * rr, 1.8, Color(1, 1, 1, 0.9 * a))
		if hurt and bars.all(func(q): return q.distance_to(c) > 24.0):
			bars.append(c)
			var w := 18.0
			var y0 := INF
			for t in m:
				y0 = minf(y0, t.vis.dpos.y)
			var top := Vector2(m[0].vis.dpos.x - w / 2.0, y0 - 11.0 * boost - 6.0)
			if over != null:
				# Stacked on the token's own bar (or in its place), left-aligned.
				var orr: float = maxf(_ua(over.type).disc, 12.0) * boost
				top = over.vis.gpos + Vector2(-12.0, -orr - 12.0)
				if over.hp < over.max_hp:
					top.y -= 7.0
			var hp_col := Gfx.GO if frac > 0.5 else (Gfx.GOLD if frac > 0.25 else Gfx.BAD)
			Gfx.rounded(self, Rect2(top - Vector2(1.5, 1.5), Vector2(w + 3, 7)), Color(Gfx.INK, a), 3)
			Gfx.rounded(self, Rect2(top, Vector2(maxf(w * frac, 2.0), 4)), Color(hp_col, a), 2)


func _draw_troop(s: Side, t: Dictionary) -> void:
	var art: Dictionary = _ua(t.type)
	var owner := sim.opponent(s)  # Troops on a lane belong to the other side.
	var ours := owner == me
	var team := Gfx.YOU if ours else Gfx.FOE
	if t.get("wild", false):
		team = WILD
	# On game over every troop fades and shrinks away in 0.4s, so the
	# result screen never sits on a pile of units.
	var alpha := 1.0
	if sim.winner >= 0:
		alpha = 1.0 - clampf(over_time / 0.4, 0.0, 1.0)
		if alpha <= 0.0:
			return
	var ahead := s.lane.position_at(t.dist + 4.0)
	var heading: Vector2 = (ahead - t.pos).normalized()
	# The sideways direction follows the path smoothly round corners.
	var along := s.lane.position_at(t.dist + 10.0) - s.lane.position_at(t.dist - 10.0)
	var plane: bool = t.type == "swarm"
	var pos: Vector2 = t.vis.get("dpos", t.pos) if plane else \
		t.vis.get("gpos", t.pos + along.normalized().orthogonal() * t.vis.j)
	# When the field is drawn smaller than 1:1 (4:3 tablets), troops get
	# some of that back so they stay big enough to name at a glance.
	var boost := clampf(1.0 / px_scale, 1.0, 1.2)
	var r: float = maxf(art.disc, 12.0) * boost
	var c := Color.WHITE
	if t.slow_time > 0.0:
		c = Color(0.7, 0.92, 1.0)
	var flash: float = maxf(t.get("flash", 0.0), 0.0)
	if flash > 0.04:  # A 60ms white hit flash.
		c = Color(2.4, 2.4, 2.4)
	var k := 1.0 if alpha >= 1.0 else 0.6 + 0.4 * alpha
	k *= boost * t.vis.k
	# Juice: a token pops out of the gate (0.6 -> 1.08 -> 1 over its first
	# 16px) and swells 8% for a moment when hit.
	var u := clampf(t.dist / 16.0, 0.0, 1.0)
	if u < 1.0:
		k *= lerpf(0.6, 1.0, u) + 0.08 * sin(u * PI)
	k *= 1.0 + 0.08 * clampf(flash / 0.1, 0.0, 1.0)
	if not plane:
		k *= t.vis.get("gk", 1.0)
		r *= t.vis.get("gk", 1.0)
	# Over a base a troop fades to half, so the base's lives number reads.
	var fade := lerpf(0.5, 1.0, clampf((pos.distance_to(s.base_pos()) - 18.0) / 14.0, 0.0, 1.0))
	if plane and t.vis.get("taper", 0) == 1:
		k *= 0.85
		fade *= 0.8
	if plane and t.vis.get("over", false):
		fade *= 0.75
	if plane and t.vis.get("disc", true):
		# A small team disc on the ground under the lead plane (or a lone
		# one), so a Swarm's team reads like every other troop's ring.
		var dr: float = 9.0 * boost * t.vis.k
		var tc := DISC_YOU if ours else DISC_FOE
		draw_circle(pos, dr, Color(tc, 0.35 * alpha * fade), true, -1.0, true)
		draw_arc(pos, dr, 0, TAU, 24, Color(TOWER_OUTLINE, 0.75 * alpha * fade), 3.0, true)
		draw_arc(pos, dr, 0, TAU, 24, Color(tc, alpha * fade), 1.6, true)
		draw_arc(pos, dr - 1.3, 0, TAU, 24, Color(1, 1, 1, 0.55 * alpha * fade), 1.0, true)
	# Turns ease round corners instead of snapping.
	var want_ang: float = heading.angle() + t.vis.tilt
	t.vis.ang = lerp_angle(t.vis.get("ang", want_ang), want_ang,
		clampf(get_process_delta_time() * 12.0, 0.0, 1.0))
	t.vis.last = pos
	var gait: float = t.vis.ph + t.dist / STRIDE.get(t.type, 30.0) * TAU
	_troop_art(self, pos, t.type, ours, t.vis.ang, k, c, alpha * fade, true,
		false, gait)
	if not t.type in FLYERS:
		var step := int(floor(gait / PI))
		if step != t.vis.get("step", step):
			if t.type in ["ogre", "troll"]:
				# Dust at each heavy footfall.
				fx.append({"kind": "dust", "pos": pos + Vector2(randf_range(-6, 6), randf_range(2, 8)),
					"t": 0.0, "life": 0.5, "r": 7.0})
			if biome_name in ["winter", "desert"]:
				# Prints left in snow and sand, alternating feet (tracks for the tank).
				var side_v: Vector2 = heading.orthogonal() * (3.0 if step % 2 == 0 else -3.0) * t.vis.k
				var big: bool = t.type in ["brute", "ogre", "troll", "beetle"]
				vfx.footprint(pos + side_v, 4.5 if big else 3.0,
					Color(0.35, 0.45, 0.6, 0.22) if biome_name == "winter" else Color(0.45, 0.3, 0.15, 0.18))
		t.vis.step = step
	if alpha < 1.0:
		return
	if plane and t.vis.get("grouped", false):
		return  # The V's shared bar and ring are drawn in _draw_swarm_vs.
	if t.slow_time > 0.0 and not plane and t.vis.get("ring", true):
		# Frosted: an icy ring with a few drifting flakes. (A frosted plane
		# only takes the icy tint, so a frosted V never knots into rings.)
		draw_arc(pos, r + 4.0, 0, TAU, 24, Color(0.75, 0.95, 1.0, 0.85), 2.0, true)
		for i in 3:
			var a: float = anim * 1.5 + i * TAU / 3.0 + t.vis.ph
			draw_circle(pos + Vector2(cos(a), sin(a)) * (r + 4.0), 1.8, Color(1, 1, 1, 0.9))
	if t.hp < t.max_hp:
		# Only hurt troops show a bar; a plane's is shorter and sits closer.
		var w := 24.0 if not plane else 16.0
		var top: Vector2 = pos + Vector2(-w / 2.0, -r - (12.0 if not plane else 6.0))
		var frac: float = clampf(t.hp / t.max_hp, 0.0, 1.0)
		var hp_col := Gfx.GO if frac > 0.5 else (Gfx.GOLD if frac > 0.25 else Gfx.BAD)
		if t.get("wild", false):
			# Monsters' bars are violet, never a team's color.
			hp_col = WILD.lightened(0.2) if frac > 0.25 else Gfx.BAD
		Gfx.rounded(self, Rect2(top - Vector2(1.5, 1.5), Vector2(w + 3, 7)), Gfx.INK, 3)
		Gfx.rounded(self, Rect2(top, Vector2(maxf(w * frac, 2.0), 4)), hp_col, 2)
	if stack_n.has(t):
		_stack_badge(pos + Vector2(r * 0.75, -r * 0.75), stack_n[t], team)


## "xN" on the front token of a stack: a small dark pill with a team ring.
func _stack_badge(c: Vector2, n: int, team: Color) -> void:
	var txt := "×%d" % n
	var w := maxf(Gfx.width(txt, 14, Gfx.title_font) + 10.0, 20.0)
	var r := Rect2(c - Vector2(w / 2.0, 9.0), Vector2(w, 18.0))
	Gfx.rounded(self, r.grow(3.0), Color(0, 0, 0, 0.35), 12)
	Gfx.rounded(self, r.grow(2.0), team, 11)
	Gfx.rounded(self, r, Color("1e2530"), 9)
	Gfx.text(self, Vector2(c.x, Gfx.baseline(c.y, 14, Gfx.title_font)), txt, 14, Color.WHITE,
		Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)


func _draw_effects() -> void:
	for e in sim.effects:
		var k: float = e.ttl / e.max
		match e.kind:
			"shot":
				# From the turret as drawn (its pad may sit a few px off the
				# tower's sim position, see _pad_layout).
				var from := _drawn_at(e.from)
				var p: Vector2 = e.pos.lerp(from, clampf(k, 0.0, 1.0))
				var dir: Vector2 = (e.pos - from).normalized()
				if e.tower == "sniper":
					# A long, fast gold tracer from the long barrel.
					var tail: Vector2 = p - dir * 46.0
					if (tail - from).dot(dir) < 0.0:
						tail = from
					draw_line(tail, p, Color(1.0, 0.85, 0.45, 0.45), 5.0, true)
					draw_line(tail.lerp(p, 0.4), p, Color(1.0, 0.97, 0.85), 2.0, true)
					draw_circle(p, 2.5, Color.WHITE)
				else:
					draw_line(p - dir * 12.0, p, Color(1.0, 0.85, 0.35, 0.55), 4.0, true)
					draw_line(p - dir * 7.0, p, Color(1.0, 0.95, 0.7), 2.0, true)
					draw_circle(p, 2.5, Color(1, 1, 0.85))
			"boom", "frost":
				pass  # Drawn as particles (Vfx.explosion / frost_burst).
			"bounty":
				# "+N" on a small dark pill (#10151F, like the gate's "+N"),
				# so it reads on lawn and path alike: bright gold for our
				# kills; the computer's smaller, in its income green. Full
				# strength until the last 20%, then the pill and text fade
				# out quickly together.
				var a := clampf(k / 0.2, 0.0, 1.0)
				var ours: bool = e.side == me.id
				var at: Vector2 = e.pos + Vector2(0, -16 - (1.0 - k) * 20)
				var txt := "+%d" % e.amount
				var fs := 17 if ours else 15
				var pw := Gfx.width(txt, fs, Gfx.title_font) + 10.0
				var ph := fs + 5.0
				var pr := Rect2(Vector2(at.x - pw / 2.0, at.y - ph / 2.0), Vector2(pw, ph))
				Gfx.rounded(self, pr.grow(1.5), Color(Color("2a1a10"), 0.45 * a), int(ph / 2.0 + 1.5))
				Gfx.rounded(self, pr, Color(Color("10151f"), 0.88 * a), int(ph / 2.0))
				Gfx.text(self, Vector2(at.x, Gfx.baseline(at.y, fs, Gfx.title_font)), txt, fs,
					Color(Color("ffe27a") if ours else Color("b8f59a"), a), Gfx.title_font,
					HORIZONTAL_ALIGNMENT_CENTER, 0)
			"hit_base":
				draw_arc(e.pos, 36 + (1.0 - k) * 30, 0, TAU, 40, Color(Gfx.BAD, k), 5, true)
			"heal":
				draw_arc(e.pos, e.radius * (1.0 - k * 0.4), 0, TAU, 32, Color(0.5, 1, 0.5, k * 0.6), 2.0, true)
				Gfx.text(self, e.pos + Vector2(0, -12 - (1.0 - k) * 12), "+", 20,
					Color(0.6, 1, 0.6, k), Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 3)
			"death":
				_draw_death(e, 1.0 - k)
			"breach":
				_draw_breach(e, 1.0 - k)
			"build":
				draw_circle(e.pos, 16.0 + (1.0 - k) * 18.0, Color(0.9, 0.85, 0.7, k * 0.3))
				draw_arc(e.pos, 14.0 + (1.0 - k) * 22.0, 0, TAU, 24, Color(1, 1, 1, k), 3.0, true)
			"upgrade":
				_spr(self, tex.spark, e.pos + Vector2(0, -10 - (1.0 - k) * 14), 0.0, 0.4,
					Color(1, 0.9, 0.4, k))


## Death animations, `u` 0..1 over the effect's life. Every unit's own
## sprite plays out its end where it fell: a soldier or a monster on
## foot flashes, topples over and fades into the ground in a dust puff;
## a Slime bursts into a puddle and droplets; a plane or a bat spirals
## down onto its shadow; the Brute's tank blows up and leaves a wreck.
func _draw_death(e: Dictionary, u: float) -> void:
	var type: String = e.get("type", "")
	var vis: Dictionary = e.get("vis", {})
	var pos: Vector2 = vis.get("last", e.pos)
	var ang: float = vis.get("ang", 0.0)
	var t: Texture2D = null
	if MONSTER_ART.has(type):
		t = tex["monster_" + type]
	elif TROOP_ART.has(type):
		var ours: bool = sim.sides[e.side] != me  # On our lane: the foe's troop.
		t = tex["troop_%s_%s" % [type, "foe" if not ours else "you"]]
	var base_sc: float = 1.0 / PAINT_PX * (SWARM_K if type == "swarm" else 1.0) * vis.get("k", 1.0)
	var flash := Color(2.2, 2.2, 2.2) if u < 0.08 else Color.WHITE
	if t == null:
		return
	match type:
		"slime":
			# Burst: flattens out into a puddle that soaks away.
			var sq := 1.0 + 0.9 * minf(u * 3.0, 1.0)
			var a := 1.0 - smoothstep(0.35, 1.0, u)
			_spr_xy(self, t, pos, ang, base_sc * sq, base_sc * sq * (1.0 - 0.55 * minf(u * 3.0, 1.0)),
				Color(flash * Color(0.9, 1.0, 0.85), a * 0.85))
			if not e.has("burst"):
				e.burst = true
				for i in 7:
					var d := Vector2.RIGHT.rotated(i * TAU / 7.0 + randf() * 0.5)
					fx.append({"kind": "drop", "pos": pos, "vel": d * randf_range(14, 24), "t": 0.0,
						"life": 0.45, "r": 2.4, "col": Color("8fd65a")})
		"swarm", "bat":
			# Spiral down onto the shadow, shrinking.
			var spin := ang + u * u * 9.0
			var fall := Vector2(4, 8) * u
			var sc: float = base_sc * (1.0 - 0.55 * u)
			_spr_xy(self, t, pos + fall + Vector2(4, 8) * (1.0 - u), spin, sc, sc, Color(0, 0, 0, 0.25 * (1.0 - u)))
			_spr_xy(self, t, pos + fall, spin, sc, sc, Color(flash * Color(0.75, 0.7, 0.7), 1.0 - u * u))
			if type == "swarm":
				draw_circle(pos + fall * 0.5, 3.0 + 5.0 * u, Color(0.25, 0.25, 0.25, 0.35 * (1.0 - u)))
		"brute":
			# Blast, then a scorched, smoking wreck that fades.
			_spr_xy(self, t, pos, ang + u * 0.25, base_sc, base_sc, Color(Color(0.3, 0.27, 0.25), 1.0 - u * u))
			draw_circle(pos + Vector2(u * 4.0, -u * 16.0), 5.0 + u * 7.0, Color(0.2, 0.2, 0.2, 0.3 * (1.0 - u)))
		_:
			# Topple: tips over sideways (squashing as it falls flat),
			# darkens and sinks away.
			var tip := smoothstep(0.0, 0.55, u)
			var dir := 1.0 if int(pos.x + pos.y) % 2 == 0 else -1.0
			var sc: float = base_sc * (1.0 - 0.12 * tip)
			var dark := Color.WHITE.lerp(Color(0.45, 0.42, 0.4), smoothstep(0.2, 0.8, u))
			var a := 1.0 - smoothstep(0.55, 1.0, u)
			var side := Vector2.RIGHT.rotated(ang).orthogonal() * dir * tip * 4.0
			_spr_xy(self, t, pos + side, ang + dir * tip * 1.2, sc, sc * (1.0 - 0.45 * tip),
				Color(flash * dark, a))


## A unit that reached a base: it lunges into the keep and strikes (a
## slash for a soldier, a bite for a monster), then is gone.
func _draw_breach(e: Dictionary, u: float) -> void:
	var type: String = e.type
	var vis: Dictionary = e.get("vis", {})
	var pos: Vector2 = vis.get("last", e.pos)
	var base: Vector2 = sim.sides[e.side].base_pos()
	var dir := (base - pos).normalized()
	var t: Texture2D
	if MONSTER_ART.has(type):
		t = tex["monster_" + type]
	else:
		var theirs: bool = sim.sides[e.side] == me
		t = tex["troop_%s_%s" % [type, "foe" if theirs else "you"]]
	var lunge := sin(minf(u * 1.6, 1.0) * PI * 0.5)
	var at := pos + dir * 16.0 * lunge
	var sc := 1.0 / PAINT_PX * (SWARM_K if type == "swarm" else 1.0) * (1.0 + 0.25 * lunge)
	_spr(self, t, at, dir.angle(), sc, Color(1, 1, 1, 1.0 - smoothstep(0.5, 1.0, u)))
	if u > 0.3:
		var s := (u - 0.3) / 0.7
		var c := at + dir * 10.0
		if MONSTER_ART.has(type):
			for i in 3:
				var o := dir.orthogonal() * (float(i) - 1.0) * 5.0
				draw_line(c + o - dir * 6.0, c + o + dir * 6.0 * s, Color(1, 0.35, 0.3, 1.0 - s), 2.2, true)
		else:
			draw_arc(c, 12.0, dir.angle() - 1.2 + s * 0.6, dir.angle() + 0.2 + s * 1.2, 12,
				Color(1, 1, 1, 0.9 * (1.0 - s)), 3.0, true)


func _draw_hover() -> void:
	if not show_hover or paused or sim.winner >= 0 or selected_tower != null:
		return
	if pending_spot != null:
		hover = pending_spot
	if not me.field.has_point(hover):
		return
	preview_at = anim
	var spec: Dictionary = Balance.TOWERS[build_type]
	var why := _spot_reason(hover)
	if why == "":
		var ok := me.gold >= sim.tower_cost(me, build_type)
		var c := Color(0.55, 1, 0.55) if ok else Color(0.85, 0.88, 0.92)
		draw_circle(hover, spec.range, Color(c, 0.1))
		draw_arc(hover, spec.range, 0, TAU, 72, Color(c, 0.7), 2.0, true)
		_tower_art(self, hover, build_type, 1.0, true, 0.0, 0.0, 0.6, false, 1.0 if ok else 0.55)
		if not ok:
			why = "Need %d more gold" % (sim.tower_cost(me, build_type) - me.gold)
	else:
		# Can't build here: a red no-entry mark on a dashed outline, never a
		# red tower (red means the enemy).
		draw_circle(hover, TOWER_R, Color(0, 0, 0, 0.18))
		for j in 12:
			var a0 := j * TAU / 12.0
			draw_arc(hover, TOWER_R, a0, a0 + TAU / 24.0, 4, Gfx.BAD, 2.5, true)
		draw_circle(hover, 12.0, Gfx.INK)
		draw_circle(hover, 10.0, Gfx.BAD)
		draw_line(hover + Vector2(-5, -5), hover + Vector2(5, 5), Color.WHITE, 3.0, true)
		draw_line(hover + Vector2(-5, 5), hover + Vector2(5, -5), Color.WHITE, 3.0, true)
	if why != "" and not touch_input:
		hover_msg_at = anim
		# Mouse: say why right under the cursor (touch gets a toast on tap).
		# World text is scaled with the field; keep it 14px on screen.
		var size := ceili(14.0 / minf(px_scale, 1.0))
		var tw := Gfx.width(why, size) + 16.0
		var r := Rect2(hover.x - tw / 2.0, hover.y + TOWER_R + 6.0, tw, size + 8.0)
		Gfx.rounded(self, r, Color(Gfx.SLATE, 0.9), int(r.size.y / 2.0))
		Gfx.text(self, Vector2(hover.x, Gfx.baseline(r.get_center().y, size)), why, size, Gfx.TEXT, null,
			HORIZONTAL_ALIGNMENT_CENTER, 0)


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
		var d: float = t.pos.distance_to(pos)
		if d < Balance.TOWER_SPACING / 2.0:
			return "A tower is already here"
		if d < Balance.TOWER_SPACING:
			return "Too close to a tower"
	return "A tree or rock is in the way"


func _spr(ci: CanvasItem, t: Texture2D, pos: Vector2, angle: float, scale: float,
		mod := Color.WHITE) -> void:
	ci.draw_set_transform(pos, angle, Vector2(scale, scale))
	ci.draw_texture(t, -t.get_size() / 2.0, mod)
	ci.draw_set_transform(Vector2.ZERO)


func _spr_xy(ci: CanvasItem, t: Texture2D, pos: Vector2, angle: float, sx: float, sy: float,
		mod := Color.WHITE) -> void:
	ci.draw_set_transform(pos, angle, Vector2(sx, sy))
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
	_draw_hurt_vignette()
	_draw_tray_band()
	_draw_top_bar()
	if sim.winner < 0:
		_draw_dial()
		_draw_wave_chip()
		_draw_wave_banner()
	_draw_tray()
	if screen != "":
		return
	_draw_hint_target()
	_draw_pill()
	for f in floaters:
		if not f.hud or f.get("wait", 0.0) > 0.0:
			continue
		var k: float = 1.0 - f.ttl / f.max
		var c: Color = f.color
		c.a = clampf((1.0 - k) * 3.0, 0.0, 1.0)
		if c.a <= 0.01:
			continue
		var pop := 1.0 + 0.25 * maxf(0.0, 1.0 - k * 6.0)
		var at: Vector2
		if f.anchor == "gold":
			# Right of the gold chip: bright gold on a small dark pill with a
			# gold edge, rising 14px; full strength until the last 40%.
			c = Color(Color("ffd84a"), clampf((1.0 - k) / 0.4, 0.0, 1.0))
			var tw := Gfx.width(f.text, f.size, Gfx.title_font)
			at = Vector2(gold_chip.end.x + 8.0, gold_chip.get_center().y + 4.0 - 14.0 * k)
			hud.draw_set_transform(at, 0.0, Vector2.ONE * pop)
			var pill := Rect2(0, -16, tw + 18.0, 32)
			Gfx.rounded(hud, pill.grow(1.5), Color(Gfx.GOLD_DARK, c.a), 16)
			Gfx.rounded(hud, pill, Color(Color("10151f"), 0.92 * c.a), 15)
			hud.draw_string_outline(Gfx.title_font, Vector2(9, Gfx.baseline(0, f.size, Gfx.title_font)),
				f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, f.size, 4, Color(Color("10151f"), c.a))
			hud.draw_string(Gfx.title_font, Vector2(9, Gfx.baseline(0, f.size, Gfx.title_font)),
				f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, f.size, c)
		else:
			at = Vector2(income_chip.get_center().x, income_chip.end.y + 24.0 - 8.0 * k)
			hud.draw_set_transform(at, 0.0, Vector2.ONE * pop)
			Gfx.text(hud, Vector2.ZERO, f.text, f.size, c, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 5)
		hud.draw_set_transform(Vector2.ZERO)


func _draw_top_bar() -> void:
	var y := 6.0
	var h := 36.0
	var cy := y + h / 2.0
	var chip := Color(Gfx.SLATE, 0.86)
	# Left: you. Name, lives, income per drop, then gold (the hero number)
	# nearest the dial, so payout coins and "+N" labels stay in the HUD band.
	var x := 10.0
	x = _name_chip(Vector2(x, y), "You", Gfx.YOU, false) + 6.0
	x = _lives_chip(Vector2(x, y), me.lives, Gfx.YOU, true) + 6.0
	income_chip = _income_chip(Vector2(x, y), me.income, Gfx.YOU, false, income_punch)
	x = income_chip.end.x + 6.0
	var gold_txt := str(roundi(gold_shown))
	var gw := maxf(Gfx.width(str(me.gold), 26, Gfx.title_font), 44.0)
	var r := Rect2(x, y, 42.0 + gw + 14.0, h)
	var punch := sin(clampf(drop_punch / 0.3, 0.0, 1.0) * PI)
	Gfx.panel(hud, r, chip, 8, Gfx.YOU)
	if punch > 0.0:
		Gfx.rounded(hud, r.grow(2.0 * punch), Color(Gfx.GOLD, 0.25 * punch), 10)
	var landed := sin(clampf(coin_pulse / 0.1, 0.0, 1.0) * PI) * 0.15
	gold_chip = r
	_draw_coins()
	Gfx.coin(hud, Vector2(x + 20, cy - 1), 11.0 * (1.0 + maxf(punch * 0.2, landed)))
	hud.draw_set_transform(Vector2(x + 38, cy), 0.0, Vector2.ONE * (1.0 + punch * 0.12))
	Gfx.text(hud, Vector2(0, Gfx.baseline(-1, 26, Gfx.title_font)), gold_txt, 26,
		Gfx.GOLD, Gfx.title_font)
	hud.draw_set_transform(Vector2.ZERO)
	gold_chip = r
	# Right: the computer, mirrored, against the right screen edge.
	x = ui_size.x - 10.0
	x = _name_chip(Vector2(x, y), "%s AI" % ai.style.capitalize(), Gfx.FOE, true) - 6.0
	x = _lives_chip(Vector2(x, y), foe.lives, Gfx.FOE, false, true) - 6.0
	_income_chip(Vector2(x, y), foe.income, Gfx.FOE, true)


## Payout: at most five coins, each 0.35s on one arc from the dial into
## the gold chip's coin icon. The arc dips under the chip (its control
## point is below the icon), so the coins pass beneath the gold number,
## never over its digits, and rise into the icon from below. Each shrinks
## from 10px to 6px as it goes and fades out over its last 200ms and its
## last 36px, so it is gone by the time it reaches the icon; the icon
## pulses 1.15x for 100ms as each lands.
func _draw_coins() -> void:
	if screen != "":
		return
	var from := Vector2(ui_size.x / 2.0, 28)
	var to := gold_chip.position + Vector2(20, gold_chip.size.y / 2.0 - 1.0)
	var mid := Vector2(to.x + 4.0, gold_chip.end.y + 32.0)
	for c in coins:
		if c.t < c.delay:
			continue
		var left: float = c.delay + COIN_FLIGHT - c.t
		var u: float = clampf((c.t - c.delay) / (COIN_FLIGHT - 0.04), 0.0, 1.0)
		var k := 1.0 - (1.0 - u) * (1.0 - u)
		var p := from.lerp(mid, k).lerp(mid.lerp(to, k), k)
		# Fades over its last 200ms and its last 36px to the icon (gone 8px
		# out, under the icon), so no frame shows a coin beside the icon.
		var a := minf(clampf(left / 0.2, 0.0, 1.0), clampf((p.distance_to(to) - 8.0) / 28.0, 0.0, 1.0))
		if a > 0.0:
			Gfx.coin(hud, p, lerpf(10.0, 6.0, k), a)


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


func _income_chip(at: Vector2, income: int, team: Color, right: bool, punch_t := 0.0) -> Rect2:
	var num := "+%d" % income
	var nw := Gfx.width(num, 22, Gfx.title_font)
	var w := 14.0 + nw + 4.0 + Gfx.width("/drop", 15) + 12.0
	var r := Rect2(at.x - w if right else at.x, at.y, w, 36.0)
	var punch := sin(clampf(punch_t / 0.35, 0.0, 1.0) * PI)
	Gfx.panel(hud, r, Color(Gfx.SLATE, 0.86), 8, team)
	if punch > 0.0:
		Gfx.rounded(hud, r.grow(2.0 * punch), Color(Gfx.GO, 0.3 * punch), 10)
	var by := Gfx.baseline(r.get_center().y - 1, 22, Gfx.title_font)
	hud.draw_set_transform(Vector2(r.position.x + 14, by), 0.0, Vector2.ONE * (1.0 + punch * 0.15))
	Gfx.text(hud, Vector2.ZERO, num, 22, Gfx.GO, Gfx.title_font)
	hud.draw_set_transform(Vector2.ZERO)
	Gfx.text(hud, Vector2(r.position.x + 18 + nw, by - 1), "/drop", 15, Gfx.MUTED, null,
		HORIZONTAL_ALIGNMENT_LEFT, 3)
	return r


## Gold drop dial: a coin with the seconds to the next drop, ringed by a
## countdown arc, with a "next drop" caption.
func _draw_dial() -> void:
	var c := Vector2(ui_size.x / 2.0, 28)
	var punch := sin(clampf(drop_punch / 0.3, 0.0, 1.0) * PI) * 0.25
	hud.draw_circle(c + Vector2(0, 3), 27.0, Color(0, 0, 0, 0.3))
	hud.draw_circle(c, 27.0, Color(Gfx.SLATE, 0.92))
	hud.draw_arc(c, 22.0, 0, TAU, 48, Color(1, 1, 1, 0.1), 5.0, true)
	var frac := 1.0 - clampf(sim.drop_timer / Balance.DROP_INTERVAL, 0.0, 1.0)
	if frac > 0.0:
		hud.draw_arc(c, 22.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, Gfx.GOLD, 5.0, true)
	var r := 16.0 * (1.0 + punch)
	Gfx.coin(hud, c, r)
	var secs := "%ds" % int(ceilf(sim.drop_timer))
	var size := int(17 * (1.0 + punch))
	Gfx.text(hud, Vector2(c.x, Gfx.baseline(c.y, size, Gfx.title_font)), secs, size,
		Color("5a3c00"), Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)
	var cap := Rect2(c.x - 40, c.y + 26, 80, 20)
	Gfx.rounded(hud, cap, Color(Gfx.SLATE, 0.86), 10)
	Gfx.text(hud, Vector2(c.x, Gfx.baseline(cap.get_center().y, 14)), "next drop", 14,
		Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER, 0)


## Right of the drop dial: the next monster wave, a violet chip with a
## countdown ring and the faces of what's coming (xN each). It pulses
## in its last 5 seconds.
func _draw_wave_chip() -> void:
	var c := Vector2(ui_size.x / 2.0, 28)
	var groups := sim.next_wave()
	# Narrow screens (4:3) have no room for the faces before the computer's
	# chips: just the countdown and the wave number there.
	if ui_size.x < 1180.0:
		groups = []
	var x := c.x + 38.0
	var w := 74.0 + groups.size() * 46.0 + (12.0 if groups.size() > 0 else 0.0)
	var r := Rect2(x, 8, w, 34)
	var soon := sim.wave_timer < 5.0
	var pulse := 0.5 + 0.5 * sin(anim * 10.0) if soon else 0.0
	Gfx.rounded(hud, Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.3), 10)
	Gfx.panel(hud, r, Color(WILD_DARK, 0.92), 10, WILD.lerp(Color.WHITE, 0.4 * pulse))
	var interval := Balance.WAVE_FIRST if sim.wave_index == 0 else Balance.WAVE_INTERVAL
	var frac := 1.0 - clampf(sim.wave_timer / interval, 0.0, 1.0)
	var rc := Vector2(x + 17, r.get_center().y)
	hud.draw_arc(rc, 11.0, 0, TAU, 32, Color(1, 1, 1, 0.12), 3.5, true)
	hud.draw_arc(rc, 11.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 32, WILD.lightened(0.35), 3.5, true)
	Gfx.text(hud, Vector2(rc.x, Gfx.baseline(rc.y, 12, Gfx.title_font)), str(int(ceilf(sim.wave_timer))), 12,
		Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)
	Gfx.text(hud, Vector2(x + 33, Gfx.baseline(rc.y - 7, 11)), "WAVE", 11, Color(WILD.lightened(0.5), 0.9))
	Gfx.text(hud, Vector2(x + 33, Gfx.baseline(rc.y + 8, 16, Gfx.title_font)), str(sim.wave_index + 1), 16,
		Color.WHITE, Gfx.title_font)
	var ix := x + 78.0
	for g in groups:
		var ic := Vector2(ix + 13, rc.y)
		hud.draw_circle(ic, 13.0, Color(0, 0, 0, 0.25))
		_monster_icon(hud, ic, g[0], 0.62)
		Gfx.text(hud, Vector2(ix + 27, Gfx.baseline(rc.y + 3, 14, Gfx.title_font)), "×%d" % g[1], 14,
			Color.WHITE, Gfx.title_font)
		ix += 46.0


## A monster's painted face for the HUD, facing up.
func _monster_icon(ci: CanvasItem, c: Vector2, type: String, k: float) -> void:
	var t: Texture2D = tex["monster_" + type]
	var fit := 26.0 / (t.get_width() / PAINT_PX)
	_spr(ci, t, c, -PI / 2.0, fit * k * 1.4 / PAINT_PX)


## When a wave arrives: "WAVE N" and what it is, big in the middle of the
## field for two seconds (pops in, holds, fades).
func _draw_wave_banner() -> void:
	var age := anim - wave_banner_at
	if age > 2.2 or screen != "":
		return
	var a := clampf(age / 0.15, 0.0, 1.0) * (1.0 - clampf((age - 1.7) / 0.5, 0.0, 1.0))
	var pop := 1.0 + 0.25 * maxf(0.0, 1.0 - age / 0.2)
	# Over the computer's half, clear of toasts (river) and our own field.
	var c := _to_ui(Vector2(Sim.WORLD.x / 2.0, 200))
	var names := []
	for g in Balance.wave(wave_banner_index):
		names.append(("%d %s" % [g[1], PLURAL[g[0]]]) if g[1] > 1 else Balance.MONSTERS[g[0]].name)
	var sub := " & ".join(names)
	var w := maxf(Gfx.width(sub, 18) + 40.0, 220.0)
	hud.draw_set_transform(c, 0.0, Vector2.ONE * pop)
	var r := Rect2(-w / 2.0, -34, w, 68)
	Gfx.rounded(hud, r.grow(3), Color(0, 0, 0, 0.35 * a), 16)
	Gfx.panel(hud, r, Color(WILD_DARK, 0.93 * a), 14, Color(WILD, a))
	Gfx.text(hud, Vector2(0, Gfx.baseline(-10, 30, Gfx.title_font)), "WAVE %d" % (wave_banner_index + 1), 30,
		Color(1, 1, 1, a), Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 4)
	Gfx.text(hud, Vector2(0, Gfx.baseline(18, 18)), sub, 18, Color(WILD.lightened(0.55), a), null,
		HORIZONTAL_ALIGNMENT_CENTER, 3)
	hud.draw_set_transform(Vector2.ZERO)


## A solid band for the tray, so it reads as its own strip of the screen
## and not as buttons floating over the grass.
func _draw_tray_band() -> void:
	var band := _tray_band()
	for i in 4:
		hud.draw_rect(Rect2(band.position.x, band.position.y - 8.0 + i * 2.0, band.size.x, 2.0),
			Color(0, 0, 0, 0.04 + i * 0.04))
	# One continuous dark strip; the groups are slightly raised wells in it.
	hud.draw_rect(band, Color("151b27"))
	hud.draw_rect(Rect2(band.position, Vector2(band.size.x, 2.0)), Color("2e3a4c"))


func _draw_tray() -> void:
	var labels := ["Build", "Send", ""]
	for i in tray_groups.size():
		var g: Rect2 = tray_groups[i]
		if labels[i] != "":
			var tw := Gfx.width(labels[i], 15) + 20.0
			var tab := Rect2(g.position.x + 10, g.position.y - 21, tw, 28)
			Gfx.panel(hud, tab, Color("212b39"), 7, Color(0, 0, 0, 0), 0)
			Gfx.text(hud, Vector2(tab.position.x + 10, g.position.y - 4), labels[i], 15,
				Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
		Gfx.panel(hud, g, Color("212b39"), 10)


## While a hint is up, the button it talks about gets a pulsing gold ring.
func _draw_hint_target() -> void:
	var a := _hint_alpha()
	var b := _hint_target()
	if a <= 0.0 or b == null:
		return
	var pulse := 0.5 + 0.5 * sin(anim * 6.0)
	var r := Rect2(b.position, b.size).grow(3.0 + pulse * 3.0)
	Gfx.rounded(hud, r, Color(Gfx.GOLD, a * (0.55 + 0.45 * pulse)), 12)


## One dark pill for hints and every short message, always in the same
## place: centered on the river, which no lane crosses. A refused tap also
## leaves a red X where the finger was.
func _draw_pill() -> void:
	var msg := ""
	var alpha := 1.0
	var icon := Gfx.GOLD
	var mark := "i"
	if toast_time > 0.0:
		msg = toast
		alpha = clampf(toast_time * 5.0, 0.0, 1.0)
		icon = Gfx.BAD if toast_bad else Gfx.YOU
		mark = "!" if toast_bad else "i"
	else:
		alpha = _hint_alpha()
		if alpha > 0.0:
			msg = HINTS[hint_step]
			mark = "!"
	if msg == "" or alpha <= 0.0:
		return
	alpha = snappedf(alpha, 0.05)
	var size := 17
	var w := minf(Gfx.width(msg, size) + 62.0, ui_size.x - 20.0)
	while Gfx.width(msg, size) + 62.0 > w and size > 14:
		size -= 1
	var r := _pill_rect(w)
	var x := r.position.x
	var bg := Color(Gfx.SLATE, 0.93 * alpha)
	Gfx.panel(hud, r, bg, 21, Color(0, 0, 0, 0), 6)
	var cy := r.get_center().y
	hud.draw_circle(Vector2(x + 23, cy), 12.0, Color(icon, alpha))
	Gfx.text(hud, Vector2(x + 23, Gfx.baseline(cy, 18, Gfx.title_font)), mark, 18,
		Color(Gfx.INK, alpha), Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)
	Gfx.text(hud, Vector2(x + 44, Gfx.baseline(cy, size)), msg, size, Color(Gfx.TEXT, alpha), null,
		HORIZONTAL_ALIGNMENT_LEFT, 0)


## Where hints and info toasts go: on the river between the two fields,
## the one strip that no lane ever crosses.
func _pill_rect(w: float) -> Rect2:
	var river := _to_ui(Vector2(0, (Sim.AI_FIELD.end.y + Sim.PLAYER_FIELD.position.y) / 2.0)).y
	return Rect2(floorf((ui_size.x - w) / 2.0), roundf(river - 20.0), w, 40)


## Red glow around the screen edges right after a troop reaches our base.
func _draw_hurt_vignette() -> void:
	if hurt_vignette <= 0.0:
		return
	var a := hurt_vignette / 0.5
	var u := ui_size
	for i in 6:
		var w := 6.0 + i * 7.0
		var c := Color(Gfx.BAD, 0.16 * a * (1.0 - i / 6.0))
		hud.draw_rect(Rect2(0, 0, u.x, w), c)
		hud.draw_rect(Rect2(0, u.y - w, u.x, w), c)
		hud.draw_rect(Rect2(0, 0, w, u.y), c)
		hud.draw_rect(Rect2(u.x - w, 0, w, u.y), c)


# --- Buttons -------------------------------------------------------------------

## Kenney UI Pack button images as 9-slice boxes.
## dim=true gives the grey-washed version used for unaffordable buttons.
func _style(name: String, dim := false) -> StyleBoxTexture:
	var key := name + ("_dim" if dim else "")
	if styles.has(key):
		return styles[key]
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/%s.png" % name)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		sb.set_texture_margin(side, 12)
	if dim:
		# Grey cards go a clear step darker (#8E96A3 face); blue ones sink
		# to a deep slate blue (#1C4E73 face), so the bright cyan progress
		# bar is the only lit thing on them.
		sb.modulate_color = Color(0.651, 0.682, 0.706) if name.begins_with("button_grey") \
			else Color(1.0, 0.49, 0.535)
	styles[key] = sb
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
func _paint_box(b: Button, style: String, st: Dictionary, lift := 0.0,
		outline_col := Color(0, 0, 0, 0), dim := false) -> Rect2:
	var r := Rect2(Vector2.ZERO, b.size)
	r.position.y -= lift
	if outline_col.a > 0.0:
		Gfx.rounded(b, r.grow(3), outline_col, 9)
	var sb := _style(style, dim)
	if st.down:
		r.position.y += 3
		r.size.y -= 3
		if style in ["button_blue", "button_grey"]:
			sb = _style(style + "_pressed", dim)
	b.draw_style_box(sb, r)
	if st.hover and not st.down:
		Gfx.rounded(b, r.grow(-2), Color(1, 1, 1, 0.08), 6)
	var content := r
	if not st.down:
		content.size.y -= 4
	return content


## A steel-blue tray card (Build, Fast/Menu), built like the Send cards'
## Kenney boxes: a #3B4E66 face with a lighter #4D6382 top, a thin lit
## top edge and a 3px #2A384A lip along the bottom; `dim` sinks it to a
## darker slate. Returns the content rect, like _paint_box.
const CARD_FACE := Color("3b4e66")
const CARD_TOP := Color("4d6382")
const CARD_LIP := Color("2a384a")
func _paint_steel(b: Button, st: Dictionary, lift := 0.0, outline_col := Color(0, 0, 0, 0),
		dim := false) -> Rect2:
	var r := Rect2(Vector2.ZERO, b.size)
	r.position.y -= lift
	if outline_col.a > 0.0:
		Gfx.rounded(b, r.grow(3), outline_col, 10)
	var lip := 3.0
	if st.down:
		r.position.y += 3
		r.size.y -= 3
		lip = 1.0
	var face := CARD_FACE
	var top := CARD_TOP
	var edge := CARD_LIP
	if dim:
		# Can't afford: a dark #222838 slate, well below the lit card.
		face = Color("222838")
		top = Color("282f42")
		edge = Color("171b26")
	Gfx.rounded(b, r, Color("10151f"), 8)
	var inner := r.grow(-1.0)
	Gfx.rounded(b, inner, edge, 7)
	var f := Rect2(inner.position, inner.size - Vector2(0, lip))
	Gfx.rounded(b, f, face, 7)
	Gfx.rounded(b, Rect2(f.position, Vector2(f.size.x, f.size.y * 0.5)), top, 7)
	b.draw_rect(Rect2(f.position.x, f.position.y + f.size.y * 0.5 - 7.0, f.size.x, 7.0), face.lerp(top, 0.5))
	if dim:
		b.draw_line(f.position + Vector2(6, 1), Vector2(f.end.x - 6, f.position.y + 1), Color(1, 1, 1, 0.06), 1.0)
	else:
		# A lit 2px #6E8BB0 top bevel: an affordable card reads raised.
		b.draw_line(f.position + Vector2(5, 1.5), Vector2(f.end.x - 5, f.position.y + 1.5), Color("6e8bb0"), 2.0)
	if st.hover and not st.down:
		Gfx.rounded(b, f.grow(-1), Color(1, 1, 1, 0.07), 6)
	var content := r
	if not st.down:
		content.size.y -= 4
	return content


func _paint_tower_button(b: Button, st: Dictionary, type: String) -> void:
	var cost := sim.tower_cost(me, type)
	var afford := me.gold >= cost
	var on: bool = st.on and screen != "over"
	# Selected: lifted in a gold ring; selected but not affordable: a muted
	# brass ring, no glow. Unaffordable cards keep their full face and a
	# legible name: only the badge goes greyer and the price red, plus
	# the "saving up" bar.
	var ring := Color(0, 0, 0, 0)
	if on:
		ring = Gfx.GOLD if afford else Color("b8973a")
	var r := _paint_steel(b, st, 4.0 if on and afford else 0.0, ring, not afford)
	var bar := r
	# Cards a little wider than TOWER_W (one-row tray) keep the same
	# layout, centered; the wide cards of the two-row tray (tablets) are
	# laid out from the left instead (badge 14 px in, name and price at
	# 64 px), so there is no dead strip left of the badge.
	var lx := 24.0
	var tx0 := 48.0
	if r.size.x > TOWER_W + 30.0:
		lx = 14.0 + 23.0
		tx0 = 64.0
	else:
		var ox := floorf(maxf(0.0, r.size.x - TOWER_W) / 2.0)
		r = Rect2(r.position.x + ox, r.position.y, r.size.x - ox * 2.0, r.size.y)
	var icon_c := Vector2(r.position.x + lx, r.get_center().y + 2)
	# Type badge: the tower on a disc in its type's accent color (steel,
	# bronze, ice, olive), so the four read apart at a glance, like the
	# Send cards' units on their team discs.
	var accent: Color = TURRET_ART[type].accent
	if not afford:
		accent = accent.lerp(Color(accent.get_luminance(), accent.get_luminance(), accent.get_luminance()), 0.5)
	b.draw_circle(icon_c + Vector2(0, 1.5), 22.5, Color(0, 0, 0, 0.22))
	# A 1px dark ring parts the badge from the dark unaffordable card.
	b.draw_circle(icon_c, 23.0, Color("0e121c"), true, -1.0, true)
	b.draw_circle(icon_c, 22.0, accent)
	# Frost's inner disc is a deep ice blue, so the pale crystal shows on it.
	var inner: Color = TURRET_ART[type].get("badge", accent.lightened(0.3))
	if not afford:
		inner = inner.lerp(Color(inner.get_luminance(), inner.get_luminance(), inner.get_luminance()), 0.5)
	b.draw_circle(icon_c, 18.5, inner)
	b.draw_arc(icon_c, 21.0, 0, TAU, 36, TOWER_OUTLINE, 2.0, true)
	# Unaffordable: the turret desaturated (its _grey copy), at full alpha,
	# so it stays readable on the slate card.
	_tower_art(b, icon_c, type, 0.8, true, 0.0, 0.0, 1.0, false, 1.0,
		not afford, 1, true)
	var tx := r.position.x + tx0
	var name: String = Balance.TOWERS[type].name
	var size := Gfx.fit_size(name, r.end.x - 7 - tx, 15, 14)
	Gfx.text(b, Vector2(tx, r.position.y + 24), name, size, Color.WHITE if afford else Color("9fb0c4"),
		null, HORIZONTAL_ALIGNMENT_LEFT, 4 if afford else 0)
	_cost(b, Vector2(tx, r.position.y + 42), cost, afford, r.end.x - 4 - tx)
	if not afford:
		_progress(b, bar, float(me.gold) / cost, Color("bfe6ff"))


func _paint_troop_button(b: Button, st: Dictionary, type: String) -> void:
	var spec: Dictionary = Balance.TROOPS[type]
	var afford: bool = me.gold >= spec.cost
	# Send cards are Kenney's saturated blue with white text; Build cards
	# are the same build of card in steel blue (_paint_steel).
	var r := _paint_box(b, "button_blue", st, 0.0, Color(0, 0, 0, 0), not afford)
	var bar := r
	# Cards a little wider than TROOP_W keep the same layout, centered; the
	# wide cards of the two-row tray (tablets) share the Build cards' grid
	# (token centred 37 px in, name and price at 64 px), so both rows line up.
	var lx := 24.0
	var tx0 := 48.0
	if two_rows and r.size.x > TROOP_W + 30.0:
		lx = 14.0 + 23.0
		tx0 = 64.0
	else:
		var ox := floorf(maxf(0.0, r.size.x - TROOP_W) / 2.0)
		r = Rect2(r.position.x + ox, r.position.y, r.size.x - ox * 2.0, r.size.y)
	var icon_c := Vector2(r.position.x + lx, r.position.y + 29)
	var tk := 0.92
	_troop_art(b, icon_c, type, true, -PI / 2.0, tk, Color.WHITE, 1.0 if afford else 0.6, false, true)
	var tx := r.position.x + tx0
	var size := Gfx.fit_size(spec.name, r.end.x - 6 - tx, 15, 14)
	Gfx.text(b, Vector2(tx, r.position.y + 23), spec.name, size,
		Color.WHITE if afford else Color("9fb3c8"), null, HORIZONTAL_ALIGNMENT_LEFT, 4 if afford else 0)
	# Income chip: how much this troop adds to every future drop.
	var chip_txt := "+%d" % spec.income
	var cw := Gfx.width(chip_txt, 14, Gfx.title_font) + 9.0
	_cost(b, Vector2(tx, r.position.y + 42), spec.cost, afford, r.end.x - cw - 9 - tx)
	var chip := Rect2(r.end.x - cw - 5, r.position.y + 32, cw, 20)
	Gfx.rounded(b, chip, Gfx.GO.darkened(0.2 if afford else 0.45), 10)
	Gfx.text(b, Vector2(chip.get_center().x, Gfx.baseline(chip.get_center().y, 15, Gfx.title_font)),
		chip_txt, 14, Color.WHITE if afford else Color(0.85, 0.88, 0.9), Gfx.title_font,
		HORIZONTAL_ALIGNMENT_CENTER, 3)
	if not afford:
		_progress(b, bar, float(me.gold) / spec.cost, Color("bfe6ff"))


## Coin and price. An unaffordable price sits in a neutral dark pill in
## soft red, so it reads on any card.
## `max_w` (from `at`): a long price shrinks to fit, down to 14px.
func _cost(ci: CanvasItem, at: Vector2, cost: int, afford: bool, max_w := INF) -> void:
	var txt := str(cost)
	var fs := Gfx.fit_size(txt, max_w - 22.0, 18, 14, Gfx.title_font)
	if not afford:
		var w := 17.0 + Gfx.width(txt, fs, Gfx.title_font) + 5.0
		Gfx.rounded(ci, Rect2(at.x - 2, at.y - 10, w + 1, 20), Color("2a3245"), 10)
	Gfx.coin(ci, at + Vector2(7, 0), 7.0)
	Gfx.text(ci, Vector2(at.x + 17, Gfx.baseline(at.y, fs, Gfx.title_font)), txt, fs,
		Color.WHITE if afford else Color("ff7a7a"), Gfx.title_font, HORIZONTAL_ALIGNMENT_LEFT,
		4 if afford else 0)


## Thin bar along the bottom of an unaffordable button: how close you are.
## Never yellow: yellow only means "selected".
func _progress(ci: CanvasItem, r: Rect2, frac: float, color: Color) -> void:
	var bar := Rect2(r.position.x + 8, r.end.y - 7, r.size.x - 16, 4)
	Gfx.rounded(ci, bar, Color(Gfx.INK, 0.55), 2)
	bar.size.x *= clampf(frac, 0.0, 1.0)
	if bar.size.x >= 2.0:
		Gfx.rounded(ci, bar, color, 2)


func _paint_util(b: Button, st: Dictionary, kind: String) -> void:
	var on := kind == "fast" and speed == 2
	var r := _paint_steel(b, st, 0.0, Gfx.GOLD if on else Color(0, 0, 0, 0))
	var c := Vector2(r.get_center().x, r.position.y + 22)
	match kind:
		"fast":
			Gfx.fast(b, c, 11.0, Gfx.GOLD if on else Color.WHITE)
		"menu":
			Gfx.bars(b, c, 11.0, Color.WHITE)
	var label := "2x" if on else ("Fast" if kind == "fast" else "Menu")
	Gfx.text(b, Vector2(c.x, r.position.y + 50), label, 14, Color.WHITE, null,
		HORIZONTAL_ALIGNMENT_CENTER, 3)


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
	# A visible track: lighter than the panel, with a fine edge.
	var track := StyleBoxFlat.new()
	track.bg_color = Color("39445a")
	track.border_color = Color("4a5670")
	track.set_border_width_all(1)
	track.set_corner_radius_all(6)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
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
	root.size = Sim.WORLD
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	ui.add_child(root)
	ui_root = root

	# The HUD covers the whole UI space; _layout() pins the chips to the top
	# corners and the tray to the bottom edge.
	hud = Control.new()
	hud.size = Sim.WORLD
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	root.add_child(hud)

	var group := ButtonGroup.new()
	for type in Balance.TOWERS:
		var b := _button(hud, Rect2(0, 0, TOWER_W, BTN_H),
			func(bb, st): _paint_tower_button(bb, st, type))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = type == build_type
		b.pressed.connect(_on_tower_button.bind(type))
		tower_buttons[type] = b
	for type in Balance.TROOPS:
		var b := _button(hud, Rect2(0, 0, TROOP_W, BTN_H),
			func(bb, st): _paint_troop_button(bb, st, type))
		b.pressed.connect(_on_troop_button.bind(type))
		troop_buttons[type] = b
	btn_speed = _button(hud, Rect2(0, 0, UTIL_W, BTN_H),
		func(bb, st): _paint_util(bb, st, "fast"))
	btn_speed.pressed.connect(_on_speed)
	btn_pause = _button(hud, Rect2(0, 0, UTIL_W, BTN_H),
		func(bb, st): _paint_util(bb, st, "menu"))
	btn_pause.pressed.connect(_on_pause)

	_build_tower_panel()
	_build_overlay(root)


## Upgrade / sell popover that points at the selected tower.
func _build_tower_panel() -> void:
	tower_panel = Control.new()
	tower_panel.size = Vector2(312, 180)
	tower_panel.visible = false
	tower_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tower_panel.draw.connect(_draw_tower_panel)
	hud.add_child(tower_panel)
	btn_upgrade = _button(tower_panel, Rect2(12, 112, 160, 56), _paint_upgrade)
	btn_upgrade.pressed.connect(_on_upgrade)
	btn_sell = _button(tower_panel, Rect2(182, 112, 118, 56), _paint_sell)
	btn_sell.pressed.connect(_on_sell)
	# Close: a 28px cross in the corner with a 44px hit area.
	var close := _button(tower_panel, Rect2(tower_panel.size.x - 48, 4, 44, 44), _paint_close)
	close.pressed.connect(func():
		selected_tower = null
		_play("click", -8.0)
		_refresh_ui())


func _paint_close(b: Button, st: Dictionary) -> void:
	var c := b.size / 2.0
	if st.hover or st.down:
		b.draw_circle(c, 17.0, Gfx.SLATE_HI)
	var col := Gfx.TEXT if st.hover or st.down else Color("9aa5b8")
	var d := 7.5
	b.draw_line(c + Vector2(-d, -d), c + Vector2(d, d), col, 3.0, true)
	b.draw_line(c + Vector2(-d, d), c + Vector2(d, -d), col, 3.0, true)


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
	# The tower badge a little smaller, padded in from the panel corner,
	# with clear air before the title.
	_tower_art(tp, Vector2(36, 37), t.type, 0.78, true, 0.0, 0.0, 1.0, false, 1.0, false, t.level)
	Gfx.text(tp, Vector2(68, 43), spec.name, 26, Gfx.TEXT, Gfx.title_font)
	var lv := "%d/%d" % [t.level, Balance.MAX_LEVEL]
	var lv_w := Gfx.width(lv, 18, Gfx.title_font)
	var lv_r := Rect2(tp.size.x - 52 - lv_w - 42, 12, lv_w + 42, 28)
	Gfx.rounded(tp, lv_r, Gfx.SLATE_HI, 14)
	Gfx.text(tp, Vector2(lv_r.position.x + 10, Gfx.baseline(lv_r.get_center().y, 14)), "Lv", 14,
		Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
	Gfx.text(tp, Vector2(lv_r.end.x - 10, Gfx.baseline(lv_r.get_center().y, 18, Gfx.title_font)), lv, 18,
		Gfx.GOLD, Gfx.title_font, HORIZONTAL_ALIGNMENT_RIGHT, 0)
	var blurb: String = spec.blurb
	Gfx.text(tp, Vector2(16, 70), blurb[0].to_upper() + blurb.substr(1), 15, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
	var now := Balance.tower_stats(t.type, t.level)
	var maxed: bool = t.level >= Balance.MAX_LEVEL
	var nxt := now if maxed else Balance.tower_stats(t.type, t.level + 1)
	_stat(tp, Vector2(16, 97), "Dmg", now.damage, nxt.damage, maxed)
	_stat(tp, Vector2(170, 97), "Range", now.range, nxt.range, maxed)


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


## Flat button in the panel palette, with the same 4px "depth" edge as the
## Kenney buttons. Returns the face rect.
func _paint_flat(b: Button, st: Dictionary, fill: Color) -> Rect2:
	var r := Rect2(Vector2.ZERO, b.size)
	if st.down:
		r.position.y += 3
		r.size.y -= 3
	Gfx.rounded(b, r, fill.darkened(0.4), 10)
	var face := Rect2(r.position, Vector2(r.size.x, r.size.y - (0.0 if st.down else 4.0)))
	Gfx.rounded(b, face, fill.lightened(0.06) if st.hover else fill, 10)
	Gfx.rounded(b, Rect2(face.position + Vector2(6, 2), Vector2(face.size.x - 12, 2)),
		Color(1, 1, 1, 0.12), 1)
	return face


## Upgrade: green when you can afford it; a dark locked button with the
## price in red and how much is missing when you can't.
func _paint_upgrade(b: Button, st: Dictionary) -> void:
	var t = selected_tower
	if t == null:
		return
	var cost := sim.upgrade_cost(t)
	if cost < 0:
		var r0 := _paint_flat(b, {"down": false, "hover": false, "on": false}, Color("3a4352"))
		Gfx.text(b, Vector2(r0.get_center().x, Gfx.baseline(r0.get_center().y, 18, Gfx.title_font)),
			"Max level", 18, Gfx.GOLD, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 0)
		return
	var afford := me.gold >= cost
	var cx := b.size.x / 2.0
	if afford:
		var r := _paint_box(b, "button_green", st)
		Gfx.text(b, Vector2(cx, r.position.y + 22), "Upgrade", 19, Color.WHITE, Gfx.title_font,
			HORIZONTAL_ALIGNMENT_CENTER, 4)
		var cw := 17.0 + Gfx.width(str(cost), 18, Gfx.title_font)
		_cost(b, Vector2(cx - cw / 2.0, r.position.y + 39), cost, true)
		return
	var f := _paint_flat(b, {"down": false, "hover": false, "on": false}, Color("3a4352"))
	Gfx.text(b, Vector2(cx, f.position.y + 22), "Upgrade", 19, Color(Gfx.TEXT, 0.55), Gfx.title_font,
		HORIZONTAL_ALIGNMENT_CENTER, 0)
	var need := "need %d more" % (cost - me.gold)
	var cw2 := 17.0 + Gfx.width(str(cost), 18, Gfx.title_font) + 8.0 + Gfx.width(need, 14)
	var x0 := cx - cw2 / 2.0
	Gfx.coin(b, Vector2(x0 + 7, f.position.y + 39), 7.0)
	Gfx.text(b, Vector2(x0 + 17, Gfx.baseline(f.position.y + 39, 18, Gfx.title_font)), str(cost), 18,
		Color("ff6b6b"), Gfx.title_font, HORIZONTAL_ALIGNMENT_LEFT, 0)
	Gfx.text(b, Vector2(x0 + cw2 - Gfx.width(need, 14), Gfx.baseline(f.position.y + 39, 14)), need, 14,
		Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_LEFT, 0)


## Sell is quiet on purpose (dark, red text) so it isn't the loudest thing
## on the panel and doesn't invite mis-taps.
func _paint_sell(b: Button, st: Dictionary) -> void:
	if selected_tower == null:
		return
	var r := _paint_flat(b, st, Color("2a3342"))
	var cx := r.get_center().x
	var red := Color("ff6b6b")
	Gfx.text(b, Vector2(cx, r.position.y + 22), "Sell", 19, red, Gfx.title_font,
		HORIZONTAL_ALIGNMENT_CENTER, 0)
	var v := "+%d" % sim.sell_value(selected_tower)
	var cw := 17.0 + Gfx.width(v, 18, Gfx.title_font)
	Gfx.coin(b, Vector2(cx - cw / 2.0 + 7, r.position.y + 39), 7.0)
	Gfx.text(b, Vector2(cx - cw / 2.0 + 17, Gfx.baseline(r.position.y + 39, 18, Gfx.title_font)), v, 18,
		Gfx.TEXT, Gfx.title_font, HORIZONTAL_ALIGNMENT_LEFT, 0)


# --- Overlay screens -------------------------------------------------------------

const PAGE_SIZE := {
	"menu": Vector2(640, 552), "settings": Vector2(480, 400),
	"pause": Vector2(440, 330), "over": Vector2(600, 410),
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
	music_slider = _slider(set_page, Rect2(150, 96, 228, 40), music_volume)
	music_slider.value_changed.connect(_on_music_volume)
	sfx_slider = _slider(set_page, Rect2(150, 152, 228, 40), sfx_volume)
	sfx_slider.value_changed.connect(_on_sfx_volume)
	for sl in [music_slider, sfx_slider]:
		sl.value_changed.connect(func(_v): ov_panel.queue_redraw())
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
	var again := _button(over, Rect2(56, 326, 236, 60),
		func(bb, st): _paint_play(bb, st, "Play again", 24))
	again.pressed.connect(func(): _new_game(difficulty))
	var change := _button(over, Rect2(308, 326, 236, 60),
		func(bb, st): _paint_action(bb, st, "button_grey", "Change map", 24))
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


func _paint_play(b: Button, st: Dictionary, label: String, size := 30) -> void:
	var r := _paint_box(b, "button_green", st)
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
	# Selection is an outline only, so every card's label stays on one line.
	var r := Rect2(Vector2.ZERO, b.size)
	if st.on:
		Gfx.rounded(b, r.grow(3), Gfx.GOLD, 11)
	Gfx.rounded(b, r, Gfx.SLATE_HI.lightened(0.06 if st.hover else 0.0), 9)
	var th := Rect2(r.position + Vector2(7, 7), Vector2(r.size.x - 14, 58))
	var bd: Dictionary = Biomes.DATA[Biomes.name_for(i)]
	Gfx.rounded(b, th, bd.me_grass.darkened(0.12), 6)
	# The biome's river along the bottom of the thumbnail.
	b.draw_rect(Rect2(th.position + Vector2(0, th.size.y - 5), Vector2(th.size.x, 3)), bd.water_col)
	var pts := PackedVector2Array()
	for p in Maps.LIST[i].points:
		pts.append(th.position + Vector2(8.0 + (p.x / Sim.WORLD.x) * (th.size.x - 16.0),
			(p.y - Sim.AI_FIELD.position.y) / Sim.AI_FIELD.size.y * (th.size.y - 8) + 4))
	b.draw_polyline(pts, bd.edge[0], 6.0, true)
	b.draw_polyline(pts, bd.edge[1].lightened(0.35), 4.0, true)
	# Start (your troops enter) and end (the enemy base), white-rimmed.
	for e in [[pts[0], DISC_YOU], [pts[pts.size() - 1], DISC_FOE]]:
		b.draw_circle(e[0], 7.0, Color.WHITE)
		b.draw_circle(e[0], 5.0, e[1])
	Gfx.text(b, Vector2(r.get_center().x, r.end.y - 10), Maps.LIST[i].name, 15,
		Gfx.GOLD if st.on else Gfx.TEXT, null, HORIZONTAL_ALIGNMENT_CENTER, 0)


## The title lockup: a Gun tower beside the name, the word in gold with a
## heavy ink outline, a dark drop shadow and a soft top highlight.
func _draw_logo(ci: CanvasItem, at: Vector2) -> void:
	var word := "Tower Defense"
	var size := 62
	var f: Font = Gfx.title_font
	var ww := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var icon := 48.0
	var gap := 16.0
	var x0 := at.x - (icon + gap + ww) / 2.0
	var cy := at.y - (f.get_ascent(size) - f.get_descent(size)) / 2.0
	# Icon on a dark coin so it sits on the panel like a badge.
	var ic := Vector2(x0 + icon / 2.0, cy + 2)
	ci.draw_circle(ic + Vector2(0, 6), icon / 2.0 + 6, Color(0, 0, 0, 0.35))
	ci.draw_circle(ic, icon / 2.0 + 6, Gfx.INK)
	ci.draw_circle(ic, icon / 2.0 + 4, Gfx.YOU.darkened(0.15))
	_tower_art(ci, ic, "gun", icon / (TOWER_R * 2.0), true, PI / 4.0)
	var pos := Vector2(x0 + icon + gap, at.y)
	# Shadow, outline, fill.
	ci.draw_string_outline(f, pos + Vector2(0, 6), word, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8,
		Color(0, 0, 0, 0.45))
	ci.draw_string(f, pos + Vector2(0, 6), word, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.45))
	ci.draw_string_outline(f, pos, word, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, Color("10151f"))
	ci.draw_string(f, pos, word, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Gfx.GOLD)


func _show_screen(name: String) -> void:
	screen = name
	overlay.visible = name != ""
	# Behind the start menu the map is a preview, not a running game: no
	# chips and no tray.
	var was := hud.visible
	hud.visible = not (name == "menu" or (name == "settings" and settings_back == "menu"))
	if was != hud.visible:
		_layout()  # The vignette covers the tray's band too while it is hidden.
	for p in pages:
		pages[p].visible = p == name
	if name != "":
		selected_tower = null
		ov_panel.size = _page_size(name)
		_place_panel()
		for d in diff_buttons:
			diff_buttons[d].set_pressed_no_signal(d == difficulty)
		for i in map_buttons.size():
			map_buttons[i].set_pressed_no_signal(i == map_index)
	_refresh_ui()


func _place_panel() -> void:
	if ov_panel == null:
		return
	ov_panel.position = ((ui_size - ov_panel.size) / 2.0).floor()
	if hud.visible:
		# Keep the panel clear of the tray (and its tabs) when it shows.
		ov_panel.position.y = maxf(minf(ov_panel.position.y, _tray_top() - 12.0 - ov_panel.size.y), 0.0)


func _draw_overlay_bg() -> void:
	var vp := overlay.size
	var dim := Color(0.04, 0.06, 0.09, 0.62)
	if screen == "over" and not over_win:
		# #1A0E12: a cool dark plum, with the slate grade (_mood) under it,
		# so the lost field reads cold and dark, not sepia.
		dim = Color(0.102, 0.055, 0.071, 0.55)
	overlay.draw_rect(Rect2(Vector2.ZERO, vp), dim)
	if screen == "over" and over_win:
		for c in confetti:
			var y: float = fmod(c.y + c.v * over_time + 2.0, 1.25) - 0.1
			var p := Vector2(c.x * vp.x + sin(over_time * 2.0 + c.sway) * 14.0, y * vp.y)
			# Only between the top chips and the tray: never over the HUD.
			if p.y < 58.0 or p.y > _tray_top() - 6.0:
				continue
			if c.ribbon:
				# 14x8, tumbling: its height flips through zero, showing the
				# darker back face.
				var flip := sin(over_time * 3.0 + c.sway)
				overlay.draw_set_transform(p, c.rot + c.spin * over_time, Vector2(1, flip))
				overlay.draw_rect(Rect2(-7, -4, 14, 8), c.c if flip > 0.0 else c.c.darkened(0.3))
				continue
			overlay.draw_set_transform(p, c.rot + c.spin * over_time, Vector2(1, 0.55 + 0.45 * sin(over_time * 5.0 + c.sway)))
			overlay.draw_rect(Rect2(-c.s / 2.0, -c.s / 4.0, c.s, c.s / 2.0), c.c)
		overlay.draw_set_transform(Vector2.ZERO)


func _draw_ov_panel() -> void:
	var p := ov_panel
	var w := p.size.x
	Gfx.panel(p, Rect2(Vector2.ZERO, p.size), Gfx.SLATE, 14, Color(0, 0, 0, 0), 18)
	match screen:
		"menu":
			_draw_logo(p, Vector2(w / 2.0, 84))
			var bullets := [
				["tower", "Build towers to stop enemy troops and monster waves."],
				["troop", "Send troops up the top lane to hit the enemy base."],
				["coin", "Every troop you send raises your gold per drop."],
			]
			var y := 109.0
			var bx := 84.0
			for item in bullets:
				var c := Vector2(bx, y + 12)
				match item[0]:
					"tower": _tower_art(p, c, "gun", 0.64, true)
					"troop":
						_troop_art(p, c, "knight", true, -PI / 2.0, 0.8)
					"coin": Gfx.coin(p, c, 14.0)
				Gfx.text(p, Vector2(bx + 32, Gfx.baseline(c.y, 18)), item[1], 18, Gfx.TEXT, null,
					HORIZONTAL_ALIGNMENT_LEFT, 0)
				y += 37.0
			Gfx.text(p, Vector2(w / 2.0, 350), "Difficulty", 15, Gfx.MUTED, null,
				HORIZONTAL_ALIGNMENT_CENTER, 0)
			var seg_w := 136.0 * 3 + 8
			Gfx.rounded(p, Rect2((w - seg_w) / 2.0, 356, seg_w, 60), Gfx.SLATE_HI.darkened(0.25), 12)
			if not touch_input:
				Gfx.text(p, Vector2(w / 2.0, 526), "Keys: 1-4 towers  ·  Q W E R T troops  ·  F fast  ·  Space pause",
					14, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER, 0)
		"settings":
			Gfx.text(p, Vector2(w / 2.0, 62), "Settings", 40, Gfx.TEXT, Gfx.title_font,
				HORIZONTAL_ALIGNMENT_CENTER, 8)
			Gfx.text(p, Vector2(48, Gfx.baseline(116, 19)), "Music", 19, Gfx.TEXT, null,
				HORIZONTAL_ALIGNMENT_LEFT, 0)
			Gfx.text(p, Vector2(48, Gfx.baseline(172, 19)), "Sounds", 19, Gfx.TEXT, null,
				HORIZONTAL_ALIGNMENT_LEFT, 0)
			for row in [[116, music_slider], [172, sfx_slider]]:
				Gfx.text(p, Vector2(432, Gfx.baseline(row[0], 16)), "%d%%" % roundi(row[1].value * 100.0),
					16, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_RIGHT, 0)
		"pause":
			Gfx.text(p, Vector2(w / 2.0, 82), "Paused", 54, Gfx.TEXT, Gfx.title_font,
				HORIZONTAL_ALIGNMENT_CENTER, 8)
			# Lifted to #B8C0CC for contrast; the clock is laid out from a
			# fixed "0:00"-wide slot per digit so it never jitters.
			var sub := "%s  ·  %s  ·  " % [Maps.LIST[map_index].name, difficulty]
			var clk := _clock()
			var dw := Gfx.width("0", 16)
			var cw := 0.0
			for ch in clk:
				cw += dw if ch != ":" else Gfx.width(":", 16)
			var x0 := (w - Gfx.width(sub, 16) - cw) / 2.0
			var sub_col := Color("b8c0cc")
			Gfx.text(p, Vector2(x0, 116), sub, 16, sub_col, null, HORIZONTAL_ALIGNMENT_LEFT, 0)
			var cx := x0 + Gfx.width(sub, 16)
			for ch in clk:
				var cwid := dw if ch != ":" else Gfx.width(":", 16)
				Gfx.text(p, Vector2(cx + cwid / 2.0, 116), ch, 16, sub_col, null, HORIZONTAL_ALIGNMENT_CENTER, 0)
				cx += cwid
		"over":
			_draw_over(p)


func _clock() -> String:
	return "%d:%02d" % [int(sim.time) / 60, int(sim.time) % 60]


func _draw_over(p: Control) -> void:
	var w := p.size.x
	# Ribbon banner centered on the panel's top edge, wider than the panel.
	# It drops in with a little overshoot.
	var t := clampf(over_time / 0.45, 0.0, 1.0)
	var drop := 1.0 + 2.70158 * pow(t - 1.0, 3) + 1.70158 * pow(t - 1.0, 2)
	var dy := -70.0 * (1.0 - drop)
	var col := Gfx.GOLD if over_win else Gfx.FOE
	var tail_col := Color("b8901f") if over_win else Color("a8323a")
	# On 4:3 the band and tails come in 30px, clear of the bases beside it.
	var inset := 30.0 if ui_size.x / ui_size.y < 1.5 else 0.0
	var band := Rect2(-30 + inset, -36 + dy, w + 60 - 2.0 * inset, 72)
	for k in [-1.0, 1.0]:
		var ex: float = band.position.x if k < 0 else band.end.x
		var y0 := band.position.y + 14.0
		var y1 := band.end.y + 12.0
		var tail := PackedVector2Array([Vector2(ex - 10.0 * k, y0), Vector2(ex + 40.0 * k, y0),
			Vector2(ex + 26.0 * k, (y0 + y1) / 2.0), Vector2(ex + 40.0 * k, y1), Vector2(ex - 10.0 * k, y1)])
		p.draw_colored_polygon(tail, tail_col)
		# Fold: where the tail tucks behind the band.
		p.draw_colored_polygon(PackedVector2Array([Vector2(ex, band.end.y), Vector2(ex, y1),
			Vector2(ex - 10.0 * k, band.end.y)]), tail_col.darkened(0.45))
	Gfx.panel(p, band, col.darkened(0.12), 6, Color(0, 0, 0, 0), 6)
	Gfx.rounded(p, Rect2(band.position.x, band.position.y + 4, band.size.x, 3), Color(1, 1, 1, 0.25), 1)
	Gfx.rounded(p, Rect2(band.position.x, band.end.y - 6, band.size.x, 6), col.darkened(0.3), 3)
	var title := "Victory!" if over_win else "Defeat"
	Gfx.text(p, Vector2(w / 2.0, Gfx.baseline(band.get_center().y - 2, 50, Gfx.title_font)), title, 50,
		Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 10)
	var who := ai.style.capitalize() if ai != null else ""
	Gfx.text(p, Vector2(w / 2.0, 72), "%s against the %s AI on %s" % [over_stats.get("time", ""),
		who, Maps.LIST[map_index].name], 17, Gfx.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER, 0)
	# Stats table. Rows count up one after another. Rows stay neutral; only
	# where more is plainly better (kills, gold earned) does the higher
	# number sit in a pill of its side's color.
	var col_you := 372.0
	var col_ai := 486.0
	var y := 94.0
	Gfx.rounded(p, Rect2(col_you - 44, y, 88, 30), Gfx.YOU.darkened(0.1), 8)
	Gfx.rounded(p, Rect2(col_ai - 44, y, 88, 30), Gfx.FOE.darkened(0.1), 8)
	Gfx.text(p, Vector2(col_you, Gfx.baseline(y + 15, 17)), "You", 17, Color.WHITE, null,
		HORIZONTAL_ALIGNMENT_CENTER, 3)
	Gfx.text(p, Vector2(col_ai, Gfx.baseline(y + 15, 17)), "AI", 17, Color.WHITE, null,
		HORIZONTAL_ALIGNMENT_CENTER, 3)
	y += 40.0
	var i := 0
	for row in over_stats.get("rows", []):
		var k := clampf((over_time - 0.4 - i * 0.25) / 0.6, 0.0, 1.0)
		k = 1.0 - pow(1.0 - k, 3.0)
		var rr := Rect2(56, y, w - 112, 38)
		var a: int = row[1]
		var b: int = row[2]
		var won := a > b
		var lost := b > a
		if i % 2 == 0:
			Gfx.rounded(p, rr, Gfx.SLATE_HI, 8)
		var cy := rr.get_center().y
		# The higher number sits in a pill of its side's color, the same
		# shape for you and the AI (#D9454A), white text in both.
		var ai_col := Color.WHITE
		if (won or lost) and k >= 1.0 and row[0] in ["Kills", "Gold earned"]:
			var pc := col_you if won else col_ai
			var pr := Rect2(pc - 40, cy - 14, 80, 28)
			Gfx.rounded(p, pr, Color(Gfx.YOU.darkened(0.15), 0.85) if won else Color(Color("d9454a"), 0.85), 14)
		Gfx.text(p, Vector2(76, Gfx.baseline(cy, 18)), row[0], 18, Gfx.TEXT, null,
			HORIZONTAL_ALIGNMENT_LEFT, 0)
		Gfx.text(p, Vector2(col_you, Gfx.baseline(cy, 24, Gfx.title_font)), str(roundi(a * k)), 24,
			Color.WHITE, Gfx.title_font, HORIZONTAL_ALIGNMENT_CENTER, 3)
		Gfx.text(p, Vector2(col_ai, Gfx.baseline(cy, 24, Gfx.title_font)), str(roundi(b * k)), 24,
			ai_col, Gfx.title_font,
			HORIZONTAL_ALIGNMENT_CENTER, 3)
		y += 42.0
		i += 1


func _refresh_ui() -> void:
	if sim == null:
		return
	hud.queue_redraw()
	# Under a modal the tray fades back, so it doesn't look tappable; under
	# a result screen almost all the way.
	var tray_mod := Color.WHITE if screen == "" else Color(0.6, 0.62, 0.66, 0.7)
	if screen == "over":
		tray_mod.a = 0.35
	for b in tower_buttons.values() + troop_buttons.values() + [btn_speed, btn_pause]:
		b.modulate = tray_mod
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
	# and stay clear of the top chips and the bottom tray. Never cover our
	# own base, and try not to cover a lane gate or other towers: each spot
	# (above or below, centered, nudged up to 60px or slid to one end) is
	# scored and the cheapest wins.
	var size := tower_panel.size
	var at := _to_ui(t.pos)
	var reach := 30.0 / ui_k
	var base := _to_ui(me.base_pos())
	var base_r := 60.0 / ui_k
	var gates := []
	for s in sim.sides:
		gates.append(_to_ui(s.spawn_pos()))
	var others := []
	for s in sim.sides:
		for o in s.towers:
			if o != t:
				others.append(_to_ui(o.pos))
	var best := Vector2.ZERO
	var best_below := false
	var best_cost := INF
	for below_try in [false, true]:
		for slide in [0.0, -60.0, 60.0, -1.0, 1.0]:
			var q: Vector2 = at + Vector2(-size.x / 2.0, -size.y - reach)
			if below_try:
				q.y = at.y + reach
			var shift := 0.0
			if absf(slide) == 1.0:
				# Pointer near one end, the panel reaching to that side.
				q.x = at.x - 28.0 if slide > 0.0 else at.x - size.x + 28.0
				shift = 0.6
			else:
				q.x += slide
				shift = absf(slide) / 120.0
			q.x = clampf(q.x, 8, ui_size.x - size.x - 8)
			var off: float = 0.0 if q.y >= 54 and q.y <= _tray_top() - 8 - size.y else 1.0
			q.y = clampf(q.y, 54, _tray_top() - 8 - size.y)
			var rect := Rect2(q, size)
			var cover := 0.0
			var cp := Vector2(clampf(base.x, rect.position.x, rect.end.x), clampf(base.y, rect.position.y, rect.end.y))
			if cp.distance_to(base) < base_r:
				cover = 1.0
			if rect.grow(4.0).has_point(at):
				off += 1.0
			var hidden := 0.0
			for g in gates:
				if rect.grow(56.0 / ui_k).has_point(g):
					hidden += 3.0
			for o in others:
				if rect.grow(12.0 / ui_k).has_point(o):
					hidden += 2.0
			var cost: float = cover * 10.0 + off * 5.0 + hidden + (1.0 if below_try else 0.0) + shift
			if cost < best_cost:
				best_cost = cost
				best = q
				best_below = below_try
	var p := best
	var below := best_below
	tower_panel.position = p
	var tip_x := clampf(at.x - p.x, 24, size.x - 24)
	tower_panel_tip = Vector2(tip_x, -12.0) if below else Vector2(tip_x, size.y + 12.0)
	tower_panel.queue_redraw()
	btn_upgrade.queue_redraw()
	btn_sell.queue_redraw()

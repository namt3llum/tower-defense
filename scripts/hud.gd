class_name Hud
extends CanvasLayer
## Everything drawn over the 3D world: status bars, build and send cards,
## the tower panel, messages, and the menu, settings, pause and result
## screens. It shows the game's state and calls back into Main; it holds no
## rules.

const CARD_H := 98.0
const TOP_H := 52.0
const COIN_FLIGHT := 0.45

var main  ## The Main node.
var root: Control
var play: Control       ## In-game layer.
var shade: Control      ## Behind the menu screens.
var pages := {}
var size := Vector2(1280, 720)  ## Interface space, in interface pixels.
var k := 1.0                    ## Interface scale over the canvas.
var tower_cards := {}
var troop_cards := {}
var btn_speed: Button
var btn_menu: Button
var btn_view: Button
var panel: Control      ## Upgrade panel.
var btn_upgrade: Button
var btn_sell: Button
var map_cards := []
var diff_buttons := {}
var gfx_buttons := {}
var music_slider: HSlider
var sfx_slider: HSlider
var clock := 0.0

var gold_shown := 0.0
var coins: Array = []    ## Coins flying from the drop dial to the gold counter.
var gains: Array = []    ## "+N" labels: {text, col, t, at}
var punch := {}          ## name -> seconds left of a pop animation.
var hurt := 0.0
var banner_t := 99.0
var banner := ["", ""]
var _gold_at := Vector2(100, 26)
var _income_at := Vector2(200, 26)


func setup(p_main) -> void:
	main = p_main
	Ui.load_fonts()
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	play = _layer(root, _draw_play)
	for type in Balance.TOWERS:
		var b := _button(play, _paint_tower.bind(type))
		b.toggle_mode = true
		b.pressed.connect(func(): main._on_tower_button(type))
		tower_cards[type] = b
	for type in Balance.TROOPS:
		var b := _button(play, _paint_troop.bind(type))
		b.pressed.connect(func(): main._on_troop_button(type))
		troop_cards[type] = b
	btn_speed = _button(play, _paint_util.bind("speed"))
	btn_speed.pressed.connect(func(): main._on_speed())
	btn_menu = _button(play, _paint_util.bind("menu"))
	btn_menu.pressed.connect(func(): main._on_pause())
	btn_view = _button(play, _paint_util.bind("view"))
	btn_view.pressed.connect(func(): main.view.reset_view())
	_build_panel()
	shade = _layer(root, _draw_shade)
	_build_menu()
	_build_settings()
	_build_pause()
	_build_over()


func _theme() -> Theme:
	var t := Theme.new()
	var none := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		t.set_stylebox(s, "Button", none)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var done: StyleBoxFlat = track.duplicate()
	done.bg_color = Ui.YOU
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", done)
	t.set_stylebox("grabber_area_highlight", "HSlider", done)
	var img := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	for y in 28:
		for x in 28:
			var d := Vector2(x - 13.5, y - 13.5).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf(12.5 - d, 0.0, 1.0)))
	var knob := ImageTexture.create_from_image(img)
	for s in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(s, "HSlider", knob)
	return t


func _layer(parent: Control, draw: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(draw)
	parent.add_child(c)
	return c


func _button(parent: Control, paint: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.draw.connect(func(): paint.call(b))
	parent.add_child(b)
	return b


static func _hot(b: Button) -> bool:
	return b.is_hovered() and not b.disabled


# --- Layout -----------------------------------------------------------------------

func layout(vp: Vector2, phys: float) -> void:
	# Interface pixels are never smaller than real ones, so text stays legible.
	k = maxf(1.0, 1.0 / maxf(phys, 0.01)) if phys < 1.0 else 1.0
	k = minf(k, vp.x / 960.0)
	size = vp / k
	root.scale = Vector2(k, k)
	for c in [root, play, shade]:
		c.size = size
	var y := size.y - CARD_H - 10.0
	var util := 62.0
	var margin := 12.0
	var gap := 6.0
	var group := 18.0
	var room := size.x - margin * 2.0 - util - group * 2.0 - gap * 7.0
	var w := clampf(room / 9.0, 78.0, 122.0)
	var x := margin
	for b in tower_cards.values():
		_place(b, Rect2(x, y, w, CARD_H))
		x += w + gap
	# Wide screens: send cards sit in the middle of what is left.
	var troops_w := w * 5.0 + gap * 4.0
	var left := x - gap + group
	var right := size.x - margin - util - group - troops_w
	x = maxf(left, lerpf(left, right, 0.5) if right > left else left)
	for b in troop_cards.values():
		_place(b, Rect2(x, y, w, CARD_H))
		x += w + gap
	_place(btn_speed, Rect2(size.x - margin - util, y, util, CARD_H / 2.0 - 3.0))
	_place(btn_menu, Rect2(size.x - margin - util, y + CARD_H / 2.0 + 3.0, util, CARD_H / 2.0 - 3.0))
	_place(btn_view, Rect2(size.x - margin - util, y - 58.0, util, 46.0))
	_layout_pages()


func _place(b: Control, r: Rect2) -> void:
	b.position = r.position
	b.size = r.size


## Share of the screen (0..1) between the top bar and the cards.
func field_area() -> Rect2:
	var top := (TOP_H + 4.0) / size.y
	var bottom := (CARD_H + 22.0) / size.y
	return Rect2(0.004, top, 0.992, 1.0 - top - bottom)


func show_screen(name: String) -> void:
	play.visible = not (name == "menu" or (name == "settings" and main.settings_back == "menu"))
	shade.visible = name != ""
	shade.modulate.a = 1.0
	for p in pages:
		pages[p].visible = p == name and (p != "over" or main.over_time > 0.0)
	refresh()


# --- Every frame --------------------------------------------------------------------

func update(delta: float) -> void:
	clock += delta
	banner_t += delta
	hurt = maxf(0.0, hurt - delta)
	if main.screen == "over":  # Let the headquarters blow up first.
		pages.over.visible = main.over_time > 0.0
		shade.modulate.a = clampf(main.over_time * 3.0, 0.0, 1.0)
	for p in punch.keys():
		punch[p] = maxf(0.0, punch[p] - delta)
	var gold: float = main.me.gold
	gold_shown = gold if gold < gold_shown or main.screen == "menu" \
		else move_toward(gold_shown, gold, maxf((gold - gold_shown) * delta * 7.0, 20.0 * delta))
	for c in coins:
		var before: float = c.t
		c.t += delta
		if before < c.delay + COIN_FLIGHT and c.t >= c.delay + COIN_FLIGHT:
			punch["gold"] = 0.2
	coins = coins.filter(func(c): return c.t < c.delay + COIN_FLIGHT)
	for g in gains:
		g.t += delta
	gains = gains.filter(func(g): return g.t < 1.2)
	refresh()


func refresh() -> void:
	if main.sim == null:
		return
	var afford: int = main.me.gold
	for type in tower_cards:
		var b: Button = tower_cards[type]
		b.set_pressed_no_signal(main.build_type == type and main.selected_tower == null)
		b.queue_redraw()
	for type in troop_cards:
		troop_cards[type].disabled = main.paused
		troop_cards[type].queue_redraw()
	btn_view.visible = main.view.zoom > 1.02
	for b in [btn_speed, btn_menu, btn_view]:
		b.queue_redraw()
	_refresh_panel(afford)
	play.queue_redraw()
	shade.queue_redraw()
	for p in pages.values():
		if p.visible:
			p.queue_redraw()
			for c in p.get_children():
				c.queue_redraw()


## A payout: coins fly from the dial to the gold counter.
func on_drop(amount: int) -> void:
	punch["dial"] = 0.3
	coins = coins.filter(func(c): return c.t > c.delay)
	for i in 5:
		coins.append({"t": 0.0, "delay": i * 0.05})
	gain("gold", "+%d" % amount, Ui.GOLD)


## One label per counter: a new one replaces the last.
func gain(where: String, text: String, col: Color) -> void:
	gains = gains.filter(func(g): return g.where != where)
	gains.append({"where": where, "text": text, "col": col, "t": 0.0})


func show_wave(index: int) -> void:
	var names := []
	for g in Balance.wave(index):
		names.append("%d %s" % [g[1], main.PLURAL[g[0]]] if g[1] > 1 else Balance.MONSTERS[g[0]].name)
	banner = ["Wave %d" % (index + 1), "  +  ".join(names)]
	banner_t = 0.0


func clear() -> void:
	coins.clear()
	gains.clear()
	banner_t = 99.0
	hurt = 0.0


static func pop(left: float, total: float) -> float:
	return sin(clampf(left / total, 0.0, 1.0) * PI)


# --- In-game drawing ------------------------------------------------------------------

func _draw_play() -> void:
	if main.sim == null:
		return
	var c := play
	if hurt > 0.0:
		var a := clampf(hurt / 0.5, 0.0, 1.0) * 0.5
		var red := Color(0.9, 0.08, 0.04, a)
		var off := Color(0.9, 0.08, 0.04, 0.0)
		var d := 90.0
		c.draw_polygon([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x - d, d), Vector2(d, d)], [red, red, off, off])
		c.draw_polygon([Vector2(0, size.y), size, size - Vector2(d, d), Vector2(d, size.y - d)], [red, red, off, off])
		c.draw_polygon([Vector2.ZERO, Vector2(d, d), Vector2(d, size.y - d), Vector2(0, size.y)], [red, off, off, red])
		c.draw_polygon([Vector2(size.x, 0), Vector2(size.x - d, d), size - Vector2(d, d), size], [red, off, off, red])
	# Soft dark falloff so the bars sit on something.
	var dark := Color(0.01, 0.02, 0.035, 0.72)
	var clear_c := Color(0.01, 0.02, 0.035, 0.0)
	c.draw_polygon([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, 78), Vector2(0, 78)], [dark, dark, clear_c, clear_c])
	var by := size.y - CARD_H - 70.0
	c.draw_polygon([Vector2(0, by), Vector2(size.x, by), size, Vector2(0, size.y)], [clear_c, clear_c, dark, dark])
	_draw_side(main.me, false)
	_draw_side(main.foe, true)
	if main.sim.winner < 0:
		_draw_middle()
	_draw_group_label(tower_cards.values(), "Build")
	_draw_group_label(troop_cards.values(), "Send to attack")
	if main.screen != "":
		return
	_draw_coins()
	_draw_banner()
	_draw_message()


func _draw_group_label(cards: Array, text: String) -> void:
	var b: Button = cards[0]
	var at := b.position + Vector2(2, -9)
	Ui.label(play, at + Vector2(1, 1.5), text, 13, Color(Ui.INK, 0.8))
	Ui.label(play, at, text, 13, Color(Ui.TEXT, 0.9))


## One side's name, lives, income and (yours only) gold.
func _draw_side(s: Side, right: bool) -> void:
	var c := play
	var team := Ui.FOE if right else Ui.YOU
	var y := 8.0
	var h := 40.0
	var cy := y + h / 2.0
	var ours := not right
	var narrow := size.x < 1150.0
	var life_w := 92.0
	var inc_w := 74.0
	var gold_w := 112.0
	var name: String = "You" if ours else (main.ai.style.capitalize() + ("" if narrow else " AI"))
	var name_w := Ui.width(name, 17) + 30.0
	var w := name_w + life_w + inc_w + (gold_w if ours else 0.0)
	var x := size.x - 10.0 - w if right else 10.0
	Ui.panel(c, Rect2(x, y, w, h), team, 10.0, right)
	# Laid out outside-in, mirrored for the opponent.
	var order := ["name", "life", "gold", "income"] if ours else ["income", "life", "name"]
	for part in order:
		match part:
			"name":
				var r := Rect2(x, y, name_w, h)
				var pts := Ui.shape(r, 10.0, right)
				if ours:
					pts = PackedVector2Array([Vector2(x + 10, y), Vector2(r.end.x, y), Vector2(r.end.x - 10, r.end.y), Vector2(x, r.end.y), Vector2(x, y + 10)])
				else:
					pts = PackedVector2Array([Vector2(x + 10, y), Vector2(r.end.x - 10, y), Vector2(r.end.x, y + 10), r.end, Vector2(x, r.end.y)])
				Ui.fill(c, pts, team.darkened(0.25), team.darkened(0.5))
				Ui.text(c, Vector2(r.get_center().x, Ui.base(cy, 17)), name, 17, Color.WHITE, Ui.bold, HORIZONTAL_ALIGNMENT_CENTER)
				x += name_w
			"life":
				var p := pop(punch.get("life" if ours else "foe_life", 0.0), 0.5)
				var low: bool = s.lives <= 6
				Ui.shield(c, Vector2(x + 24, cy - 1), 11.0 * (1.0 + 0.25 * p), Ui.BAD if low else team)
				Ui.text(c, Vector2(x + 41, Ui.base(cy - 3, 24)), str(s.lives), 24, Ui.BAD if low or p > 0.0 else Ui.TEXT, Ui.heavy)
				Ui.bar(c, Rect2(x + 41, cy + 11, 36, 3), float(s.lives) / Balance.START_LIVES, Ui.BAD if low else team)
				x += life_w
			"gold":
				var p := pop(punch.get("gold", 0.0), 0.2)
				Ui.coin(c, Vector2(x + 18, cy), 12.0 * (1.0 + 0.2 * p))
				_gold_at = Vector2(x + 18, cy)
				Ui.text(c, Vector2(x + 37, Ui.base(cy, 28)), str(roundi(gold_shown)), 28, Ui.GOLD, Ui.heavy)
				x += gold_w
			"income":
				var p := pop(punch.get("income", 0.0), 0.35) if ours else 0.0
				var tx := x + (2.0 if ours else 14.0)
				_income_at = Vector2(tx + 20, cy) if ours else _income_at
				Ui.text(c, Vector2(tx, Ui.base(cy - 6, 18)), "+%d" % s.income, 18 + int(3 * p), Ui.GO, Ui.bold)
				Ui.text(c, Vector2(tx, Ui.base(cy + 10, 12)), "per drop", 12, Ui.MUTED, Ui.regular)
				x += inc_w


## Gold drop dial and the next wave.
func _draw_middle() -> void:
	var c := play
	var sim: Sim = main.sim
	var groups: Array = sim.next_wave() if size.x >= 1100.0 else []
	var w := 60.0 + 104.0 + groups.size() * 54.0
	var x := maxf(size.x / 2.0 - w / 2.0, 0.0)
	var r := Rect2(x, 8, w, 48)
	var soon := sim.wave_timer < 5.0
	var beat := 0.5 + 0.5 * sin(clock * 9.0) if soon else 0.0
	Ui.panel(c, r, Color(Ui.WILD, 0.7 + 0.3 * beat), 10.0)
	var cy := r.get_center().y - 1.0
	var d := pop(punch.get("dial", 0.0), 0.3)
	var dial := Vector2(x + 32, cy)
	Ui.arc(c, dial, 18.0 + 2.0 * d, 1.0 - sim.drop_timer / Balance.DROP_INTERVAL, Ui.GOLD, 4.0)
	Ui.text(c, Vector2(dial.x, Ui.base(dial.y, 19)), str(int(ceilf(sim.drop_timer))), 19, Ui.GOLD, Ui.heavy, HORIZONTAL_ALIGNMENT_CENTER)
	c.draw_line(Vector2(x + 62, r.position.y + 9), Vector2(x + 62, r.end.y - 11), Ui.LINE, 1.0)
	Ui.text(c, Vector2(x + 74, Ui.base(cy - 9, 17)), "Wave %d" % (sim.wave_index + 1), 17, Color.WHITE.lerp(Ui.WILD, beat), Ui.bold)
	Ui.text(c, Vector2(x + 74, Ui.base(cy + 10, 14)), "in %d s" % int(ceilf(sim.wave_timer)), 14, Ui.WILD.lightened(0.2), Ui.regular)
	var ix := x + 148.0
	for g in groups:
		Ui.picture(c, Ui.icon(g[0]), Rect2(ix, r.position.y + 2, 42, 42))
		Ui.text(c, Vector2(ix + 46, r.end.y - 9), "%d" % g[1], 15, Color.WHITE, Ui.heavy, HORIZONTAL_ALIGNMENT_RIGHT, true)
		ix += 54.0


func _draw_coins() -> void:
	var from := Vector2(size.x / 2.0 - 90.0, 30)
	for cn in coins:
		var u: float = (cn.t - cn.delay) / COIN_FLIGHT
		if u <= 0.0:
			continue
		var e := u * u * (3.0 - 2.0 * u)
		var p := from.lerp(_gold_at, e) + Vector2(0, sin(u * PI) * 34.0)
		Ui.coin(play, p, lerpf(10.0, 8.0, u), minf(1.0, (1.0 - u) * 5.0))
	for g in gains:
		var at := _gold_at + Vector2(20, 50) if g.where == "gold" else _income_at + Vector2(10, 50)
		var wait := 0.35 if g.where == "gold" else 0.0
		var t: float = g.t - wait
		if t < 0.0:
			continue
		var a := clampf((0.85 - t) * 4.0, 0.0, 1.0)
		if a > 0.0:
			Ui.text(play, at + Vector2(0, -8.0 * minf(1.0, t * 5.0) + 8.0), g.text, 22, Color(g.col, a), Ui.heavy, HORIZONTAL_ALIGNMENT_CENTER, true)


func _draw_banner() -> void:
	if banner_t > 2.4:
		return
	var inn := 1.0 - pow(1.0 - clampf(banner_t / 0.3, 0.0, 1.0), 3.0)
	var a := inn * clampf((2.4 - banner_t) * 3.0, 0.0, 1.0)
	var c := play
	var y := size.y * 0.25
	var w := maxf(420.0, Ui.width(banner[1], 20) + 200.0) * lerpf(0.6, 1.0, inn)
	var x := size.x / 2.0
	var m := Color(0.09, 0.05, 0.15, 0.86 * a)
	var o := Color(m, 0.0)
	for side in [-1.0, 1.0]:
		c.draw_polygon([Vector2(x, y - 42), Vector2(x + side * w / 2, y - 42), Vector2(x + side * w / 2, y + 42), Vector2(x, y + 42)], [m, o, o, m])
		for ly in [-42.0, 42.0]:
			c.draw_polygon([Vector2(x, y + ly - 1), Vector2(x + side * w / 2, y + ly - 1), Vector2(x + side * w / 2, y + ly + 1), Vector2(x, y + ly + 1)],
				[Color(Ui.WILD, a), Color(Ui.WILD, 0), Color(Ui.WILD, 0), Color(Ui.WILD, a)])
	Ui.text(c, Vector2(x, y + 4), banner[0], 40, Color(1, 1, 1, a), Ui.heavy, HORIZONTAL_ALIGNMENT_CENTER)
	Ui.text(c, Vector2(x, y + 30), banner[1], 19, Color(Ui.WILD.lightened(0.35), a), Ui.bold, HORIZONTAL_ALIGNMENT_CENTER)


## One line of help or feedback at a time, just above the cards.
func _draw_message() -> void:
	var msg := ""
	var a := 1.0
	var col := Ui.GOLD
	if main.toast_time > 0.0:
		msg = main.toast
		a = clampf(main.toast_time * 5.0, 0.0, 1.0)
		col = Ui.BAD if main.toast_bad else Ui.YOU
	else:
		a = main._hint_alpha()
		if a > 0.0:
			msg = main.HINTS[main.hint_step]
	if msg == "" or a <= 0.0:
		return
	var w := Ui.width(msg, 18) + 44.0
	var r := Rect2(size.x / 2.0 - w / 2.0, size.y - CARD_H - 80.0, w, 38)
	Ui.panel(play, r, Color(0, 0, 0, 0), 9.0, false, a)
	play.draw_rect(Rect2(r.position.x, r.position.y + 9, 4, r.size.y - 9), Color(col, a))
	Ui.text(play, Vector2(r.position.x + 24, Ui.base(r.get_center().y, 18)), msg, 18, Color(Ui.TEXT, a), Ui.bold)


# --- Cards ------------------------------------------------------------------------------

func _card(b: Button, type: String, cost: int, team: Color, on: bool, key: String) -> bool:
	var afford: bool = main.me.gold >= cost
	var lift := -5.0 if on else (-2.0 if _hot(b) else 0.0)
	if b.button_pressed and not b.toggle_mode:
		lift = 2.0
	var sq := pop(punch.get(type, 0.0), 0.25)
	b.draw_set_transform(Vector2(0, lift) + b.size * 0.05 * sq, 0.0, Vector2.ONE * (1.0 - 0.1 * sq))
	var r := Rect2(Vector2.ZERO, b.size)
	var pts := Ui.shape(r, 11.0)
	Ui.fill(b, Ui.shape(Rect2(0, 5, r.size.x, r.size.y), 11.0), Color(0, 0, 0, 0.3), Color(0, 0, 0, 0.45))
	var tint := team if afford else Color("55606e")
	Ui.fill(b, pts, Color(tint.darkened(0.42 if on else 0.62), 0.97), Color(0.035, 0.055, 0.09, 0.97))
	# Portrait, lit from below when picked.
	var side := minf(b.size.x - 4.0, 76.0)
	var pic := Rect2((b.size.x - side) / 2.0, -6.0, side, side)
	Ui.picture(b, Ui.icon(type), pic, Color.WHITE if afford else Color(0.55, 0.58, 0.64, 0.95))
	var foot := b.size.y - 38.0
	Ui.fill(b, PackedVector2Array([Vector2(0, foot - 10), Vector2(r.size.x, foot - 10), Vector2(r.size.x, foot + 12), Vector2(0, foot + 12)]),
		Color(0.035, 0.055, 0.09, 0.0), Color(0.035, 0.055, 0.09, 0.92))
	if not afford:
		Ui.bar(b, Rect2(0, b.size.y - 4, b.size.x - 11, 4), float(main.me.gold) / cost, Color(Ui.GOLD, 0.8))
	Ui.edge(b, pts, Color(team.lightened(0.35), 1.0) if on else (Color(team.lightened(0.2), 0.8) if _hot(b) and afford else Color(tint.lightened(0.1), 0.45)), 2.5 if on else 1.5)
	var spec: Dictionary = Balance.TOWERS[type] if Balance.TOWERS.has(type) else Balance.TROOPS[type]
	Ui.text(b, Vector2(b.size.x / 2.0, b.size.y - 25), spec.name, 16, Ui.TEXT if afford else Ui.MUTED, Ui.bold, HORIZONTAL_ALIGNMENT_CENTER)
	if not main.touch_input:
		Ui.text(b, Vector2(b.size.x - 7, 16), key, 12, Color(Ui.TEXT, 0.45), Ui.bold, HORIZONTAL_ALIGNMENT_RIGHT)
	return afford


func _price(b: Button, cost: int, afford: bool, extra := "") -> void:
	var w := 18.0 + Ui.width(str(cost), 18, Ui.heavy) + (9.0 + Ui.width(extra, 14) if extra != "" else 0.0)
	var x := (b.size.x - w) / 2.0
	var cy := b.size.y - 13.0
	Ui.coin(b, Vector2(x + 6, cy), 7.0, 1.0 if afford else 0.6)
	Ui.text(b, Vector2(x + 18, Ui.base(cy, 18)), str(cost), 18, Ui.GOLD if afford else Ui.BAD, Ui.heavy)
	if extra != "":
		Ui.text(b, Vector2(x + w, Ui.base(cy, 14)), extra, 14, Ui.GO if afford else Ui.MUTED, Ui.bold, HORIZONTAL_ALIGNMENT_RIGHT)


func _hint_ring(b: Button) -> void:
	if main._hint_target() == b and main._hint_alpha() > 0.0:
		var g := 0.5 + 0.5 * sin(clock * 6.0)
		Ui.edge(b, Ui.shape(Rect2(Vector2.ZERO, b.size).grow(3.0 + 3.0 * g), 12.0), Color(Ui.GOLD, main._hint_alpha()), 3.0)


func _paint_tower(b: Button, type: String) -> void:
	var cost: int = main.sim.tower_cost(main.me, type)
	var ok := _card(b, type, cost, Color("4a90c8"), b.button_pressed, str(Balance.TOWERS.keys().find(type) + 1))
	_price(b, cost, ok)
	_hint_ring(b)


func _paint_troop(b: Button, type: String) -> void:
	var spec: Dictionary = Balance.TROOPS[type]
	var ok := _card(b, type, spec.cost, Color("2f7fe0"), false, "QWERT"[Balance.TROOPS.keys().find(type)])
	_price(b, spec.cost, ok, "+%d" % spec.income)
	if spec.count > 1:
		Ui.text(b, Vector2(8, 17), "×%d" % spec.count, 14, Ui.TEXT, Ui.bold)
	_hint_ring(b)


func _paint_util(b: Button, kind: String) -> void:
	var on: bool = kind == "speed" and main.speed > 1
	var pts := Ui.shape(Rect2(Vector2.ZERO, b.size), 9.0)
	Ui.fill(b, pts, Ui.YOU.darkened(0.35) if on else (Color("22344c") if _hot(b) else Ui.GLASS_TOP), Ui.YOU.darkened(0.6) if on else Ui.GLASS_BOT)
	Ui.edge(b, pts, Ui.YOU.lightened(0.3) if on else Ui.LINE)
	var c := b.size / 2.0
	var col := Color.WHITE if on or _hot(b) else Color("c6d4e4")
	match kind:
		"speed":
			for i in 2:
				var x := c.x - 13.0 + i * 13.0
				b.draw_colored_polygon(PackedVector2Array([Vector2(x, c.y - 9), Vector2(x + 13, c.y), Vector2(x, c.y + 9)]), col)
		"menu":
			for i in 2:
				b.draw_rect(Rect2(c.x - 9 + i * 12, c.y - 9, 6, 18), col)
		"view":
			for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p: Vector2 = c + s * Vector2(13, 10)
				b.draw_line(p, p - Vector2(s.x * 7, 0), col, 2.5)
				b.draw_line(p, p - Vector2(0, s.y * 7), col, 2.5)


# --- Upgrade panel --------------------------------------------------------------------

func _build_panel() -> void:
	panel = Control.new()
	panel.size = Vector2(316, 196)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.draw.connect(_draw_panel)
	play.add_child(panel)
	btn_upgrade = _button(panel, _paint_upgrade)
	btn_upgrade.pressed.connect(func(): main._on_upgrade())
	_place(btn_upgrade, Rect2(12, 132, 180, 52))
	btn_sell = _button(panel, _paint_sell)
	btn_sell.pressed.connect(func(): main._on_sell())
	_place(btn_sell, Rect2(200, 132, 104, 52))
	var x := _button(panel, func(b: Button):
		var c := b.size / 2.0
		var col := Color.WHITE if _hot(b) else Ui.MUTED
		b.draw_line(c - Vector2(7, 7), c + Vector2(7, 7), col, 2.5, true)
		b.draw_line(c + Vector2(-7, 7), c + Vector2(7, -7), col, 2.5, true))
	x.pressed.connect(func(): main.selected_tower = null)
	_place(x, Rect2(272, 0, 44, 44))


func _refresh_panel(_gold: int) -> void:
	var t = main.selected_tower
	panel.visible = t != null and main.screen == ""
	if not panel.visible:
		return
	# Beside the tower, inside the field area.
	var at: Vector2 = main.view.on_screen(t.pos, 1.5) / k
	var p := at + Vector2(52, -panel.size.y / 2.0)
	if p.x + panel.size.x > size.x - 10.0:
		p.x = at.x - 52.0 - panel.size.x
	p.y = clampf(p.y, TOP_H + 14.0, size.y - CARD_H - 40.0 - panel.size.y)
	panel.position = p.floor()
	panel.queue_redraw()
	btn_upgrade.queue_redraw()
	btn_sell.queue_redraw()


func _draw_panel() -> void:
	var t = main.selected_tower
	if t == null:
		return
	var c := panel
	Ui.panel(c, Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, 0), 14.0)
	Ui.picture(c, Ui.icon(t.type if t.level == 1 else "%s_%d" % [t.type, t.level]), Rect2(4, 0, 78, 78))
	var spec: Dictionary = Balance.TOWERS[t.type]
	Ui.text(c, Vector2(88, 34), spec.name, 26, Ui.TEXT, Ui.heavy)
	for i in Balance.MAX_LEVEL:
		var r := Rect2(90 + i * 24, 44, 20, 5)
		c.draw_rect(r, Ui.GOLD if i < t.level else Color(1, 1, 1, 0.14))
	Ui.text(c, Vector2(90, 68), spec.blurb[0].to_upper() + spec.blurb.substr(1), 14, Ui.MUTED, Ui.regular)
	var now := Balance.tower_stats(t.type, t.level)
	var maxed: bool = t.level >= Balance.MAX_LEVEL
	var top := Balance.tower_stats(t.type, Balance.MAX_LEVEL)
	var next := now if maxed else Balance.tower_stats(t.type, t.level + 1)
	var i := 0
	for s in ["damage", "range"]:
		var y := 92.0 + i * 22.0
		Ui.text(c, Vector2(16, y), s.capitalize(), 14, Ui.MUTED, Ui.regular)
		var br := Rect2(78, y - 8, 138, 6)
		Ui.bar(c, br, next[s] / top[s], Color(Ui.GO, 0.55))
		c.draw_rect(Rect2(br.position, Vector2(br.size.x * now[s] / top[s], br.size.y)), Ui.YOU)
		Ui.text(c, Vector2(226, y), str(roundi(now[s])), 16, Ui.TEXT, Ui.bold)
		if not maxed:
			Ui.text(c, Vector2(304, y), "+%d" % (roundi(next[s]) - roundi(now[s])), 16, Ui.GO, Ui.bold, HORIZONTAL_ALIGNMENT_RIGHT)
		i += 1


func _paint_upgrade(b: Button) -> void:
	var t = main.selected_tower
	if t == null:
		return
	var cost: int = main.sim.upgrade_cost(t)
	var ok: bool = cost >= 0 and main.me.gold >= cost
	_solid(b, Color("1f9d63") if ok else Color("36414e"), ok)
	if cost < 0:
		Ui.text(b, Vector2(b.size.x / 2.0, Ui.base(b.size.y / 2.0, 18)), "Fully upgraded", 18, Ui.MUTED, Ui.bold, HORIZONTAL_ALIGNMENT_CENTER)
		return
	Ui.text(b, Vector2(14, Ui.base(b.size.y / 2.0, 19)), "Upgrade", 19, Color.WHITE if ok else Ui.MUTED, Ui.bold)
	var w := Ui.width(str(cost), 20, Ui.heavy)
	Ui.coin(b, Vector2(b.size.x - 24 - w, b.size.y / 2.0), 8.0, 1.0 if ok else 0.6)
	Ui.text(b, Vector2(b.size.x - 12, Ui.base(b.size.y / 2.0, 20)), str(cost), 20, Color.WHITE if ok else Ui.BAD, Ui.heavy, HORIZONTAL_ALIGNMENT_RIGHT)


func _paint_sell(b: Button) -> void:
	var t = main.selected_tower
	if t == null:
		return
	_solid(b, Color("5c2f36"), true)
	Ui.text(b, Vector2(12, Ui.base(b.size.y / 2.0, 17)), "Sell", 17, Color("ffb9b2"), Ui.bold)
	Ui.text(b, Vector2(b.size.x - 10, Ui.base(b.size.y / 2.0, 18)), "+%d" % main.sim.sell_value(t), 18, Ui.GOLD, Ui.heavy, HORIZONTAL_ALIGNMENT_RIGHT)


## A filled action button.
func _solid(b: Button, col: Color, live := true) -> void:
	var c := col.lightened(0.12) if _hot(b) and live else col
	if b.button_pressed and not b.toggle_mode:
		c = col.darkened(0.15)
	var pts := Ui.shape(Rect2(Vector2.ZERO, b.size), 9.0)
	Ui.fill(b, pts, c.lightened(0.06), c.darkened(0.22))
	Ui.edge(b, pts, Color(c.lightened(0.45), 0.6 if live else 0.25))


# --- Screens ------------------------------------------------------------------------------

func _page(name: String, draw: Callable) -> Control:
	var p := Control.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE if name == "menu" else Control.MOUSE_FILTER_STOP
	p.draw.connect(draw.bind(p))
	p.visible = false
	root.add_child(p)
	pages[name] = p
	return p


func _text_button(parent: Control, text: String, col: Color, pressed: Callable, fs := 22) -> Button:
	var b := _button(parent, func(b: Button):
		_solid(b, col)
		Ui.text(b, Vector2(b.size.x / 2.0, Ui.base(b.size.y / 2.0, fs)), text, fs, Color.WHITE, Ui.heavy, HORIZONTAL_ALIGNMENT_CENTER))
	b.pressed.connect(pressed)
	return b


var _menu_play: Button
var _menu_settings: Button


func _build_menu() -> void:
	var p := _page("menu", _draw_menu)
	for i in Maps.LIST.size():
		var b := _button(p, _paint_map.bind(i))
		b.pressed.connect(func(): main._on_map_button(i))
		map_cards.append(b)
	for d in main.DIFFICULTIES:
		var b := _button(p, _paint_choice.bind(d, func(): return main.difficulty == d))
		b.pressed.connect(func(): main._on_difficulty(d))
		diff_buttons[d] = b
	_menu_play = _text_button(p, "Play", Color("1c74d9"), func(): main._new_game(main.difficulty), 30)
	_menu_settings = _text_button(p, "Settings", Color("2a3b52"), func(): main._on_settings("menu"), 18)


func _build_settings() -> void:
	var p := _page("settings", _draw_settings)
	p.size = Vector2(520, 400)
	music_slider = _slider(p, 104, main.music_volume, main._on_music_volume)
	sfx_slider = _slider(p, 158, main.sfx_volume, main._on_sfx_volume)
	var i := 0
	for q in ["High", "Fast"]:
		var b := _button(p, _paint_choice.bind(q, func(): return main.high == (q == "High")))
		b.pressed.connect(func(): main._on_graphics(q == "High"))
		_place(b, Rect2(190 + i * 148, 204, 142, 46))
		gfx_buttons[q] = b
		i += 1
	var h := _text_button(p, "Show the first-game tips again", Color("2a3b52"), func(): main._on_hints_again(), 17)
	_place(h, Rect2(32, 268, 456, 46))
	var d := _text_button(p, "Done", Color("1c74d9"), func(): main._show_screen(main.settings_back))
	_place(d, Rect2(32, 330, 456, 50))


func _slider(p: Control, y: float, value: float, changed: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	p.add_child(s)
	_place(s, Rect2(190, y - 20, 238, 40))
	s.value_changed.connect(changed)
	return s


func _build_pause() -> void:
	var p := _page("pause", _draw_pause)
	p.size = Vector2(400, 372)
	var rows := [["Resume", Color("1c74d9"), func(): main._on_pause()], ["Restart", Color("2a3b52"), func(): main._new_game(main.difficulty)],
		["Settings", Color("2a3b52"), func(): main._on_settings("pause")], ["Quit to menu", Color("5c2f36"), func(): main._on_quit_to_menu()]]
	for i in rows.size():
		_place(_text_button(p, rows[i][0], rows[i][1], rows[i][2]), Rect2(32, 112 + i * 60, 336, 52))


func _build_over() -> void:
	var p := _page("over", _draw_over)
	p.size = Vector2(560, 420)
	_place(_text_button(p, "Play again", Color("1c74d9"), func(): main._new_game(main.difficulty)), Rect2(32, 348, 300, 54))
	_place(_text_button(p, "Menu", Color("2a3b52"), func(): main._on_quit_to_menu()), Rect2(344, 348, 184, 54))


func _layout_pages() -> void:
	for n in ["settings", "pause", "over"]:
		pages[n].position = ((size - pages[n].size) / 2.0).floor()
	var m: Control = pages.menu
	m.size = size
	var pad := clampf(size.x * 0.045, 24.0, 80.0)
	var gap := 12.0
	var w := minf((size.x - pad * 2.0 - gap * 4.0) / 5.0, 236.0)
	var h := w * 0.56 + 30.0
	var bottom := size.y - pad * 0.6
	for i in map_cards.size():
		_place(map_cards[i], Rect2(pad + i * (w + gap), bottom - h, w, h))
	var row := bottom - h - 44.0 - 60.0
	_place(_menu_play, Rect2(pad, row - 6, 220, 66))
	var x := pad + 244.0
	for b in diff_buttons.values():
		_place(b, Rect2(x, row + 8, 104, 46))
		x += 110.0
	_place(_menu_settings, Rect2(size.x - pad - 132.0, pad * 0.5, 132, 44))


func _draw_shade() -> void:
	var c := shade
	if main.screen == "menu" or (main.screen == "settings" and main.settings_back == "menu"):
		# Dark to the left and along the bottom; the battle plays on behind.
		var d := Color(0.012, 0.022, 0.04, 0.92)
		var o := Color(0.012, 0.022, 0.04, 0.0)
		c.draw_polygon([Vector2.ZERO, Vector2(size.x * 0.62, 0), Vector2(size.x * 0.62, size.y), Vector2(0, size.y)], [d, o, o, d])
		c.draw_polygon([Vector2(0, size.y * 0.35), Vector2(size.x, size.y * 0.35), size, Vector2(0, size.y)], [o, o, d, d])
	if main.screen != "menu":
		c.draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.022, 0.04, 0.55))


func _draw_menu(p: Control) -> void:
	var pad: float = map_cards[0].position.x
	var y: float = _menu_play.position.y
	# Short screens (phones on their side) have no room for the tagline.
	var roomy := y > 250.0
	var fs := int(clampf(size.x * 0.066, 56.0, 92.0))
	var ty := maxf(y - 116.0 - fs * 0.86, fs * 0.95 + 10.0)
	if not roomy:
		fs = int(clampf((y - 50.0) / 1.8, 28.0, 64.0))
		ty = fs * 0.9 + 8.0
	Ui.text(p, Vector2(pad - 3, ty), "TOWER", fs, Color.WHITE, Ui.heavy)
	Ui.text(p, Vector2(pad - 3, ty + fs * 0.86), "DEFENSE", fs, Ui.YOU.lightened(0.15), Ui.heavy)
	if roomy:
		Ui.text(p, Vector2(pad, ty + fs * 0.86 + 34), "Build towers to hold your line. Send troops to break theirs.", 20, Color("c3d2e2"), Ui.regular)
		Ui.text(p, Vector2(pad, ty + fs * 0.86 + 60), "Every troop you send also raises your income.", 20, Color("c3d2e2"), Ui.regular)
	Ui.label(p, Vector2(pad, map_cards[0].position.y - 12), "Battlefield")
	var d: Button = diff_buttons.values()[0]
	Ui.label(p, Vector2(d.position.x, d.position.y - 9), "Difficulty")


func _paint_map(b: Button, i: int) -> void:
	var on: bool = main.map_index == i
	var r := Rect2(Vector2.ZERO, b.size)
	var pts := Ui.shape(r, 12.0)
	var t := Ui.icon("map_%d" % i)
	var uv := PackedVector2Array()
	for p in pts:
		uv.append(Vector2(p.x / r.size.x, lerpf(0.08, 0.98, p.y / r.size.y)))
	var tint := Color.WHITE if on or _hot(b) else Color(0.62, 0.66, 0.72)
	b.draw_colored_polygon(pts, tint, uv, t)
	var f := b.size.y - 40.0
	Ui.fill(b, PackedVector2Array([Vector2(0, f - 16), Vector2(b.size.x, f - 16), Vector2(b.size.x, b.size.y - 12), Vector2(b.size.x - 12, b.size.y), Vector2(0, b.size.y)]),
		Color(0.02, 0.03, 0.05, 0.0), Color(0.02, 0.03, 0.05, 0.95))
	Ui.text(b, Vector2(12, b.size.y - 24), Maps.LIST[i].name, 18, Color.WHITE, Ui.bold)
	Ui.text(b, Vector2(12, b.size.y - 8), Biomes.DATA[Biomes.name_for(i)].title, 14, Color("b9c8d8"), Ui.regular)
	Ui.edge(b, pts, Ui.YOU.lightened(0.3) if on else Color(1, 1, 1, 0.45 if _hot(b) else 0.18), 3.0 if on else 1.5)


func _paint_choice(b: Button, text: String, chosen: Callable) -> void:
	var on: bool = chosen.call()
	var pts := Ui.shape(Rect2(Vector2.ZERO, b.size), 9.0)
	Ui.fill(b, pts, Color("1c5fae") if on else (Color("26384f") if _hot(b) else Color("162234")), Color("123f78") if on else Color("0f1927"))
	Ui.edge(b, pts, Ui.YOU.lightened(0.3) if on else Ui.LINE, 2.0 if on else 1.5)
	Ui.text(b, Vector2(b.size.x / 2.0, Ui.base(b.size.y / 2.0, 18)), text, 18, Color.WHITE if on else Color("b9c8d8"), Ui.bold, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_settings(p: Control) -> void:
	Ui.panel(p, Rect2(Vector2.ZERO, p.size), Color(0, 0, 0, 0), 20.0)
	Ui.text(p, Vector2(32, 60), "Settings", 34, Ui.TEXT, Ui.heavy)
	for row in [["Music", 104, music_slider], ["Sound", 158, sfx_slider]]:
		Ui.text(p, Vector2(32, Ui.base(row[1], 19)), row[0], 19, Ui.TEXT, Ui.bold)
		Ui.text(p, Vector2(488, Ui.base(row[1], 17)), "%d%%" % roundi(row[2].value * 100.0), 17, Ui.MUTED, Ui.bold, HORIZONTAL_ALIGNMENT_RIGHT)
	Ui.text(p, Vector2(32, Ui.base(227, 19)), "Graphics", 19, Ui.TEXT, Ui.bold)


func _draw_pause(p: Control) -> void:
	Ui.panel(p, Rect2(Vector2.ZERO, p.size), Color(0, 0, 0, 0), 20.0)
	Ui.text(p, Vector2(32, 60), "Paused", 34, Ui.TEXT, Ui.heavy)
	Ui.text(p, Vector2(32, 90), "%s, %s, %s" % [Maps.LIST[main.map_index].name, main.difficulty, main._clock()], 17, Ui.MUTED, Ui.regular)


func _draw_over(p: Control) -> void:
	var win: bool = main.over_win
	var col := Ui.GOLD if win else Ui.FOE
	var w := p.size.x
	Ui.panel(p, Rect2(Vector2.ZERO, p.size), Color(0, 0, 0, 0), 20.0)
	var glow := Color(col, 0.28)
	p.draw_polygon([Vector2(20, 1), Vector2(w - 1, 1), Vector2(w - 1, 96), Vector2(1, 96), Vector2(1, 20)],
		[glow, glow, Color(col, 0), Color(col, 0), Color(col, 0.2)])
	var t: float = main.over_time
	var z := 1.0 + 0.5 * pow(1.0 - clampf(t / 0.35, 0.0, 1.0), 3.0)
	p.draw_set_transform(Vector2(w / 2.0, 62), 0.0, Vector2(z, z))
	Ui.text(p, Vector2.ZERO, "VICTORY" if win else "DEFEAT", 54, col, Ui.heavy, HORIZONTAL_ALIGNMENT_CENTER)
	p.draw_set_transform(Vector2.ZERO)
	Ui.text(p, Vector2(w / 2.0, 92), "%s against the %s AI on %s" % [main.over_stats.time, main.ai.style.capitalize(), Maps.LIST[main.map_index].name],
		17, Ui.MUTED, Ui.regular, HORIZONTAL_ALIGNMENT_CENTER)
	Ui.label(p, Vector2(150, 128), "You", 14, Ui.YOU, HORIZONTAL_ALIGNMENT_RIGHT)
	Ui.label(p, Vector2(w - 150, 128), "Computer", 14, Ui.FOE)
	var i := 0
	for row in main.over_stats.rows:
		var u := clampf((t - 0.4 - i * 0.2) / 0.6, 0.0, 1.0)
		u = 1.0 - pow(1.0 - u, 3.0)
		var y := 158.0 + i * 46.0
		var most := maxf(1.0, maxf(row[1], row[2]))
		var half := 118.0
		Ui.text(p, Vector2(w / 2.0, y), row[0], 16, Ui.TEXT, Ui.bold, HORIZONTAL_ALIGNMENT_CENTER)
		Ui.text(p, Vector2(150, y + 6), str(roundi(row[1] * u)), 26, Color.WHITE, Ui.heavy, HORIZONTAL_ALIGNMENT_RIGHT)
		Ui.text(p, Vector2(w - 150, y + 6), str(roundi(row[2] * u)), 26, Color.WHITE, Ui.heavy)
		p.draw_rect(Rect2(w / 2.0 - half, y + 8, half * 2.0, 4), Color(1, 1, 1, 0.08))
		p.draw_rect(Rect2(w / 2.0 - half * u * row[1] / most, y + 8, half * u * row[1] / most - 1, 4), Ui.YOU)
		p.draw_rect(Rect2(w / 2.0 + 1, y + 8, half * u * row[2] / most - 1, 4), Ui.FOE)
		i += 1

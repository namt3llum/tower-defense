class_name Ui
## Drawing kit for the interface: palette, fonts, cut-corner glass panels
## and the few vector icons.

const INK := Color("060a11")
const GLASS_TOP := Color(0.075, 0.115, 0.175, 0.90)
const GLASS_BOT := Color(0.035, 0.055, 0.09, 0.93)
const LINE := Color(0.55, 0.75, 1.0, 0.22)
const TEXT := Color("eef4fb")
const MUTED := Color("93a5ba")
const YOU := Color("3fa0ff")
const FOE := Color("ff5a4d")
const WILD := Color("b98bff")
const GOLD := Color("ffc94d")
const GO := Color("5fe3a1")
const BAD := Color("ff6b5e")

static var regular: Font
static var bold: Font
static var heavy: Font
static var icons := {}


static func load_fonts() -> void:
	regular = _font(500)
	bold = _font(700)
	heavy = _font(800)


static func _font(weight: int) -> Font:
	var f := FontVariation.new()
	f.base_font = load("res://assets/fonts/SairaSemiCondensed-%d.woff2" % weight)
	f.opentype_features = {"tnum": 1}  # Even-width digits, so counters don't jitter.
	return f


## A pre-rendered portrait of a tower, troop or monster, or a map picture.
static func icon(name: String) -> Texture2D:
	if not icons.has(name):
		icons[name] = load("res://assets/ui/%s" % (name + (".jpg" if name.begins_with("map_") else ".png")))
	return icons[name]


static func width(s: String, size: int, font: Font = null) -> float:
	return (font if font != null else bold).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Baseline that centres capitals and digits of `size` on y.
static func base(y: float, size: int) -> float:
	return y + size * 0.355


static func text(ci: CanvasItem, at: Vector2, s: String, size: int, col := TEXT, font: Font = null,
		align := HORIZONTAL_ALIGNMENT_LEFT, shadow := false) -> void:
	var f := font if font != null else bold
	var x := at.x
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		var w := width(s, size, f)
		x -= w if align == HORIZONTAL_ALIGNMENT_RIGHT else w / 2.0
	if shadow:
		ci.draw_string_outline(f, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(INK, 0.7 * col.a))
	ci.draw_string(f, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Spaced-out small capitals for labels.
static func label(ci: CanvasItem, at: Vector2, s: String, size := 13, col := MUTED,
		align := HORIZONTAL_ALIGNMENT_LEFT, gap := 1.5) -> float:
	var up := s.to_upper()
	var w := -gap
	for ch in up:
		w += width(ch, size) + gap
	var x := at.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	for ch in up:
		ci.draw_string(bold, Vector2(x, at.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		x += width(ch, size) + gap
	return w


## Rectangle with its top-left and bottom-right corners cut (or mirrored).
static func shape(r: Rect2, cut: float, flip := false) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	if flip:
		return PackedVector2Array([a, Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), b,
			Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut)])
	return PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + cut)])


static func fill(ci: CanvasItem, pts: PackedVector2Array, top: Color, bottom: Color) -> void:
	var lo := INF
	var hi := -INF
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bottom, (p.y - lo) / maxf(1.0, hi - lo)))
	ci.draw_polygon(pts, cols)


static func edge(ci: CanvasItem, pts: PackedVector2Array, col: Color, w := 1.5) -> void:
	var p := pts.duplicate()
	p.append(pts[0])
	ci.draw_polyline(p, col, w, true)


static func panel(ci: CanvasItem, r: Rect2, accent := Color(0, 0, 0, 0), cut := 10.0, flip := false, alpha := 1.0) -> void:
	fill(ci, shape(Rect2(r.position + Vector2(0, 4), r.size), cut, flip), Color(0, 0, 0, 0.22 * alpha), Color(0, 0, 0, 0.32 * alpha))
	var pts := shape(r, cut, flip)
	fill(ci, pts, Color(GLASS_TOP, GLASS_TOP.a * alpha), Color(GLASS_BOT, GLASS_BOT.a * alpha))
	edge(ci, pts, Color(LINE, LINE.a * alpha))
	if accent.a > 0.0:
		var y := r.end.y - 1.5
		ci.draw_line(Vector2(r.position.x + (cut if flip else 0.0), y), Vector2(r.end.x - (0.0 if flip else cut), y),
			Color(accent, accent.a * alpha), 3.0, true)


static func bar(ci: CanvasItem, r: Rect2, frac: float, col: Color) -> void:
	ci.draw_rect(r, Color(0, 0, 0, 0.5))
	if frac > 0.0:
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)


static func coin(ci: CanvasItem, c: Vector2, r: float, a := 1.0) -> void:
	ci.draw_circle(c, r, Color(Color("a9741a"), a), true, -1.0, true)
	ci.draw_circle(c, r * 0.84, Color(GOLD, a), true, -1.0, true)
	var d := r * 0.42
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]),
		Color(Color("a9741a"), a))


## Lives: a shield.
static func shield(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array([Vector2(0, -1), Vector2(0.86, -0.66), Vector2(0.8, 0.2), Vector2(0.45, 0.68),
		Vector2(0, 1), Vector2(-0.45, 0.68), Vector2(-0.8, 0.2), Vector2(-0.86, -0.66)])
	var q := PackedVector2Array()
	var h := PackedVector2Array()
	for v in p:
		q.append(c + v * r)
		if v.x >= 0.0:
			h.append(c + v * r)
	ci.draw_colored_polygon(q, col)
	ci.draw_colored_polygon(h, col.darkened(0.25))
	edge(ci, q, col.lightened(0.3), 1.0)


static func arc(ci: CanvasItem, c: Vector2, r: float, frac: float, col: Color, w: float) -> void:
	ci.draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.09), w, true)
	if frac > 0.0:
		ci.draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * minf(frac, 0.9999), 48, col, w, true)


static func picture(ci: CanvasItem, t: Texture2D, r: Rect2, mod := Color.WHITE) -> void:
	ci.draw_texture_rect(t, r, false, mod)

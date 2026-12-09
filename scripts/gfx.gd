class_name Gfx
## Shared look: palette, fonts, panels and small vector icons (coin, heart,
## gear...) drawn with CanvasItem calls so they stay crisp at any size.
## Fonts are Lilita One (titles, big numbers) and Nunito (everything else),
## both SIL OFL 1.1; see CREDITS.md.

const SLATE := Color("1b2430")        ## Panels.
const SLATE_HI := Color("2b3646")     ## Raised areas inside panels.
const INK := Color("1b2430")          ## Text outline.
const TEXT := Color("e8ecf2")
const MUTED := Color("9aa6b8")
const GOLD := Color("ffd54a")
const GOLD_DARK := Color("b8860b")
const YOU := Color("3d8bff")
const FOE := Color("e5484d")
const GO := Color("3ccf6e")
const BAD := Color("ff5a5a")

static var title_font: Font
static var body_font: Font

static var _panel_cache := {}


static func load_fonts() -> void:
	if body_font != null:
		return
	title_font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	var nunito := FontVariation.new()
	nunito.base_font = load("res://assets/fonts/Nunito-Variable.ttf")
	var ts := TextServerManager.get_primary_interface()
	nunito.variation_opentype = {ts.name_to_tag("wght"): 850}
	body_font = nunito


# --- Text ----------------------------------------------------------------------

## Outlined text. `pos` is the left end of the baseline unless `align` is
## CENTER or RIGHT, then `pos.x` is the center or right edge.
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color,
		font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 5) -> void:
	if font == null:
		font = body_font
	var x := pos.x
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		x -= w if align == HORIZONTAL_ALIGNMENT_RIGHT else w / 2.0
	var p := Vector2(x, pos.y)
	if outline > 0:
		ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline,
			Color(INK, color.a * 0.95))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Baseline y that centers a line of text on `cy`.
static func baseline(cy: float, size: int, font: Font = null) -> float:
	if font == null:
		font = body_font
	return cy + (font.get_ascent(size) - font.get_descent(size)) / 2.0


static func width(s: String, size: int, font: Font = null) -> float:
	if font == null:
		font = body_font
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Largest size from `size` down to `min_size` at which `s` fits `max_w`.
static func fit_size(s: String, max_w: float, size: int, min_size: int, font: Font = null) -> int:
	while size > min_size and width(s, size, font) > max_w:
		size -= 1
	return size


# --- Panels --------------------------------------------------------------------

## A dark rounded panel with a lighter top bevel and a soft shadow. `edge`
## adds a colored strip along the bottom (team colors on HUD chips).
static func panel_box(color := SLATE, radius := 8, edge := Color(0, 0, 0, 0),
		shadow := 6, bevel := true) -> StyleBoxFlat:
	var key := "%s|%d|%s|%d|%s" % [color.to_html(), radius, edge.to_html(), shadow, bevel]
	if _panel_cache.has(key):
		return _panel_cache[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if bevel:
		sb.border_width_top = 1
		sb.border_color = color.lightened(0.18)
	if edge.a > 0.0:
		sb.border_width_bottom = 3
		sb.border_width_top = 0
		sb.border_color = edge
	if shadow > 0:
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, 3)
	_panel_cache[key] = sb
	return sb


static func panel(ci: CanvasItem, r: Rect2, color := SLATE, radius := 8,
		edge := Color(0, 0, 0, 0), shadow := 6) -> void:
	panel_box(color, radius, edge, shadow).draw(ci.get_canvas_item(), r)


static func rounded(ci: CanvasItem, r: Rect2, color: Color, radius := 6) -> void:
	panel_box(color, radius, Color(0, 0, 0, 0), 0, false).draw(ci.get_canvas_item(), r)


# --- Icons ---------------------------------------------------------------------

static func coin(ci: CanvasItem, c: Vector2, r: float, alpha := 1.0) -> void:
	ci.draw_circle(c + Vector2(0, r * 0.12), r, Color(GOLD_DARK.darkened(0.3), alpha))
	ci.draw_circle(c, r, Color(GOLD_DARK, alpha))
	ci.draw_circle(c, r * 0.8, Color(GOLD, alpha))
	ci.draw_circle(c + Vector2(-r * 0.12, -r * 0.12), r * 0.48, Color(GOLD.lightened(0.35), alpha))
	ci.draw_circle(c, r * 0.48, Color(GOLD, alpha))
	ci.draw_arc(c, r * 0.48, PI * 1.05, PI * 1.6, 8, Color(1, 1, 1, 0.55 * alpha),
		maxf(1.0, r * 0.12), true)


static func heart(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var pts := _heart_points(c, r * 1.18)
	ci.draw_colored_polygon(pts, INK)
	ci.draw_colored_polygon(_heart_points(c, r), color)
	ci.draw_circle(c + Vector2(-r * 0.42, -r * 0.3), r * 0.18, Color(1, 1, 1, 0.45))


static func _heart_points(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 32:
		var t := TAU * i / 32.0
		# Classic heart curve, scaled to fit a circle of radius r.
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))
		pts.append(c + Vector2(x, y + 2.0) * (r / 16.0))
	return pts


static func gear(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var teeth := 8
	for i in teeth * 4:
		var a := TAU * i / (teeth * 4.0) - PI / teeth / 2.0
		var rr := r if (i % 4) < 2 else r * 0.74
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	ci.draw_colored_polygon(pts, color)
	ci.draw_circle(c, r * 0.36, SLATE)


static func bars(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	for i in 3:
		var y := c.y + (i - 1) * r * 0.62
		ci.draw_line(Vector2(c.x - r * 0.8, y), Vector2(c.x + r * 0.8, y), color, r * 0.3, true)


static func play(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.6, -r),
		c + Vector2(r * 0.9, 0), c + Vector2(-r * 0.6, r)]), color)


static func fast(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	for dx in [-r * 0.55, r * 0.45]:
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(dx - r * 0.5, -r * 0.8),
			c + Vector2(dx + r * 0.55, 0), c + Vector2(dx - r * 0.5, r * 0.8)]), color)


static func chevron(ci: CanvasItem, c: Vector2, dir: Vector2, r: float, color: Color, w := 4.0) -> void:
	var side := dir.orthogonal()
	ci.draw_polyline(PackedVector2Array([c - dir * r * 0.5 + side * r, c + dir * r * 0.5,
		c - dir * r * 0.5 - side * r]), color, w, true)


## Down-pointing triangle, for popover pointers.
static func pointer(ci: CanvasItem, tip: Vector2, w: float, up: bool, color: Color) -> void:
	var dy := w * 0.7 * (1.0 if up else -1.0)
	ci.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-w / 2.0, dy),
		tip + Vector2(w / 2.0, dy)]), color)


## Level pips: `level` filled out of `max_level`.
static func pips(ci: CanvasItem, c: Vector2, level: int, max_level: int, r := 4.0, gap := 11.0) -> void:
	for i in max_level:
		var p := c + Vector2((i - (max_level - 1) / 2.0) * gap, 0)
		ci.draw_circle(p, r + 1.5, INK)
		ci.draw_circle(p, r, GOLD if i < level else Color(1, 1, 1, 0.18))

extends Node2D
## Placeholder main scene: draws a sample path and lets you tap to drop
## "towers" anywhere off the path, so we can confirm input and rendering
## work on web and Android before the real prototype.

const PATH_WIDTH := 48.0
const TOWER_RADIUS := 18.0

var path_points := PackedVector2Array([
	Vector2(0, 400), Vector2(350, 400), Vector2(350, 220),
	Vector2(800, 220), Vector2(800, 520), Vector2(1280, 520),
])
var towers: Array[Vector2] = []
var enemy_progress := 0.0


func _process(delta: float) -> void:
	enemy_progress = fmod(enemy_progress + delta * 180.0, _path_length())
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# Mouse clicks arrive as touches too (emulate_touch_from_mouse is on),
	# so one handler covers desktop, browser and phone.
	if not (event is InputEventScreenTouch and event.pressed):
		return
	var pos: Vector2 = get_canvas_transform().affine_inverse() * event.position
	if _distance_to_path(pos) > PATH_WIDTH / 2.0 + TOWER_RADIUS:
		towers.append(pos)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color("2d3a4a"))
	draw_polyline(path_points, Color("c8a165"), PATH_WIDTH)
	for t in towers:
		draw_circle(t, TOWER_RADIUS, Color("6fa8dc"))
	draw_circle(_point_along_path(enemy_progress), 12.0, Color("e06666"))


func _path_length() -> float:
	var total := 0.0
	for i in path_points.size() - 1:
		total += path_points[i].distance_to(path_points[i + 1])
	return total


func _point_along_path(dist: float) -> Vector2:
	for i in path_points.size() - 1:
		var seg := path_points[i].distance_to(path_points[i + 1])
		if dist <= seg:
			return path_points[i].lerp(path_points[i + 1], dist / seg)
		dist -= seg
	return path_points[-1]


func _distance_to_path(p: Vector2) -> float:
	var best := INF
	for i in path_points.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(p, path_points[i], path_points[i + 1])
		best = min(best, p.distance_to(closest))
	return best

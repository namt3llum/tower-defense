class_name Lane
extends RefCounted
## A polyline path that troops walk from start to end (the defender's base).

var points: PackedVector2Array
var length := 0.0


func _init(pts: PackedVector2Array) -> void:
	points = pts
	for i in points.size() - 1:
		length += points[i].distance_to(points[i + 1])


func position_at(dist: float) -> Vector2:
	for i in points.size() - 1:
		var seg := points[i].distance_to(points[i + 1])
		if dist <= seg:
			return points[i].lerp(points[i + 1], dist / seg)
		dist -= seg
	return points[-1]


func distance_to(p: Vector2) -> float:
	var best := INF
	for i in points.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1])
		best = minf(best, p.distance_to(c))
	return best


## Evenly spaced sample points along the path, used to score tower spots.
func samples(step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := 0.0
	while d <= length:
		out.append(position_at(d))
		d += step
	return out

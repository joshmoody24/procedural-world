class_name GeometryUtils
extends RefCounted


## Create canonical edge key so (A,B) and (B,A) map to the same edge.
## Uses reduced precision (%.1f) to handle floating point differences.
static func edge_key(p1: Vector2, p2: Vector2) -> String:
	if p1.x > p2.x or (is_equal_approx(p1.x, p2.x) and p1.y > p2.y):
		var temp := p1
		p1 = p2
		p2 = temp
	return "%.1f,%.1f-%.1f,%.1f" % [p1.x, p1.y, p2.x, p2.y]


## Create canonical vertex key with reduced precision for floating point tolerance.
static func vertex_key(v: Vector2) -> String:
	return "%.1f,%.1f" % [v.x, v.y]


## Compute polygon centroid.
static func polygon_centroid(polygon: PackedVector2Array) -> Vector2:
	var center := Vector2.ZERO
	for p in polygon:
		center += p
	return center / polygon.size()


## Compute intersection of two lines in {point, direction} form.
static func line_intersection(line_a: Dictionary, line_b: Dictionary) -> Vector2:
	var p1: Vector2 = line_a["point"]
	var d1: Vector2 = line_a["direction"]
	var p2: Vector2 = line_b["point"]
	var d2: Vector2 = line_b["direction"]

	var cross := d1.x * d2.y - d1.y * d2.x
	if abs(cross) < 0.0001:
		return p1  # Parallel lines, use p1 as fallback

	var t := ((p2.x - p1.x) * d2.y - (p2.y - p1.y) * d2.x) / cross
	return p1 + d1 * t

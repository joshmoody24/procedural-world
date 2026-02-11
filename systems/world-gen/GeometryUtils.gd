class_name GeometryUtils
extends RefCounted


## Create canonical edge key so (A,B) and (B,A) map to the same edge.
## Snaps coordinates to grid to handle floating point differences.
static func edge_key(p1: Vector2, p2: Vector2) -> String:
	# Snap to 0.1 unit grid using floor to avoid boundary issues
	var x1 := int(floor(p1.x * 10.0))
	var y1 := int(floor(p1.y * 10.0))
	var x2 := int(floor(p2.x * 10.0))
	var y2 := int(floor(p2.y * 10.0))

	# Canonical order
	if x1 > x2 or (x1 == x2 and y1 > y2):
		return "%d,%d-%d,%d" % [x2, y2, x1, y1]
	return "%d,%d-%d,%d" % [x1, y1, x2, y2]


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


## Compute an inset polygon by offsetting all edges inward by offset.
static func inset_polygon(polygon: PackedVector2Array, offset: float) -> PackedVector2Array:
	var n := polygon.size()
	if n < 3 or offset == 0.0:
		return polygon

	var result := PackedVector2Array()
	var centroid := polygon_centroid(polygon)

	for i in n:
		var prev := polygon[(i - 1 + n) % n]
		var curr := polygon[i]
		var next := polygon[(i + 1) % n]

		var line_prev := get_inset_line(prev, curr, offset, centroid)
		var line_next := get_inset_line(curr, next, offset, centroid)

		var new_vertex := line_intersection(line_prev, line_next)
		result.append(new_vertex)

	return result


## Smooth a polygon using Chaikin's algorithm.
static func smooth_polygon(polygon: PackedVector2Array, iterations: int) -> PackedVector2Array:
	var result := PackedVector2Array(polygon)
	if result.size() < 3 or iterations <= 0:
		return result

	for _i in iterations:
		var next := PackedVector2Array()
		for j in result.size():
			var p0 := result[j]
			var p1 := result[(j + 1) % result.size()]
			var q := p0.lerp(p1, 0.25)
			var r := p0.lerp(p1, 0.75)
			next.append(q)
			next.append(r)
		result = next

	return result


## Compute an inset line for an edge, offset inward toward the centroid.
static func get_inset_line(p1: Vector2, p2: Vector2, offset: float, centroid: Vector2) -> Dictionary:
	var dir := (p2 - p1).normalized()
	var normal := Vector2(-dir.y, dir.x)

	var mid := (p1 + p2) * 0.5
	if (centroid - mid).dot(normal) < 0:
		normal = -normal

	var offset_point := p1 + normal * offset
	return {"point": offset_point, "direction": dir}


## Check if a point is inside a polygon or within epsilon of its edges.
static func point_in_or_on_polygon(point: Vector2, polygon: PackedVector2Array, epsilon: float) -> bool:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return true

	var epsilon_sq := epsilon * epsilon
	var count := polygon.size()
	for i in count:
		var a := polygon[i]
		var b := polygon[(i + 1) % count]
		if _point_segment_distance_sq(point, a, b) <= epsilon_sq:
			return true

	return false


static func _point_segment_distance_sq(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var ab_len_sq := ab.length_squared()
	if ab_len_sq <= 0.000001:
		return p.distance_squared_to(a)

	var t := (p - a).dot(ab) / ab_len_sq
	t = clampf(t, 0.0, 1.0)
	var closest := a + ab * t
	return p.distance_squared_to(closest)


## Compute distance from a point to a line segment.
static func point_to_segment_distance(point: Vector2, seg_start: Vector2, seg_end: Vector2) -> float:
	return sqrt(_point_segment_distance_sq(point, seg_start, seg_end))


## Compute distance from a point to the nearest path edge.
static func distance_to_nearest_path_edge(point: Vector2, edges: Array[BoundaryExtractor.Edge]) -> float:
	var min_distance := INF
	for edge in edges:
		if edge.type == BoundaryExtractor.EdgeType.PATH:
			var dist := point_to_segment_distance(point, edge.start, edge.end)
			min_distance = minf(min_distance, dist)
	return min_distance

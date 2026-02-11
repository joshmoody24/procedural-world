class_name VoronoiSolver
extends RefCounted


static func compute_cells(
	points: Array[PointPlacer.TerritoryPoint],
	fence_polygon: PackedVector2Array
) -> Array[TerritoryCell]:
	var cells: Array[TerritoryCell] = []

	for i in points.size():
		var seed_point := points[i]
		var cell_polygon := PackedVector2Array(fence_polygon)  # clone

		# clip against all other seeds
		for j in points.size():
			if i == j:
				continue

			var other := points[j]
			cell_polygon = _clip_to_weighted_bisector(
				cell_polygon,
				seed_point.position,
				seed_point.type.weight,
				other.position,
				other.type.weight
			)

			if cell_polygon.is_empty():
				break

		if not cell_polygon.is_empty():
			cells.append(TerritoryCell.new(seed_point.position, cell_polygon, seed_point.type))

	return cells


static func _clip_to_weighted_bisector(
	polygon: PackedVector2Array,
	seed_a: Vector2,
	weight_a: float,
	seed_b: Vector2,
	weight_b: float
) -> PackedVector2Array:
	# cut the polygon via line perpendicular to AB, shifted toward the lower-weight seed
	var ab := seed_b - seed_a
	var ab_length := ab.length()
	var ab_normalized := ab / ab_length
	var shift := (weight_b * weight_b - weight_a * weight_a) / (2.0 * ab_length)
	var line_point := seed_a + ab_normalized * (ab_length / 2.0 + shift)
	return _clip_polygon_to_half_plane(polygon, line_point, ab_normalized)


static func _clip_polygon_to_half_plane(
	polygon: PackedVector2Array,
	line_point: Vector2,
	line_normal: Vector2
) -> PackedVector2Array:
	var n := polygon.size()
	# Sutherland-Hodgman algorithm for half-plane clipping
	# Keep points where dot(point - line_point, line_normal) <= 0 (on the "inside" side)
	if n < 3: return PackedVector2Array()

	var output := PackedVector2Array()

	for i in n:
		var a := polygon[i]
		var b := polygon[(i + 1) % n]

		var a_in := _is_inside_half_plane(a, line_point, line_normal)
		var b_in := _is_inside_half_plane(b, line_point, line_normal)

		if a_in:
			output.append(a)

		if a_in != b_in:
			var inter = _line_segment_plane_intersection(a, b, line_point, line_normal)
			if inter != null:
				output.append(inter)

	return output if output.size() >= 3 else PackedVector2Array()



static func _is_inside_half_plane(point: Vector2, line_point: Vector2, line_normal: Vector2) -> bool:
	# inside = on the opposite side from where normal points
	return (point - line_point).dot(line_normal) <= 0.0001  # small epsilon for numerical stability


static func _line_segment_plane_intersection(
	p1: Vector2,
	p2: Vector2,
	line_point: Vector2,
	line_normal: Vector2
) -> Variant:  # returns Vector2 or null
	var d1 := (p1 - line_point).dot(line_normal)
	var d2 := (p2 - line_point).dot(line_normal)

	if absf(d2 - d1) < 0.0001:
		return null  # parallel

	var t := d1 / (d1 - d2)
	return p1 + (p2 - p1) * t

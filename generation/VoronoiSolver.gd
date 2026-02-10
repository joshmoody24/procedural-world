class_name VoronoiSolver
extends RefCounted

class TerritoryCell:
	var point: Vector2
	var polygon: PackedVector2Array
	var type: TerritoryType

	func _init(p_point: Vector2, p_polygon: PackedVector2Array, p_type: TerritoryType) -> void:
		point = p_point
		polygon = p_polygon
		type = p_type


static func compute_cells(
	points: Array[PointPlacer.TerritoryPoint],
	fence_polygon: PackedVector2Array
) -> Array[TerritoryCell]:
	var cells: Array[TerritoryCell] = []

	for i in points.size():
		var seed_point := points[i]
		var cell_polygon := PackedVector2Array(fence_polygon)  # Clone

		# Clip against all other seeds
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

			# Early out if polygon became empty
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
	# Compute weighted bisector line
	# The bisector is where: |PA|² - wA² = |PB|² - wB²
	# This is a line perpendicular to AB, shifted toward the lower-weight seed

	var ab := seed_b - seed_a
	var ab_length := ab.length()
	if ab_length < 0.0001:
		return polygon  # Seeds too close, skip

	var ab_normalized := ab / ab_length

	# Midpoint shifted by weight difference
	# shift = (wB² - wA²) / (2 * |AB|)
	var shift := (weight_b * weight_b - weight_a * weight_a) / (2.0 * ab_length)
	var line_point := seed_a + ab_normalized * (ab_length * 0.5 + shift)

	# Normal points from A toward B (we keep the A side)
	var line_normal := ab_normalized

	return _clip_polygon_to_half_plane(polygon, line_point, line_normal)


static func _clip_polygon_to_half_plane(
	polygon: PackedVector2Array,
	line_point: Vector2,
	line_normal: Vector2
) -> PackedVector2Array:
	# Sutherland-Hodgman algorithm for half-plane clipping
	# Keep points where dot(point - line_point, line_normal) <= 0 (on the "inside" side)

	if polygon.size() < 3:
		return PackedVector2Array()

	var output := PackedVector2Array()

	for i in polygon.size():
		var current := polygon[i]
		var next := polygon[(i + 1) % polygon.size()]

		var current_inside := _is_inside_half_plane(current, line_point, line_normal)
		var next_inside := _is_inside_half_plane(next, line_point, line_normal)

		if current_inside:
			output.append(current)
			if not next_inside:
				# Exiting: add intersection
				var intersection: Variant = _line_segment_plane_intersection(current, next, line_point, line_normal)
				if intersection != null:
					output.append(intersection as Vector2)
		elif next_inside:
			# Entering: add intersection
			var intersection: Variant = _line_segment_plane_intersection(current, next, line_point, line_normal)
			if intersection != null:
				output.append(intersection as Vector2)

	return output


static func _is_inside_half_plane(point: Vector2, line_point: Vector2, line_normal: Vector2) -> bool:
	# Inside = on the opposite side from where normal points
	return (point - line_point).dot(line_normal) <= 0.0001  # Small epsilon for numerical stability


static func _line_segment_plane_intersection(
	p1: Vector2,
	p2: Vector2,
	line_point: Vector2,
	line_normal: Vector2
) -> Variant:  # Returns Vector2 or null
	var d1 := (p1 - line_point).dot(line_normal)
	var d2 := (p2 - line_point).dot(line_normal)

	if absf(d2 - d1) < 0.0001:
		return null  # Parallel

	var t := d1 / (d1 - d2)
	return p1 + (p2 - p1) * t

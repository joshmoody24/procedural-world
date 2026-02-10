class_name PointPlacer
extends RefCounted

class TerritoryPoint:
	var position: Vector2
	var type: TerritoryType

	func _init(p_position: Vector2, p_type: TerritoryType) -> void:
		position = p_position
		type = p_type


static func generate_fence_polygon(config: PreserveConfig, rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array()
	var angle_step := TAU / config.fence_point_count

	for i in config.fence_point_count:
		var angle := i * angle_step
		# Add irregularity to radius
		var radius_variation := rng.randf_range(-config.fence_irregularity, config.fence_irregularity)
		var radius := config.preserve_radius * (1.0 + radius_variation * 0.3)
		points.append(Vector2(cos(angle), sin(angle)) * radius)

	return points


static func place_points(config: PreserveConfig, fence_polygon: PackedVector2Array, rng: RandomNumberGenerator) -> Array[TerritoryPoint]:
	var points: Array[TerritoryPoint] = []

	for territory_type in config.territory_types:
		for i in territory_type.placement_count:
			var point := _try_place_point(territory_type, points, config, fence_polygon, rng)
			if point:
				points.append(point)
			else:
				push_warning("Failed to place point for territory: %s" % territory_type.display_name)

	return points


static func _try_place_point(
	territory_type: TerritoryType,
	existing_points: Array[TerritoryPoint],
	config: PreserveConfig,
	fence_polygon: PackedVector2Array,
	rng: RandomNumberGenerator
) -> TerritoryPoint:
	for attempt in config.max_placement_attempts:
		var candidate := _generate_candidate_position(fence_polygon, rng)

		if _is_valid_placement(candidate, territory_type, existing_points, config):
			return TerritoryPoint.new(candidate, territory_type)

	return null


static func _generate_candidate_position(fence_polygon: PackedVector2Array, rng: RandomNumberGenerator) -> Vector2:
	# Get bounding box of fence
	var min_bound := Vector2(INF, INF)
	var max_bound := Vector2(-INF, -INF)
	for point in fence_polygon:
		min_bound = min_bound.min(point)
		max_bound = max_bound.max(point)

	# Rejection sampling: generate random point in bounding box, check if inside polygon
	for i in 100:
		var candidate := Vector2(
			rng.randf_range(min_bound.x, max_bound.x),
			rng.randf_range(min_bound.y, max_bound.y)
		)
		if Geometry2D.is_point_in_polygon(candidate, fence_polygon):
			return candidate

	# Fallback to center if we somehow can't find a point
	return Vector2.ZERO


static func _is_valid_placement(
	candidate: Vector2,
	territory_type: TerritoryType,
	existing_points: Array[TerritoryPoint],
	config: PreserveConfig
) -> bool:
	# Check exclusion radius against all existing points
	for existing in existing_points:
		var dist := candidate.distance_to(existing.position)
		var min_dist := territory_type.exclusion_radius + existing.type.exclusion_radius
		if dist < min_dist:
			return false

	# Check distance constraints
	for constraint in config.distance_constraints:
		var min_distance := constraint.min_distance_ratio * config.preserve_radius

		for existing in existing_points:
			var dominated_by_constraint := false

			# Check if this constraint applies to this pair
			if territory_type == constraint.type_a and existing.type == constraint.type_b:
				dominated_by_constraint = true
			elif territory_type == constraint.type_b and existing.type == constraint.type_a:
				dominated_by_constraint = true

			if dominated_by_constraint:
				var dist := candidate.distance_to(existing.position)
				if dist < min_distance:
					return false

	return true

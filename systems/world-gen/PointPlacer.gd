class_name PointPlacer
extends RefCounted

class TerritoryPoint:
	var position: Vector2
	var type: TerritoryType

	func _init(p_position: Vector2, p_type: TerritoryType) -> void:
		position = p_position
		type = p_type


static func generate_preserve_circle(radius: float, point_count: int = 32) -> PackedVector2Array:
	var angle_step := TAU / point_count
	var arr: Array = range(point_count).map(func(i: int) -> Vector2:
		var angle := i * angle_step
		return Vector2(cos(angle), sin(angle)) * radius
	)
	return PackedVector2Array(arr)


static func place_points(config: PreserveConfig, preserve_circle: PackedVector2Array, rng: RandomNumberGenerator) -> Array[TerritoryPoint]:
	var points: Array[TerritoryPoint] = []

	# Place interior territory types (rarest first for best spacing)
	for territory_type in ArrayUtils.to_sorted(
		config.territory_types,
		func(a: TerritoryType, b: TerritoryType) -> bool: return a.placement_count < b.placement_count
	):
		for i in territory_type.placement_count:
			var context := TerritoryType.PlacementContext.new(preserve_circle, rng, points)
			var point := _try_place_point(territory_type, context, config)
			if point:
				points.append(point)
			else:
				push_warning("Failed to place point for territory: %s" % territory_type.display_name)

	# Place boundary ring points outside the preserve circle
	if config.boundary_type:
		var boundary_radius := config.preserve_radius * 1.3
		var angle_step := TAU / config.boundary_point_count
		for i in config.boundary_point_count:
			var angle := i * angle_step + rng.randf_range(-angle_step * 0.3, angle_step * 0.3)
			var pos := Vector2(cos(angle), sin(angle)) * boundary_radius
			points.append(TerritoryPoint.new(pos, config.boundary_type))

	return points


static func _try_place_point(
	territory_type: TerritoryType,
	context: TerritoryType.PlacementContext,
	config: PreserveConfig,
) -> TerritoryPoint:

	for attempt in config.max_placement_attempts:
		var candidate := territory_type.generate_candidate_position(context)

		if _is_valid_placement(candidate, territory_type, context.existing_points, config):
			return TerritoryPoint.new(candidate, territory_type)

	return null


static func _is_valid_placement(
	candidate: Vector2,
	territory_type: TerritoryType,
	existing_points: Array[TerritoryPoint],
	config: PreserveConfig
) -> bool:
	var violates_exclusion := existing_points.any(func(existing: TerritoryPoint) -> bool:
		var dist := candidate.distance_to(existing.position)
		var min_dist := territory_type.exclusion_radius + existing.type.exclusion_radius
		return dist < min_dist
	)
	if violates_exclusion: return false

	var violates_constraint := config.distance_constraints.any(func(constraint) -> bool:
		var min_distance: float = constraint.min_distance_ratio * config.preserve_radius
		return existing_points.any(func(existing: TerritoryPoint) -> bool:
			var dominated: bool = (
				(territory_type == constraint.type_a and existing.type == constraint.type_b) or
				(territory_type == constraint.type_b and existing.type == constraint.type_a)
			)
			return dominated and candidate.distance_to(existing.position) < min_distance
		)
	)

	return not violates_constraint

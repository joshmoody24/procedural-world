class_name TerritoryType
extends Resource

## Context passed to territory types for placement decisions
class PlacementContext:
	var fence_polygon: PackedVector2Array
	var rng: RandomNumberGenerator
	var existing_points: Array  # Array[TerritoryPoint]

	func _init(p_fence_polygon: PackedVector2Array, p_rng: RandomNumberGenerator, p_existing_points: Array) -> void:
		fence_polygon = p_fence_polygon
		rng = p_rng
		existing_points = p_existing_points

@export var id: StringName = &"unnamed"
@export var display_name: String = "Unnamed Territory"
@export var color: Color = Color.WHITE

@export_group("Cell Size")
@export var weight: float = 1.0            ## Power diagram weight (higher = larger cells)
@export var exclusion_radius: float = 50.0 ## Min distance from other points

@export_group("Placement")
@export var placement_count: int = 1

@export_group("Sub-Areas")
@export var sub_config: Resource = null  ## PreserveConfig for recursive generation
@export var sub_paths_visible: bool = false


## Called after the cell's mesh instance is created. Subclasses override to customize.
func apply_to_cell(_mesh_instance: MeshInstance3D, _cell: TerritoryCell, _config: PreserveConfig) -> void:
	pass


## Override in subclasses to customize placement. Returns candidate position.
func generate_candidate_position(context: PlacementContext) -> Vector2:
	return _generate_interior_candidate(context.fence_polygon, context.rng)


static func _generate_interior_candidate(fence_polygon: PackedVector2Array, rng: RandomNumberGenerator) -> Vector2:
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

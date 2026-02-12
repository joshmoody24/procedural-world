class_name ForestTerritoryType
extends TerritoryType

@export_group("Trees")
@export var tree_species: TreeSpecies
@export var tree_density: float = 0.01       ## trees per square unit of cell area
@export var min_tree_spacing: float = 3.0    ## minimum distance between trees
@export var edge_avoidance: float = 2.0      ## inset from cell boundary to avoid paths


func apply_to_cell(mesh_instance: MeshInstance3D, cell: TerritoryCell, _config: PreserveConfig) -> void:
	if tree_species == null:
		return

	var placement_polygon := GeometryUtils.inset_polygon(cell.polygon, edge_avoidance)
	if placement_polygon.size() < 3:
		return

	var area := _polygon_area(placement_polygon)
	var target_count := maxi(1, int(area * tree_density))

	# Cache terrain mesh vertices for height sampling
	var mesh := mesh_instance.mesh as ArrayMesh
	var terrain_verts: PackedVector3Array
	if mesh and mesh.get_surface_count() > 0:
		terrain_verts = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	else:
		terrain_verts = PackedVector3Array()

	# Per-cell RNG seeded from cell position for deterministic regeneration
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(cell.point.x * 100.0), int(cell.point.y * 100.0)))

	# Per-cell size factor for forest variety (some cells = small trees, others = large)
	var size_factor := rng.randf()

	# Scatter tree positions via rejection sampling
	var positions: Array[Vector2] = []
	for _attempt in target_count * 10:
		if positions.size() >= target_count:
			break
		var candidate := _random_point_in_polygon(placement_polygon, rng)
		if _is_valid_position(candidate, positions):
			positions.append(candidate)

	# Create tree material (shared across all trees in this cell)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Build and place trees
	for pos in positions:
		var terrain_y := _sample_terrain_height(terrain_verts, pos)
		var tree_mesh := TreeGenerator.generate(tree_species, rng, size_factor)
		if tree_mesh == null:
			continue

		var tree_instance := MeshInstance3D.new()
		tree_instance.mesh = tree_mesh
		tree_instance.material_override = material
		tree_instance.position = Vector3(pos.x, terrain_y - 0.5, pos.y)
		# Random Y rotation for variety
		tree_instance.rotation.y = rng.randf_range(0.0, TAU)
		mesh_instance.add_child(tree_instance)


func _random_point_in_polygon(polygon: PackedVector2Array, rng: RandomNumberGenerator) -> Vector2:
	var min_bound := Vector2(INF, INF)
	var max_bound := Vector2(-INF, -INF)
	for p in polygon:
		min_bound = min_bound.min(p)
		max_bound = max_bound.max(p)

	for _i in 100:
		var candidate := Vector2(
			rng.randf_range(min_bound.x, max_bound.x),
			rng.randf_range(min_bound.y, max_bound.y)
		)
		if Geometry2D.is_point_in_polygon(candidate, polygon):
			return candidate

	return (min_bound + max_bound) * 0.5


func _is_valid_position(candidate: Vector2, existing: Array[Vector2]) -> bool:
	var spacing_sq := min_tree_spacing * min_tree_spacing
	for pos in existing:
		if candidate.distance_squared_to(pos) < spacing_sq:
			return false
	return true


## Sample terrain height at an XZ position by finding the containing triangle
## and interpolating with barycentric coordinates.
static func _sample_terrain_height(vertices: PackedVector3Array, xz: Vector2) -> float:
	# Non-indexed mesh: every 3 consecutive vertices form a triangle
	for i in range(0, vertices.size(), 3):
		var v0 := vertices[i]
		var v1 := vertices[i + 1]
		var v2 := vertices[i + 2]

		# Project triangle to XZ plane
		var a := Vector2(v0.x, v0.z)
		var b := Vector2(v1.x, v1.z)
		var c := Vector2(v2.x, v2.z)

		var bary := _barycentric(xz, a, b, c)
		if bary.x >= -0.01 and bary.y >= -0.01 and bary.z >= -0.01:
			return v0.y * bary.x + v1.y * bary.y + v2.y * bary.z

	# Fallback: nearest vertex
	var best_y := 0.0
	var best_dist_sq := INF
	for v in vertices:
		var dist_sq := Vector2(v.x, v.z).distance_squared_to(xz)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_y = v.y
	return best_y


static func _barycentric(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var v0 := c - a
	var v1 := b - a
	var v2 := p - a

	var dot00 := v0.dot(v0)
	var dot01 := v0.dot(v1)
	var dot02 := v0.dot(v2)
	var dot11 := v1.dot(v1)
	var dot12 := v1.dot(v2)

	var inv_denom := dot00 * dot11 - dot01 * dot01
	if absf(inv_denom) < 0.0001:
		return Vector3(-1.0, -1.0, -1.0)  # Degenerate triangle
	inv_denom = 1.0 / inv_denom

	var u := (dot11 * dot02 - dot01 * dot12) * inv_denom
	var v := (dot00 * dot12 - dot01 * dot02) * inv_denom
	return Vector3(1.0 - u - v, v, u)


static func _polygon_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	var n := polygon.size()
	for i in n:
		var j := (i + 1) % n
		area += polygon[i].x * polygon[j].y
		area -= polygon[j].x * polygon[i].y
	return absf(area) * 0.5

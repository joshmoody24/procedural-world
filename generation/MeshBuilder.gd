class_name MeshBuilder
extends RefCounted


## Result containing both the mesh and the edge subdivisions for sharing with path mesh
class TerritoryMeshResult:
	var mesh: ArrayMesh
	var edge_subdivisions: Dictionary  # Shared with path mesh for vertex alignment


## Builds terrain mesh with shared vertices at cell boundaries to prevent gaps
## Returns TerritoryMeshResult containing mesh and edge_subdivisions dictionary
static func build_territory_mesh(cells: Array[VoronoiSolver.TerritoryCell], config: PreserveConfig) -> TerritoryMeshResult:
	var result := TerritoryMeshResult.new()
	var noise := _create_noise(config)

	# Step 1: Build a shared edge subdivision map
	# Key: canonical edge string, Value: array of subdivided points along the edge
	result.edge_subdivisions = _build_edge_subdivisions(cells, config.tessellation_edge_length)

	# Step 2: Build mesh using shared edge points
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for cell in cells:
		_add_cell_to_surface(surface_tool, cell, noise, config, result.edge_subdivisions)

	surface_tool.generate_normals()
	result.mesh = surface_tool.commit()
	return result


static func _create_noise(config: PreserveConfig) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = config.generation_seed
	noise.frequency = config.height_frequency
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	return noise


## Creates canonical edge key so (A,B) and (B,A) map to the same edge
## Uses reduced precision (%.1f) to handle floating point differences
static func _edge_key(p1: Vector2, p2: Vector2) -> String:
	# Sort by x, then y to get consistent ordering
	if p1.x > p2.x or (is_equal_approx(p1.x, p2.x) and p1.y > p2.y):
		var temp := p1
		p1 = p2
		p2 = temp
	return "%.1f,%.1f-%.1f,%.1f" % [p1.x, p1.y, p2.x, p2.y]


## Build subdivision points for all unique edges across all cells
static func _build_edge_subdivisions(cells: Array[VoronoiSolver.TerritoryCell], edge_length: float) -> Dictionary:
	var subdivisions := {}

	for cell in cells:
		var polygon := cell.polygon
		for i in polygon.size():
			var p0 := polygon[i]
			var p1 := polygon[(i + 1) % polygon.size()]
			var key := _edge_key(p0, p1)

			if subdivisions.has(key):
				continue  # Already subdivided this edge

			# Subdivide edge
			var points: Array[Vector2] = []
			var seg_length := p0.distance_to(p1)
			var num_subdivisions := maxi(1, int(seg_length / edge_length))

			for j in range(num_subdivisions + 1):
				var t := float(j) / float(num_subdivisions)
				points.append(p0.lerp(p1, t))

			subdivisions[key] = points

	return subdivisions


## Get subdivision points for an edge, in the correct order for this cell's winding
static func _get_edge_points(p0: Vector2, p1: Vector2, edge_subdivisions: Dictionary) -> Array[Vector2]:
	var key := _edge_key(p0, p1)
	var points: Array[Vector2] = []

	if not edge_subdivisions.has(key):
		points.append(p0)
		points.append(p1)
		return points

	var stored_points: Array = edge_subdivisions[key]

	# Check if we need to reverse (compare first point)
	var first_stored: Vector2 = stored_points[0]
	if first_stored.distance_to(p0) < first_stored.distance_to(p1):
		# Same order
		for p in stored_points:
			points.append(p)
	else:
		# Reverse order
		for i in range(stored_points.size() - 1, -1, -1):
			points.append(stored_points[i])

	return points


static func _add_cell_to_surface(surface_tool: SurfaceTool, cell: VoronoiSolver.TerritoryCell, noise: FastNoiseLite, config: PreserveConfig, edge_subdivisions: Dictionary) -> void:
	var polygon := cell.polygon
	if polygon.size() < 3:
		return

	var color := cell.type.color

	# Build boundary points using shared edge subdivisions
	var boundary_points := PackedVector2Array()
	for i in polygon.size():
		var p0 := polygon[i]
		var p1 := polygon[(i + 1) % polygon.size()]
		var edge_points := _get_edge_points(p0, p1, edge_subdivisions)
		# Add all but last point (next edge will add it as its first)
		for j in range(edge_points.size() - 1):
			boundary_points.append(edge_points[j])

	if boundary_points.size() < 3:
		return

	# Compute centroid for fan triangulation
	var center := Vector2.ZERO
	for p in boundary_points:
		center += p
	center /= boundary_points.size()

	# Fan triangulation: center to each edge of the subdivided boundary
	# This is watertight because adjacent cells share identical boundary vertices
	for i in boundary_points.size():
		var p0 := boundary_points[i]
		var p1 := boundary_points[(i + 1) % boundary_points.size()]
		_add_triangle_3d(surface_tool, center, p0, p1, color, noise, config.height_scale)


static func _add_triangle_3d(surface_tool: SurfaceTool, p0: Vector2, p1: Vector2, p2: Vector2, color: Color, noise: FastNoiseLite, height_scale: float) -> void:
	var v0 := Vector3(p0.x, _get_height(p0, noise, height_scale), p0.y)
	var v1 := Vector3(p1.x, _get_height(p1, noise, height_scale), p1.y)
	var v2 := Vector3(p2.x, _get_height(p2, noise, height_scale), p2.y)

	surface_tool.set_color(color)
	surface_tool.add_vertex(v0)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v1)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v2)


static func _get_height(point: Vector2, noise: FastNoiseLite, height_scale: float) -> float:
	return noise.get_noise_2d(point.x, point.y) * height_scale


## Build path mesh from path polygons and junction polygons
## Uses inset_cells to get exact vertex positions that match territory mesh
static func build_path_mesh(
	path_polygons: Array[BoundaryExtractor.PathPolygon],
	junction_polygons: Array[BoundaryExtractor.JunctionPolygon],
	inset_cells: Array[VoronoiSolver.TerritoryCell],
	config: PreserveConfig,
	edge_subdivisions: Dictionary
) -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	var noise := _create_noise(config)

	# Add path strips between adjacent territories
	for path_poly in path_polygons:
		_add_path_strip(
			surface_tool,
			inset_cells,
			path_poly.cell_a_idx,
			path_poly.edge_a_idx,
			path_poly.cell_b_idx,
			path_poly.edge_b_idx,
			config.path_color,
			noise,
			config.height_scale,
			edge_subdivisions
		)

	# Add junction polygons where 3+ territories meet
	for junction in junction_polygons:
		_add_junction_polygon(surface_tool, junction.vertices, config.path_color, noise, config.height_scale)

	surface_tool.generate_normals()
	return surface_tool.commit()


## Add a junction polygon (where 3+ territories meet) using fan triangulation
static func _add_junction_polygon(
	surface_tool: SurfaceTool,
	vertices: PackedVector2Array,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float
) -> void:
	if vertices.size() < 3:
		return

	# Fan triangulation from centroid
	var center := Vector2.ZERO
	for v in vertices:
		center += v
	center /= vertices.size()

	# Create triangles with correct winding (CCW from above)
	for i in vertices.size():
		var p0 := vertices[i]
		var p1 := vertices[(i + 1) % vertices.size()]
		# CCW order: center, p0, p1
		_add_path_triangle_3d(surface_tool, center, p0, p1, color, noise, height_scale)


## Add a path strip connecting two parallel edges from adjacent inset cells
## This ensures exact vertex alignment with territory mesh boundaries
static func _add_path_strip(
	surface_tool: SurfaceTool,
	inset_cells: Array[VoronoiSolver.TerritoryCell],
	cell_a_idx: int,
	edge_a_idx: int,
	cell_b_idx: int,
	edge_b_idx: int,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float,
	edge_subdivisions: Dictionary
) -> void:
	# Get cell polygons
	var poly_a := inset_cells[cell_a_idx].polygon
	var poly_b := inset_cells[cell_b_idx].polygon

	# Get edge endpoints from cell A (this edge faces cell B)
	var a_start := poly_a[edge_a_idx]
	var a_end := poly_a[(edge_a_idx + 1) % poly_a.size()]

	# Get edge endpoints from cell B (this edge faces cell A)
	# Note: B's edge goes in opposite direction, so we get start/end reversed
	var b_end := poly_b[edge_b_idx]
	var b_start := poly_b[(edge_b_idx + 1) % poly_b.size()]

	# Get subdivided points for both edges from edge_subdivisions
	# These are the EXACT same points used by the territory mesh
	var points_a := _get_edge_points(a_start, a_end, edge_subdivisions)
	var points_b := _get_edge_points(b_start, b_end, edge_subdivisions)

	# Both edges should have the same number of points after subdivision
	# If not, use simple quad fallback
	if points_a.size() != points_b.size() or points_a.size() < 2:
		# Fallback: simple quad with 4 corners
		_add_path_quad(surface_tool, a_start, a_end, b_end, b_start, color, noise, height_scale)
		return

	# Create triangle strip connecting the two parallel edges
	# For each segment along the edges, create 2 triangles
	# Winding order: counter-clockwise when viewed from above (Y+)
	for i in range(points_a.size() - 1):
		var a0 := points_a[i]
		var a1 := points_a[i + 1]
		var b0 := points_b[i]
		var b1 := points_b[i + 1]

		# Triangle 1: a0, b0, a1 (CCW from above)
		_add_path_triangle_3d(surface_tool, a0, b0, a1, color, noise, height_scale)
		# Triangle 2: a1, b0, b1 (CCW from above)
		_add_path_triangle_3d(surface_tool, a1, b0, b1, color, noise, height_scale)


## Add a path triangle with height matching the terrain at each vertex
static func _add_path_triangle_3d(
	surface_tool: SurfaceTool,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float
) -> void:
	# Use same height calculation as territories - this ensures vertices match exactly
	var v0 := Vector3(p0.x, _get_height(p0, noise, height_scale), p0.y)
	var v1 := Vector3(p1.x, _get_height(p1, noise, height_scale), p1.y)
	var v2 := Vector3(p2.x, _get_height(p2, noise, height_scale), p2.y)

	surface_tool.set_color(color)
	surface_tool.add_vertex(v0)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v1)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v2)


## Fallback: simple quad for mismatched edge subdivisions
static func _add_path_quad(
	surface_tool: SurfaceTool,
	a_start: Vector2,
	a_end: Vector2,
	b_end: Vector2,
	b_start: Vector2,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float
) -> void:
	# CCW winding order when viewed from above (Y+)
	_add_path_triangle_3d(surface_tool, a_start, b_start, a_end, color, noise, height_scale)
	_add_path_triangle_3d(surface_tool, a_end, b_start, b_end, color, noise, height_scale)


static func build_fence_mesh(segments: Array[BoundaryExtractor.PathSegment], config: PreserveConfig) -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for segment in segments:
		if not segment.is_fence_edge:
			continue

		_add_fence_segment(surface_tool, segment.start, segment.end, config.fence_height, config.fence_color)

	surface_tool.generate_normals()
	return surface_tool.commit()


static func _add_fence_segment(surface_tool: SurfaceTool, start: Vector2, end: Vector2, height: float, color: Color) -> void:
	var p0 := Vector3(start.x, -5.0, start.y)
	var p1 := Vector3(start.x, height, start.y)
	var p2 := Vector3(end.x, height, end.y)
	var p3 := Vector3(end.x, -5.0, end.y)

	surface_tool.set_color(color)
	surface_tool.add_vertex(p0)
	surface_tool.set_color(color)
	surface_tool.add_vertex(p1)
	surface_tool.set_color(color)
	surface_tool.add_vertex(p2)

	surface_tool.set_color(color)
	surface_tool.add_vertex(p0)
	surface_tool.set_color(color)
	surface_tool.add_vertex(p2)
	surface_tool.set_color(color)
	surface_tool.add_vertex(p3)

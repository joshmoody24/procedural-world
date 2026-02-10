class_name MeshBuilder
extends RefCounted


## Result containing both the mesh and the edge subdivisions for sharing with path mesh
class TerritoryMeshResult:
	var mesh: ArrayMesh
	var edge_subdivisions: Dictionary  # Shared with path mesh for vertex alignment


## Builds terrain mesh with shared vertices at cell boundaries to prevent gaps
## Returns TerritoryMeshResult containing mesh and edge_subdivisions dictionary
static func build_territory_mesh(
	cells: Array[VoronoiSolver.TerritoryCell],
	config: PreserveConfig,
	edge_subdivisions: Dictionary,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
) -> TerritoryMeshResult:
	var result := TerritoryMeshResult.new()
	var noise := _create_noise(config)

	result.edge_subdivisions = edge_subdivisions

	# Step 2: Build mesh using shared edge points
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for cell in cells:
		_add_cell_to_surface(
			surface_tool,
			cell,
			noise,
			config,
			result.edge_subdivisions,
			lake_offset_polygons,
			height_overrides
		)

	surface_tool.generate_normals()
	result.mesh = surface_tool.commit()
	return result


static func _create_noise(config: PreserveConfig) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = config.generation_seed
	noise.frequency = config.height_frequency
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	return noise


## Build subdivision points for all unique edges across all cells.
static func build_edge_subdivisions(cells: Array[VoronoiSolver.TerritoryCell], edge_length: float) -> Dictionary:
	return _build_edge_subdivisions(cells, edge_length)


## Build subdivision points for all unique edges across all cells
static func _build_edge_subdivisions(cells: Array[VoronoiSolver.TerritoryCell], edge_length: float) -> Dictionary:
	assert(edge_length > 0.0)
	var subdivisions := {}

	for cell in cells:
		var polygon := cell.polygon
		for i in polygon.size():
			var p0 := polygon[i]
			var p1 := polygon[(i + 1) % polygon.size()]
			var key := GeometryUtils.edge_key(p0, p1)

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
	var key := GeometryUtils.edge_key(p0, p1)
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


static func _build_boundary_points(polygon: PackedVector2Array, edge_subdivisions: Dictionary) -> PackedVector2Array:
	var boundary_points := PackedVector2Array()
	for i in polygon.size():
		var p0 := polygon[i]
		var p1 := polygon[(i + 1) % polygon.size()]
		var edge_points := _get_edge_points(p0, p1, edge_subdivisions)
		# Add all but last point (next edge will add it as its first)
		for j in range(edge_points.size() - 1):
			boundary_points.append(edge_points[j])
	return boundary_points


static func _add_cell_to_surface(
	surface_tool: SurfaceTool,
	cell: VoronoiSolver.TerritoryCell,
	noise: FastNoiseLite,
	config: PreserveConfig,
	edge_subdivisions: Dictionary,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
) -> void:
	var polygon := cell.polygon
	if polygon.size() < 3:
		return

	var color := cell.type.color

	# Build boundary points using shared edge subdivisions
	var boundary_points := _build_boundary_points(polygon, edge_subdivisions)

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
		_add_triangle_3d(
			surface_tool,
			center,
			p0,
			p1,
			color,
			noise,
			config.height_scale,
			lake_offset_polygons,
			height_overrides
		)


static func _add_triangle_3d(
	surface_tool: SurfaceTool,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
) -> void:
	var v0 := Vector3(p0.x, _get_height_with_overrides(p0, noise, height_scale, lake_offset_polygons, height_overrides), p0.y)
	var v1 := Vector3(p1.x, _get_height_with_overrides(p1, noise, height_scale, lake_offset_polygons, height_overrides), p1.y)
	var v2 := Vector3(p2.x, _get_height_with_overrides(p2, noise, height_scale, lake_offset_polygons, height_overrides), p2.y)

	surface_tool.set_color(color)
	surface_tool.add_vertex(v0)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v1)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v2)


static func _get_height(
	point: Vector2,
	noise: FastNoiseLite,
	height_scale: float,
	lake_offset_polygons: Array[Dictionary]
) -> float:
	var height := noise.get_noise_2d(point.x, point.y) * height_scale
	return height + _lake_height_offset(point, lake_offset_polygons)


static func _get_height_with_overrides(
	point: Vector2,
	noise: FastNoiseLite,
	height_scale: float,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
) -> float:
	if not height_overrides.is_empty():
		var key := GeometryUtils.vertex_key(point)
		if height_overrides.has(key):
			return height_overrides[key]

	return _get_height(point, noise, height_scale, lake_offset_polygons)


static func _lake_height_offset(
	point: Vector2,
	lake_offset_polygons: Array[Dictionary]
) -> float:
	if lake_offset_polygons.is_empty():
		return 0.0

	for entry in lake_offset_polygons:
		var polygon: PackedVector2Array = entry.get("polygon", PackedVector2Array())
		var offset: float = entry.get("depth_offset", 0.0)
		if GeometryUtils.point_in_or_on_polygon(point, polygon, 0.01):
			return offset

	return 0.0


## Build path mesh from path polygons and junction polygons
## Uses inset_cells to get exact vertex positions that match territory mesh
static func build_path_mesh(
	path_polygons: Array[BoundaryExtractor.PathPolygon],
	junction_polygons: Array[BoundaryExtractor.JunctionPolygon],
	inset_cells: Array[VoronoiSolver.TerritoryCell],
	config: PreserveConfig,
	edge_subdivisions: Dictionary,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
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
			edge_subdivisions,
			lake_offset_polygons,
			height_overrides
		)

	# Add junction polygons where 3+ territories meet
	for junction in junction_polygons:
		_add_junction_polygon(
			surface_tool,
			junction.vertices,
			config.path_color,
			noise,
			config.height_scale,
			lake_offset_polygons,
			height_overrides
		)

	surface_tool.generate_normals()
	return surface_tool.commit()


## Build per-vertex height overrides that flatten path strips across their width.
static func build_path_height_overrides(
	path_polygons: Array[BoundaryExtractor.PathPolygon],
	inset_cells: Array[VoronoiSolver.TerritoryCell],
	edge_subdivisions: Dictionary,
	config: PreserveConfig,
	lake_offset_polygons: Array[Dictionary]
) -> Dictionary:
	var overrides := {}
	if path_polygons.is_empty():
		return overrides

	var noise := _create_noise(config)

	for path_poly in path_polygons:
		var poly_a := inset_cells[path_poly.cell_a_idx].polygon
		var poly_b := inset_cells[path_poly.cell_b_idx].polygon

		var a_start := poly_a[path_poly.edge_a_idx]
		var a_end := poly_a[(path_poly.edge_a_idx + 1) % poly_a.size()]
		var b_end := poly_b[path_poly.edge_b_idx]
		var b_start := poly_b[(path_poly.edge_b_idx + 1) % poly_b.size()]

		var points_a := _get_edge_points(a_start, a_end, edge_subdivisions)
		var points_b := _get_edge_points(b_start, b_end, edge_subdivisions)

		if points_a.size() < 2 or points_b.size() < 2:
			continue

		var table_a := _build_distance_table(points_a)
		var table_b := _build_distance_table(points_b)
		var total_a: float = table_a["total"]
		var total_b: float = table_b["total"]
		var dist_a: Array = table_a["distances"]
		var dist_b: Array = table_b["distances"]

		for i in range(points_a.size()):
			var a_point := points_a[i]
			var t: float = 0.0 if total_a <= 0.0 else dist_a[i] / total_a
			var b_sample := _sample_point_at_t(points_b, dist_b, total_b, t)
			var height_a := _get_height(a_point, noise, config.height_scale, lake_offset_polygons)
			var height_b := _get_height(b_sample, noise, config.height_scale, lake_offset_polygons)
			var flat_height := (height_a + height_b) * 0.5
			overrides[GeometryUtils.vertex_key(a_point)] = flat_height

		for j in range(points_b.size()):
			var b_point := points_b[j]
			var t: float = 0.0 if total_b <= 0.0 else dist_b[j] / total_b
			var a_sample := _sample_point_at_t(points_a, dist_a, total_a, t)
			var height_a := _get_height(a_sample, noise, config.height_scale, lake_offset_polygons)
			var height_b := _get_height(b_point, noise, config.height_scale, lake_offset_polygons)
			var flat_height := (height_a + height_b) * 0.5
			overrides[GeometryUtils.vertex_key(b_point)] = flat_height

	return overrides


static func _build_distance_table(points: Array[Vector2]) -> Dictionary:
	var distances: Array[float] = []
	distances.resize(points.size())
	distances[0] = 0.0

	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
		distances[i] = total

	return {"distances": distances, "total": total}


static func _sample_point_at_t(
	points: Array[Vector2],
	distances: Array,
	total: float,
	t: float
) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	if total <= 0.0:
		return points[0]

	var target := clampf(t, 0.0, 1.0) * total
	var idx := 0
	while idx < distances.size() - 2 and distances[idx + 1] < target:
		idx += 1

	var d0: float = distances[idx]
	var d1: float = distances[idx + 1]
	var local_t := 0.0 if d1 <= d0 else (target - d0) / (d1 - d0)
	return points[idx].lerp(points[idx + 1], local_t)


## Build a flat water surface for lake territories.
static func build_water_mesh(
	inset_cells: Array[VoronoiSolver.TerritoryCell],
	config: PreserveConfig,
	edge_subdivisions: Dictionary
) -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	var noise := _create_noise(config)
	var has_water := false

	for cell in inset_cells:
		if cell.type == null or not cell.type.water_enabled:
			continue

		var boundary_points := _build_boundary_points(cell.polygon, edge_subdivisions)
		if boundary_points.size() < 3:
			continue

		var min_edge_height := INF
		for point in boundary_points:
			var height := _get_height(point, noise, config.height_scale, [])
			min_edge_height = minf(min_edge_height, height)

		var water_height := min_edge_height + cell.type.water_surface_offset
		_add_flat_polygon(surface_tool, cell.polygon, water_height, cell.type.water_color)
		has_water = true

	if not has_water:
		return null

	surface_tool.generate_normals()
	return surface_tool.commit()


static func _add_flat_polygon(
	surface_tool: SurfaceTool,
	vertices: PackedVector2Array,
	height: float,
	color: Color
) -> void:
	if vertices.size() < 3:
		return

	var center := Vector2.ZERO
	for v in vertices:
		center += v
	center /= vertices.size()

	for i in vertices.size():
		var p0 := vertices[i]
		var p1 := vertices[(i + 1) % vertices.size()]
		_add_flat_triangle_3d(surface_tool, center, p0, p1, height, color)


static func _add_flat_triangle_3d(
	surface_tool: SurfaceTool,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	height: float,
	color: Color
) -> void:
	var v0 := Vector3(p0.x, height, p0.y)
	var v1 := Vector3(p1.x, height, p1.y)
	var v2 := Vector3(p2.x, height, p2.y)

	surface_tool.set_color(color)
	surface_tool.add_vertex(v0)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v1)
	surface_tool.set_color(color)
	surface_tool.add_vertex(v2)


## Add a junction polygon (where 3+ territories meet) using fan triangulation
static func _add_junction_polygon(
	surface_tool: SurfaceTool,
	vertices: PackedVector2Array,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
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
		_add_path_triangle_3d(
			surface_tool,
			center,
			p0,
			p1,
			color,
			noise,
			height_scale,
			lake_offset_polygons,
			height_overrides
		)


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
	edge_subdivisions: Dictionary,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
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

	if points_a.size() < 2 or points_b.size() < 2:
		return

	_stitch_path_strip(
		surface_tool,
		points_a,
		points_b,
		color,
		noise,
		height_scale,
		lake_offset_polygons,
		height_overrides
	)


## Add a path triangle with height matching the terrain at each vertex
static func _add_path_triangle_3d(
	surface_tool: SurfaceTool,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
) -> void:
	# Use same height calculation as territories - this ensures vertices match exactly
	var v0 := Vector3(p0.x, _get_height_with_overrides(p0, noise, height_scale, lake_offset_polygons, height_overrides), p0.y)
	var v1 := Vector3(p1.x, _get_height_with_overrides(p1, noise, height_scale, lake_offset_polygons, height_overrides), p1.y)
	var v2 := Vector3(p2.x, _get_height_with_overrides(p2, noise, height_scale, lake_offset_polygons, height_overrides), p2.y)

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
	height_scale: float,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
) -> void:
	# CCW winding order when viewed from above (Y+)
	_add_path_triangle_3d(
		surface_tool,
		a_start,
		b_start,
		a_end,
		color,
		noise,
		height_scale,
		lake_offset_polygons,
		height_overrides
	)
	_add_path_triangle_3d(
		surface_tool,
		a_end,
		b_start,
		b_end,
		color,
		noise,
		height_scale,
		lake_offset_polygons,
		height_overrides
	)


static func _stitch_path_strip(
	surface_tool: SurfaceTool,
	points_a: Array[Vector2],
	points_b: Array[Vector2],
	color: Color,
	noise: FastNoiseLite,
	height_scale: float,
	lake_offset_polygons: Array[Dictionary],
	height_overrides: Dictionary
) -> void:
	var table_a := _build_distance_table(points_a)
	var table_b := _build_distance_table(points_b)
	var total_a: float = table_a["total"]
	var total_b: float = table_b["total"]
	var dist_a: Array = table_a["distances"]
	var dist_b: Array = table_b["distances"]

	var i := 0
	var j := 0
	var max_i := points_a.size() - 1
	var max_j := points_b.size() - 1
	var epsilon := 0.0001

	while i < max_i or j < max_j:
		var a_curr := points_a[i]
		var b_curr := points_b[j]

		var a_next_t := 1.0
		var b_next_t := 1.0
		if i < max_i and total_a > 0.0:
			a_next_t = dist_a[i + 1] / total_a
		if j < max_j and total_b > 0.0:
			b_next_t = dist_b[j + 1] / total_b

		if i == max_i:
			var b_next := points_b[j + 1]
			_add_path_triangle_3d(
				surface_tool,
				a_curr,
				b_curr,
				b_next,
				color,
				noise,
				height_scale,
				lake_offset_polygons,
				height_overrides
			)
			j += 1
		elif j == max_j:
			var a_next := points_a[i + 1]
			_add_path_triangle_3d(
				surface_tool,
				a_curr,
				b_curr,
				a_next,
				color,
				noise,
				height_scale,
				lake_offset_polygons,
				height_overrides
			)
			i += 1
		elif absf(a_next_t - b_next_t) <= epsilon:
			var a_next := points_a[i + 1]
			var b_next := points_b[j + 1]
			_add_path_triangle_3d(
				surface_tool,
				a_curr,
				b_curr,
				a_next,
				color,
				noise,
				height_scale,
				lake_offset_polygons,
				height_overrides
			)
			_add_path_triangle_3d(
				surface_tool,
				a_next,
				b_curr,
				b_next,
				color,
				noise,
				height_scale,
				lake_offset_polygons,
				height_overrides
			)
			i += 1
			j += 1
		elif a_next_t < b_next_t:
			var a_next := points_a[i + 1]
			_add_path_triangle_3d(
				surface_tool,
				a_curr,
				b_curr,
				a_next,
				color,
				noise,
				height_scale,
				lake_offset_polygons,
				height_overrides
			)
			i += 1
		else:
			var b_next := points_b[j + 1]
			_add_path_triangle_3d(
				surface_tool,
				a_curr,
				b_curr,
				b_next,
				color,
				noise,
				height_scale,
				lake_offset_polygons,
				height_overrides
			)
			j += 1


static func _resample_edge_points(points: Array[Vector2], target_count: int) -> Array[Vector2]:
	if points.size() <= 1 or target_count <= 1:
		return points
	if points.size() == target_count:
		return points

	var distances: Array[float] = []
	distances.resize(points.size())
	distances[0] = 0.0

	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
		distances[i] = total

	if total <= 0.000001:
		var result: Array[Vector2] = []
		for i in range(target_count):
			result.append(points[0])
		return result

	var step := total / float(target_count - 1)
	var result_points: Array[Vector2] = []
	result_points.resize(target_count)

	var segment_idx := 0
	for i in range(target_count):
		var d := step * float(i)
		while segment_idx < distances.size() - 2 and distances[segment_idx + 1] < d:
			segment_idx += 1

		var d0 := distances[segment_idx]
		var d1 := distances[segment_idx + 1]
		var t := 0.0 if d1 <= d0 else (d - d0) / (d1 - d0)
		result_points[i] = points[segment_idx].lerp(points[segment_idx + 1], t)

	return result_points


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

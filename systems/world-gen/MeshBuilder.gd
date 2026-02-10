class_name MeshBuilder
extends RefCounted


## Build a single cell mesh with vertex colors and path distance in UV
static func build_cell_mesh(
	cell: VoronoiSolver.TerritoryCell,
	cell_idx: int,
	edges: Array[BoundaryExtractor.Edge],
	config: PreserveConfig,
	noise: FastNoiseLite
) -> ArrayMesh:
	var polygon := cell.polygon
	if polygon.size() < 3:
		return null

	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	var territory_color := cell.type.color
	var path_half_width := config.path_width * 0.5

	# Get path edges that touch this cell
	var cell_path_edges: Array[BoundaryExtractor.Edge] = []
	for edge in edges:
		if edge.type == BoundaryExtractor.EdgeType.PATH:
			if edge.cell_a_idx == cell_idx or edge.cell_b_idx == cell_idx:
				cell_path_edges.append(edge)

	# Build boundary points with subdivision
	var boundary_points := _build_boundary_points_simple(polygon, config.tessellation_edge_length)

	if boundary_points.size() < 3:
		return null

	# Compute centroid for fan triangulation
	var center := Vector2.ZERO
	for p in boundary_points:
		center += p
	center /= boundary_points.size()

	# Fan triangulation: center to each edge of the subdivided boundary
	for i in boundary_points.size():
		var p0 := boundary_points[i]
		var p1 := boundary_points[(i + 1) % boundary_points.size()]
		_add_triangle_3d_with_path_uv(
			surface_tool,
			center,
			p0,
			p1,
			territory_color,
			path_half_width,
			cell_path_edges,
			noise,
			config.height_scale
		)

	surface_tool.generate_normals()
	return surface_tool.commit()


## Build subdivision points for a polygon's edges.
static func _build_boundary_points_simple(polygon: PackedVector2Array, edge_length: float) -> PackedVector2Array:
	var boundary_points := PackedVector2Array()
	for i in polygon.size():
		var p0 := polygon[i]
		var p1 := polygon[(i + 1) % polygon.size()]

		# Subdivide edge
		var seg_length := p0.distance_to(p1)
		var num_subdivisions := maxi(1, int(seg_length / edge_length))

		for j in range(num_subdivisions):
			var t := float(j) / float(num_subdivisions)
			boundary_points.append(p0.lerp(p1, t))

	return boundary_points


static func _add_triangle_3d_with_path_uv(
	surface_tool: SurfaceTool,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	territory_color: Color,
	path_half_width: float,
	cell_path_edges: Array[BoundaryExtractor.Edge],
	noise: FastNoiseLite,
	height_scale: float
) -> void:
	var v0 := Vector3(p0.x, _get_height(p0, noise, height_scale), p0.y)
	var v1 := Vector3(p1.x, _get_height(p1, noise, height_scale), p1.y)
	var v2 := Vector3(p2.x, _get_height(p2, noise, height_scale), p2.y)

	# Compute normalized path distance for UV (0 = on path center, 1 = at path edge or beyond)
	var uv0 := _get_path_uv(p0, path_half_width, cell_path_edges)
	var uv1 := _get_path_uv(p1, path_half_width, cell_path_edges)
	var uv2 := _get_path_uv(p2, path_half_width, cell_path_edges)

	surface_tool.set_color(territory_color)
	surface_tool.set_uv(uv0)
	surface_tool.add_vertex(v0)
	surface_tool.set_color(territory_color)
	surface_tool.set_uv(uv1)
	surface_tool.add_vertex(v1)
	surface_tool.set_color(territory_color)
	surface_tool.set_uv(uv2)
	surface_tool.add_vertex(v2)


## Returns UV where:
## - UV.x = normalized distance from path (0 = center of path, 1 = edge of path, >1 = outside path)
## - UV.y = world position for texture sampling (using x coord, scaled)
static func _get_path_uv(
	point: Vector2,
	path_half_width: float,
	cell_path_edges: Array[BoundaryExtractor.Edge]
) -> Vector2:
	var min_dist := INF
	if not cell_path_edges.is_empty():
		for edge in cell_path_edges:
			var dist := GeometryUtils.point_to_segment_distance(point, edge.start, edge.end)
			min_dist = minf(min_dist, dist)

	# Normalize distance: 0 at path center, 1 at path edge
	var normalized_dist := 1.0
	if path_half_width > 0.0 and min_dist < INF:
		normalized_dist = min_dist / path_half_width

	# Use world position for texture coordinate (scaled down for reasonable tiling)
	var world_uv := point.x * 0.02

	return Vector2(normalized_dist, world_uv)


static func _get_height(
	point: Vector2,
	noise: FastNoiseLite,
	height_scale: float
) -> float:
	return noise.get_noise_2d(point.x, point.y) * height_scale


static func build_fence_mesh(edges: Array[BoundaryExtractor.Edge], config: PreserveConfig) -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for edge in edges:
		if edge.type != BoundaryExtractor.EdgeType.FENCE:
			continue

		_add_fence_segment(surface_tool, edge.start, edge.end, config.fence_height, config.fence_color)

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

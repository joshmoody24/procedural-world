class_name MeshBuilder
extends RefCounted


## Build a cell mesh with world UVs for shader-based texture blending
static func build_cell_mesh(
	cell: TerritoryCell,
	config: PreserveConfig,
	noise: FastNoiseLite
) -> ArrayMesh:
	var polygon := cell.polygon
	if polygon.size() < 3:
		return null

	var boundary_points := _subdivide_polygon(polygon, config.tessellation_edge_length)

	# Compute centroid
	var center := Vector2.ZERO
	for p in boundary_points:
		center += p
	center /= boundary_points.size()

	# Check if centroid is inside polygon (for concave polygons it might not be)
	var center_inside := Geometry2D.is_point_in_polygon(center, polygon)

	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	if center_inside:
		# Fan triangulation from centroid (works when centroid is inside)
		for i in boundary_points.size():
			var p0 := boundary_points[i]
			var p1 := boundary_points[(i + 1) % boundary_points.size()]
			_add_triangle(surface_tool, center, p0, p1, cell.type.color, noise, config.height_scale)
	else:
		# Ear clipping for severely concave polygons
		var indices := Geometry2D.triangulate_polygon(boundary_points)
		if indices.is_empty():
			return null
		for i in range(0, indices.size(), 3):
			var p0 := boundary_points[indices[i]]
			var p1 := boundary_points[indices[i + 1]]
			var p2 := boundary_points[indices[i + 2]]
			_add_triangle(surface_tool, p0, p1, p2, cell.type.color, noise, config.height_scale)

	surface_tool.generate_normals()
	return surface_tool.commit()


static func _subdivide_polygon(polygon: PackedVector2Array, max_edge_length: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in polygon.size():
		var p0 := polygon[i]
		var p1 := polygon[(i + 1) % polygon.size()]
		var subdivisions := maxi(1, int(p0.distance_to(p1) / max_edge_length))

		for j in subdivisions:
			result.append(p0.lerp(p1, float(j) / float(subdivisions)))

	return result


static func _add_triangle(
	surface_tool: SurfaceTool,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	color: Color,
	noise: FastNoiseLite,
	height_scale: float
) -> void:
	for p in [p0, p1, p2]:
		var height := noise.get_noise_2d(p.x, p.y) * height_scale
		surface_tool.set_color(color)
		surface_tool.set_uv(p)  # World XZ for shader sampling
		surface_tool.add_vertex(Vector3(p.x, height, p.y))


static func build_fence_mesh_from_terrain(
	edges: Array[BoundaryExtractor.Edge],
	config: PreserveConfig,
	terrain_verts: PackedVector3Array
) -> ArrayMesh:
	var fence_edges := edges.filter(func(e): return e.type == BoundaryExtractor.EdgeType.FENCE)
	if fence_edges.is_empty():
		return null

	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for edge in fence_edges:
		# Find terrain vertices nearest to edge endpoints and use their heights
		var start_height := _find_nearest_terrain_height(terrain_verts, edge.start)
		var end_height := _find_nearest_terrain_height(terrain_verts, edge.end)

		_add_fence_segment_at_heights(
			surface_tool,
			edge.start, edge.end,
			start_height, end_height,
			config.fence_height, config.fence_color
		)

	surface_tool.generate_normals()
	return surface_tool.commit()


static func _find_nearest_terrain_height(verts: PackedVector3Array, pos: Vector2) -> float:
	var best_height := 0.0
	var best_dist_sq := INF
	for v in verts:
		var xz := Vector2(v.x, v.z)
		var dist_sq := xz.distance_squared_to(pos)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_height = v.y
	return best_height


static func _add_fence_segment_at_heights(
	surface_tool: SurfaceTool,
	start: Vector2,
	end: Vector2,
	start_ground: float,
	end_ground: float,
	height: float,
	color: Color
) -> void:
	var verts := [
		Vector3(start.x, start_ground, start.y),
		Vector3(start.x, start_ground + height, start.y),
		Vector3(end.x, end_ground + height, end.y),
		Vector3(end.x, end_ground, end.y),
	]

	for idx in [0, 1, 2, 0, 2, 3]:
		surface_tool.set_color(color)
		surface_tool.add_vertex(verts[idx])

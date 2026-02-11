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


static func build_fence_mesh(edges: Array[BoundaryExtractor.Edge], config: PreserveConfig) -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for edge in edges:
		if edge.type == BoundaryExtractor.EdgeType.FENCE:
			_add_fence_segment(surface_tool, edge.start, edge.end, config.fence_height, config.fence_color)

	surface_tool.generate_normals()
	return surface_tool.commit()


static func _add_fence_segment(surface_tool: SurfaceTool, start: Vector2, end: Vector2, height: float, color: Color) -> void:
	var bottom_y := -5.0
	var verts := [
		Vector3(start.x, bottom_y, start.y),
		Vector3(start.x, height, start.y),
		Vector3(end.x, height, end.y),
		Vector3(end.x, bottom_y, end.y),
	]

	for idx in [0, 1, 2, 0, 2, 3]:
		surface_tool.set_color(color)
		surface_tool.add_vertex(verts[idx])

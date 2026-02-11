class_name LakeTerritoryType
extends TerritoryType

@export_group("Water")
@export var surface_offset: float = -0.2
@export var water_color: Color = Color(0.2, 0.4, 0.7, 0.5)
@export var depth_offset: float = -4.0
@export var shore_width: float = 5.0
@export var smooth_iterations: int = 2


func apply_to_cell(mesh_instance: MeshInstance3D, cell: TerritoryCell, _config: PreserveConfig) -> void:
	var mesh := mesh_instance.mesh as ArrayMesh
	if mesh == null:
		return

	# Compute the depression polygon (smoothed and inset from cell boundary)
	var smoothed := GeometryUtils.smooth_polygon(cell.polygon, maxi(0, smooth_iterations))
	var depression_polygon := GeometryUtils.inset_polygon(smoothed, maxf(0.0, shore_width))
	if depression_polygon.size() < 3:
		return

	# Modify terrain mesh to create depression
	var modified_mesh := _apply_depression(mesh, depression_polygon, cell.polygon)
	if modified_mesh:
		mesh_instance.mesh = modified_mesh

	# Create water surface
	var water_mesh_instance := _create_water_surface(cell.polygon, mesh)
	if water_mesh_instance:
		mesh_instance.add_child(water_mesh_instance)


func _apply_depression(mesh: ArrayMesh, depression_polygon: PackedVector2Array, cell_polygon: PackedVector2Array) -> ArrayMesh:
	if mesh.get_surface_count() == 0:
		return null

	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]

	# Modify vertices inside the depression polygon (but also verify they're inside cell boundary)
	var new_vertices := PackedVector3Array()
	new_vertices.resize(vertices.size())

	for i in vertices.size():
		var v := vertices[i]
		var point_2d := Vector2(v.x, v.z)

		# Only lower if inside depression AND well inside cell boundary (not near edges)
		var in_depression := Geometry2D.is_point_in_polygon(point_2d, depression_polygon)
		var dist_to_cell_edge := _distance_to_polygon_boundary(point_2d, cell_polygon)
		var safe_from_edge := dist_to_cell_edge > 1.0  # At least 1m from cell boundary

		if in_depression and safe_from_edge:
			new_vertices[i] = Vector3(v.x, v.y + depth_offset, v.z)
		else:
			new_vertices[i] = v

	# Rebuild mesh with modified vertices
	var new_arrays := []
	new_arrays.resize(Mesh.ARRAY_MAX)
	new_arrays[Mesh.ARRAY_VERTEX] = new_vertices
	new_arrays[Mesh.ARRAY_NORMAL] = normals
	new_arrays[Mesh.ARRAY_COLOR] = colors
	new_arrays[Mesh.ARRAY_TEX_UV] = uvs

	var new_mesh := ArrayMesh.new()
	new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arrays)

	return new_mesh


func _create_water_surface(polygon: PackedVector2Array, terrain_mesh: ArrayMesh) -> MeshInstance3D:
	if polygon.size() < 3:
		return null

	# Find minimum terrain height at polygon boundary for water level
	var min_height := _get_min_boundary_height(polygon, terrain_mesh)
	var water_height := min_height + surface_offset

	# Triangulate polygon (handles concave polygons correctly)
	var indices := Geometry2D.triangulate_polygon(polygon)
	if indices.is_empty():
		return null

	# Build water mesh
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(0, indices.size(), 3):
		var p0 := polygon[indices[i]]
		var p1 := polygon[indices[i + 1]]
		var p2 := polygon[indices[i + 2]]

		surface_tool.set_color(water_color)
		surface_tool.add_vertex(Vector3(p0.x, water_height, p0.y))
		surface_tool.set_color(water_color)
		surface_tool.add_vertex(Vector3(p1.x, water_height, p1.y))
		surface_tool.set_color(water_color)
		surface_tool.add_vertex(Vector3(p2.x, water_height, p2.y))

	surface_tool.generate_normals()

	var water_mesh_instance := MeshInstance3D.new()
	water_mesh_instance.name = "WaterSurface"
	water_mesh_instance.mesh = surface_tool.commit()

	# Create transparent material
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_mesh_instance.material_override = material

	return water_mesh_instance


func _get_min_boundary_height(polygon: PackedVector2Array, terrain_mesh: ArrayMesh) -> float:
	if terrain_mesh.get_surface_count() == 0:
		return 0.0

	var arrays := terrain_mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]

	var min_height := INF

	# Find vertices near the polygon boundary
	for v in vertices:
		var point_2d := Vector2(v.x, v.z)
		var dist_to_boundary := _distance_to_polygon_boundary(point_2d, polygon)
		if dist_to_boundary < 1.0:  # Near boundary
			min_height = minf(min_height, v.y)

	if min_height == INF:
		return 0.0

	return min_height


func _distance_to_polygon_boundary(point: Vector2, polygon: PackedVector2Array) -> float:
	var min_dist := INF
	for i in polygon.size():
		var p0 := polygon[i]
		var p1 := polygon[(i + 1) % polygon.size()]
		var dist := GeometryUtils.point_to_segment_distance(point, p0, p1)
		min_dist = minf(min_dist, dist)
	return min_dist

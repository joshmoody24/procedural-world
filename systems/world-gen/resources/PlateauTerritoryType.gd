class_name PlateauTerritoryType
extends TerritoryType

@export_group("Plateau")
@export var height_offset: float = 25.0  ## height of plateau above ground
@export var cliff_inset: float = 20.0    ## distance from cell edge to cliff base
@export var grass_color: Color = Color(0.33, 0.49, 0.24, 1)


func apply_to_cell(mesh_instance: MeshInstance3D, cell: TerritoryCell, config: PreserveConfig) -> void:
	var mesh := mesh_instance.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return

	var old_verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if old_verts.is_empty():
		return

	var boundary := MeshBuilder._subdivide_polygon(cell.polygon, config.tessellation_edge_length)
	if boundary.size() < 3:
		return

	# Use Clipper (via Geometry2D) for robust polygon offset — handles sharp corners
	var offset_results := Geometry2D.offset_polygon(cell.polygon, -cliff_inset)
	if offset_results.is_empty():
		return
	# Pick the largest polygon if the offset splits the shape
	var offset_poly: PackedVector2Array = offset_results[0]
	for p in offset_results:
		if p.size() > offset_poly.size():
			offset_poly = p
	if offset_poly.size() < 3:
		return

	# Project each boundary vertex onto the offset polygon for 1:1 quad strip mapping
	var cliff_ring := PackedVector2Array()
	for p in boundary:
		cliff_ring.append(_nearest_point_on_polygon(p, offset_poly))

	var centroid := Vector2.ZERO
	for p in boundary:
		centroid += p
	centroid /= boundary.size()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Ground area: boundary → cliff_ring (ground height, grass color)
	_build_quad_strip(st, boundary, cliff_ring, old_verts, grass_color)

	# Cliff walls: vertical quads at cliff_ring
	_build_cliff_walls(st, cliff_ring, old_verts, cell.type.color)

	# Plateau top: fan from centroid to cliff_ring at raised height
	_build_plateau_top(st, cliff_ring, centroid, old_verts, cell.type.color)

	st.generate_normals()
	var new_mesh := st.commit()
	if new_mesh:
		mesh_instance.mesh = new_mesh


func _build_quad_strip(
	st: SurfaceTool,
	outer: PackedVector2Array,
	inner: PackedVector2Array,
	old_verts: PackedVector3Array,
	color: Color
) -> void:
	for i in outer.size():
		var o0 := outer[i]
		var o1 := outer[(i + 1) % outer.size()]
		var i0 := inner[i]
		var i1 := inner[(i + 1) % inner.size()]

		var ho0 := _sample_terrain_height(old_verts, o0)
		var ho1 := _sample_terrain_height(old_verts, o1)
		var hi0 := _sample_terrain_height(old_verts, i0)
		var hi1 := _sample_terrain_height(old_verts, i1)

		_add_vertex(st, o0, ho0, color)
		_add_vertex(st, o1, ho1, color)
		_add_vertex(st, i1, hi1, color)

		_add_vertex(st, o0, ho0, color)
		_add_vertex(st, i1, hi1, color)
		_add_vertex(st, i0, hi0, color)


func _build_cliff_walls(
	st: SurfaceTool,
	inner: PackedVector2Array,
	old_verts: PackedVector3Array,
	color: Color
) -> void:
	for i in inner.size():
		var p0 := inner[i]
		var p1 := inner[(i + 1) % inner.size()]

		var h0_base := _sample_terrain_height(old_verts, p0)
		var h1_base := _sample_terrain_height(old_verts, p1)
		var h0_top := h0_base + height_offset
		var h1_top := h1_base + height_offset

		_add_vertex(st, p0, h0_base, color)
		_add_vertex(st, p1, h1_top, color)
		_add_vertex(st, p0, h0_top, color)

		_add_vertex(st, p0, h0_base, color)
		_add_vertex(st, p1, h1_base, color)
		_add_vertex(st, p1, h1_top, color)


func _build_plateau_top(
	st: SurfaceTool,
	inner: PackedVector2Array,
	centroid: Vector2,
	old_verts: PackedVector3Array,
	color: Color
) -> void:
	var center_h := _sample_terrain_height(old_verts, centroid) + height_offset

	for i in inner.size():
		var p0 := inner[i]
		var p1 := inner[(i + 1) % inner.size()]

		var h0 := _sample_terrain_height(old_verts, p0) + height_offset
		var h1 := _sample_terrain_height(old_verts, p1) + height_offset

		_add_vertex(st, centroid, center_h, color)
		_add_vertex(st, p0, h0, color)
		_add_vertex(st, p1, h1, color)


static func _nearest_point_on_polygon(point: Vector2, polygon: PackedVector2Array) -> Vector2:
	var best_point := polygon[0]
	var best_dist_sq := INF
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var ab := b - a
		var len_sq := ab.length_squared()
		var closest: Vector2
		if len_sq <= 0.000001:
			closest = a
		else:
			var t := clampf((point - a).dot(ab) / len_sq, 0.0, 1.0)
			closest = a + ab * t
		var dist_sq := point.distance_squared_to(closest)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_point = closest
	return best_point


func _add_vertex(st: SurfaceTool, xz: Vector2, height: float, color: Color) -> void:
	st.set_color(color)
	st.set_uv(xz)
	st.add_vertex(Vector3(xz.x, height, xz.y))


static func _sample_terrain_height(vertices: PackedVector3Array, xz: Vector2) -> float:
	for i in range(0, vertices.size(), 3):
		var v0 := vertices[i]
		var v1 := vertices[i + 1]
		var v2 := vertices[i + 2]

		var a := Vector2(v0.x, v0.z)
		var b := Vector2(v1.x, v1.z)
		var c := Vector2(v2.x, v2.z)

		var bary := _barycentric(xz, a, b, c)
		if bary.x >= -0.01 and bary.y >= -0.01 and bary.z >= -0.01:
			return v0.y * bary.x + v1.y * bary.y + v2.y * bary.z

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
		return Vector3(-1.0, -1.0, -1.0)
	inv_denom = 1.0 / inv_denom

	var u := (dot11 * dot02 - dot01 * dot12) * inv_denom
	var v := (dot00 * dot12 - dot01 * dot02) * inv_denom
	return Vector3(1.0 - u - v, v, u)

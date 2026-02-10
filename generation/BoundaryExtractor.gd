class_name BoundaryExtractor
extends RefCounted

class PathSegment:
	var start: Vector2
	var end: Vector2
	var territory_a: TerritoryType  # May be null for fence edges
	var territory_b: TerritoryType  # May be null for fence edges
	var is_fence_edge: bool

	func _init(p_start: Vector2, p_end: Vector2, p_type_a: TerritoryType, p_type_b: TerritoryType, p_is_fence: bool) -> void:
		start = p_start
		end = p_end
		territory_a = p_type_a
		territory_b = p_type_b
		is_fence_edge = p_is_fence


class PathPolygon:
	# Store indices instead of vertices to ensure exact matching with edge_subdivisions
	var cell_a_idx: int      # Index of first adjacent inset cell
	var edge_a_idx: int      # Edge index in cell A's polygon
	var cell_b_idx: int      # Index of second adjacent inset cell
	var edge_b_idx: int      # Edge index in cell B's polygon
	var territory_a: TerritoryType
	var territory_b: TerritoryType

	func _init(p_cell_a: int, p_edge_a: int, p_cell_b: int, p_edge_b: int, p_type_a: TerritoryType, p_type_b: TerritoryType) -> void:
		cell_a_idx = p_cell_a
		edge_a_idx = p_edge_a
		cell_b_idx = p_cell_b
		edge_b_idx = p_edge_b
		territory_a = p_type_a
		territory_b = p_type_b


class JunctionPolygon:
	# Polygon filling the gap at a junction where 3+ territories meet
	var vertices: PackedVector2Array  # Inset vertices forming the junction polygon

	func _init(p_vertices: PackedVector2Array) -> void:
		vertices = p_vertices


class InsetResult:
	var inset_cells: Array[VoronoiSolver.TerritoryCell]  # Territories with inset polygons
	var path_polygons: Array[PathPolygon]                 # Path quad polygons
	var junction_polygons: Array[JunctionPolygon]         # Junction fill polygons


class _Edge:
	var start: Vector2
	var end: Vector2
	var territory: TerritoryType

	func _init(p_start: Vector2, p_end: Vector2, p_territory: TerritoryType) -> void:
		start = p_start
		end = p_end
		territory = p_territory

	func get_key() -> String:
		# Canonical key: sort points so (A,B) and (B,A) hash the same
		# Uses reduced precision to handle floating point differences
		var p1 := start
		var p2 := end
		if p1.x > p2.x or (is_equal_approx(p1.x, p2.x) and p1.y > p2.y):
			var temp := p1
			p1 = p2
			p2 = temp
		return "%.1f,%.1f-%.1f,%.1f" % [p1.x, p1.y, p2.x, p2.y]


static func extract_boundaries(cells: Array[VoronoiSolver.TerritoryCell]) -> Array[PathSegment]:
	# Collect all edges with their owning territories
	var edge_map := {}  # key -> Array[_Edge]

	for cell in cells:
		var polygon := cell.polygon
		for i in polygon.size():
			var start := polygon[i]
			var end := polygon[(i + 1) % polygon.size()]
			var edge := _Edge.new(start, end, cell.type)
			var key := edge.get_key()

			if not edge_map.has(key):
				edge_map[key] = []
			edge_map[key].append(edge)

	# Process edges: shared edges become internal paths, unique edges are fence
	var segments: Array[PathSegment] = []

	for key in edge_map:
		var edges: Array = edge_map[key]

		if edges.size() == 1:
			# Unique edge = fence boundary
			var edge: _Edge = edges[0]
			segments.append(PathSegment.new(edge.start, edge.end, edge.territory, null, true))
		elif edges.size() == 2:
			# Shared edge = internal boundary between two territories
			var edge_a: _Edge = edges[0]
			var edge_b: _Edge = edges[1]
			# Only create one segment (they share the same geometry)
			segments.append(PathSegment.new(edge_a.start, edge_a.end, edge_a.territory, edge_b.territory, false))
		# edges.size() > 2 would be weird, ignore

	return segments


static func get_internal_paths(segments: Array[PathSegment]) -> Array[PathSegment]:
	var result: Array[PathSegment] = []
	for seg in segments:
		if not seg.is_fence_edge:
			result.append(seg)
	return result


static func get_fence_edges(segments: Array[PathSegment]) -> Array[PathSegment]:
	var result: Array[PathSegment] = []
	for seg in segments:
		if seg.is_fence_edge:
			result.append(seg)
	return result


## Compute inset territories and path polygons with perfect vertex alignment
static func compute_inset_and_paths(
	cells: Array[VoronoiSolver.TerritoryCell],
	path_width: float
) -> InsetResult:
	var result := InsetResult.new()
	result.inset_cells = []
	result.path_polygons = []
	result.junction_polygons = []

	if cells.is_empty():
		return result

	# Step 1: Build edge map to identify internal vs fence edges
	var edge_map := _build_edge_map(cells)

	# Step 2: For each cell, determine which edges are internal and compute inset polygon
	var cell_inset_data: Array[Dictionary] = []  # Stores original polygon, inset polygon, and edge info per cell

	for cell_idx in cells.size():
		var cell := cells[cell_idx]
		var polygon := cell.polygon
		var n := polygon.size()

		# Classify each edge as internal or fence
		var edge_is_internal: Array[bool] = []
		var edge_neighbors: Array[int] = []  # Index of neighbor cell (-1 for fence)

		for i in n:
			var start := polygon[i]
			var end := polygon[(i + 1) % n]
			var key := _canonical_edge_key(start, end)
			var edge_info: Array = edge_map.get(key, [])

			var is_internal := false
			var neighbor_idx := -1

			if edge_info.size() == 2:
				# Find the neighbor (the other cell that shares this edge)
				is_internal = true
				for info in edge_info:
					if info["cell_idx"] != cell_idx:
						neighbor_idx = info["cell_idx"]
						break

			edge_is_internal.append(is_internal)
			edge_neighbors.append(neighbor_idx)

		# Compute the inset polygon
		var inset_polygon := _compute_inset_polygon(polygon, edge_is_internal, path_width)

		# Store data for path generation
		cell_inset_data.append({
			"original": polygon,
			"inset": inset_polygon,
			"edge_is_internal": edge_is_internal,
			"edge_neighbors": edge_neighbors,
			"type": cell.type,
			"point": cell.point
		})

		# Create inset cell
		var inset_cell := VoronoiSolver.TerritoryCell.new(cell.point, inset_polygon, cell.type)
		result.inset_cells.append(inset_cell)

	# Step 3: Create path polygons for internal edges
	var processed_edges := {}  # Track which edges we've already created paths for

	for cell_idx in cells.size():
		var data: Dictionary = cell_inset_data[cell_idx]
		var original: PackedVector2Array = data["original"]
		var inset: PackedVector2Array = data["inset"]
		var edge_is_internal: Array = data["edge_is_internal"]
		var edge_neighbors: Array = data["edge_neighbors"]
		var type_a: TerritoryType = data["type"]
		var n := original.size()

		for i in n:
			if not edge_is_internal[i]:
				continue  # Skip fence edges

			var neighbor_idx: int = edge_neighbors[i]
			if neighbor_idx < 0:
				continue

			# Create canonical key to avoid duplicate paths
			var edge_key := _canonical_edge_key(original[i], original[(i + 1) % n])
			if processed_edges.has(edge_key):
				continue
			processed_edges[edge_key] = true

			# Get the neighbor's data
			var neighbor_data: Dictionary = cell_inset_data[neighbor_idx]
			var neighbor_original: PackedVector2Array = neighbor_data["original"]
			var neighbor_inset: PackedVector2Array = neighbor_data["inset"]
			var type_b: TerritoryType = neighbor_data["type"]

			# Find the corresponding edge in neighbor's polygon
			var neighbor_edge_idx := _find_matching_edge(
				original[i], original[(i + 1) % n],
				neighbor_original
			)

			if neighbor_edge_idx < 0:
				continue  # Edge not found (shouldn't happen)

			# Store the cell and edge indices for the path
			# MeshBuilder will look up actual vertices from inset_cells to ensure exact matching
			result.path_polygons.append(PathPolygon.new(
				cell_idx, i,              # Cell A and its edge index
				neighbor_idx, neighbor_edge_idx,  # Cell B and its edge index
				type_a, type_b
			))

	# Step 4: Create junction polygons where 3+ territories meet
	# Build vertex map: which cells share each vertex
	var vertex_map := _build_vertex_map(cells)

	for vertex_key in vertex_map:
		var vertex_info: Array = vertex_map[vertex_key]
		if vertex_info.size() < 3:
			continue  # Not a junction (only 2 cells meet here, or it's on the fence)

		# Check if this is an internal junction (not on the fence)
		# A fence vertex would have at least one cell with a fence edge at this vertex
		var is_internal_junction := true
		for info in vertex_info:
			var cell_idx: int = info["cell_idx"]
			var vert_idx: int = info["vert_idx"]
			var data: Dictionary = cell_inset_data[cell_idx]
			var edge_is_internal: Array = data["edge_is_internal"]
			var n: int = data["original"].size()

			# Check edges before and after this vertex
			var prev_edge_idx := (vert_idx - 1 + n) % n
			if not edge_is_internal[prev_edge_idx] or not edge_is_internal[vert_idx]:
				is_internal_junction = false
				break

		if not is_internal_junction:
			continue

		# Collect the inset vertices from each cell at this junction
		# Sort them by angle around the original vertex to form a proper polygon
		var original_vertex: Vector2 = vertex_info[0]["position"]
		var inset_vertices: Array[Dictionary] = []

		for info in vertex_info:
			var cell_idx: int = info["cell_idx"]
			var vert_idx: int = info["vert_idx"]
			var data: Dictionary = cell_inset_data[cell_idx]
			var inset_vert: Vector2 = data["inset"][vert_idx]

			# Calculate angle from original vertex to inset vertex
			var angle := (inset_vert - original_vertex).angle()
			inset_vertices.append({"vertex": inset_vert, "angle": angle})

		# Sort by angle to get correct winding order
		inset_vertices.sort_custom(func(a, b): return a["angle"] < b["angle"])

		# Create the junction polygon
		var junction_verts := PackedVector2Array()
		for vert_data in inset_vertices:
			junction_verts.append(vert_data["vertex"])

		if junction_verts.size() >= 3:
			result.junction_polygons.append(JunctionPolygon.new(junction_verts))

	return result


## Build a map of all edges to their owning cells
static func _build_edge_map(cells: Array[VoronoiSolver.TerritoryCell]) -> Dictionary:
	var edge_map := {}  # key -> Array of {cell_idx, edge_idx}

	for cell_idx in cells.size():
		var polygon := cells[cell_idx].polygon
		for i in polygon.size():
			var start := polygon[i]
			var end := polygon[(i + 1) % polygon.size()]
			var key := _canonical_edge_key(start, end)

			if not edge_map.has(key):
				edge_map[key] = []
			edge_map[key].append({"cell_idx": cell_idx, "edge_idx": i})

	return edge_map


## Build a map of vertices to their owning cells (for junction detection)
static func _build_vertex_map(cells: Array[VoronoiSolver.TerritoryCell]) -> Dictionary:
	var vertex_map := {}  # key -> Array of {cell_idx, vert_idx, position}

	for cell_idx in cells.size():
		var polygon := cells[cell_idx].polygon
		for i in polygon.size():
			var vertex := polygon[i]
			var key := _vertex_key(vertex)

			if not vertex_map.has(key):
				vertex_map[key] = []
			vertex_map[key].append({"cell_idx": cell_idx, "vert_idx": i, "position": vertex})

	return vertex_map


## Create canonical vertex key with reduced precision for floating point tolerance
static func _vertex_key(v: Vector2) -> String:
	return "%.1f,%.1f" % [v.x, v.y]


## Create canonical edge key so (A,B) and (B,A) map to the same edge
## Uses reduced precision (%.1f) to handle floating point differences in Voronoi computation
static func _canonical_edge_key(p1: Vector2, p2: Vector2) -> String:
	if p1.x > p2.x or (is_equal_approx(p1.x, p2.x) and p1.y > p2.y):
		var temp := p1
		p1 = p2
		p2 = temp
	return "%.1f,%.1f-%.1f,%.1f" % [p1.x, p1.y, p2.x, p2.y]


## Compute the inset polygon by offsetting internal edges inward
static func _compute_inset_polygon(
	polygon: PackedVector2Array,
	edge_is_internal: Array,
	path_width: float
) -> PackedVector2Array:
	var n := polygon.size()
	if n < 3:
		return polygon

	var result := PackedVector2Array()
	var half_width := path_width * 0.5

	# Compute polygon centroid for determining inward direction
	var centroid := _polygon_centroid(polygon)

	for i in n:
		var prev := polygon[(i - 1 + n) % n]
		var curr := polygon[i]
		var next := polygon[(i + 1) % n]

		var edge_prev_internal: bool = edge_is_internal[(i - 1 + n) % n]
		var edge_next_internal: bool = edge_is_internal[i]

		# Compute inset lines for both edges meeting at this vertex
		var line_prev := _get_inset_line(prev, curr, half_width if edge_prev_internal else 0.0, centroid)
		var line_next := _get_inset_line(curr, next, half_width if edge_next_internal else 0.0, centroid)

		# New vertex = intersection of the two inset lines
		var new_vertex := _line_intersection(line_prev, line_next)
		result.append(new_vertex)

	return result


## Get the inset line for an edge
static func _get_inset_line(p1: Vector2, p2: Vector2, offset: float, centroid: Vector2) -> Dictionary:
	var dir := (p2 - p1).normalized()
	var normal := Vector2(-dir.y, dir.x)  # Perpendicular (90 degrees CCW)

	# Determine which way is "inward" (toward polygon interior/centroid)
	var mid := (p1 + p2) * 0.5
	if (centroid - mid).dot(normal) < 0:
		normal = -normal

	# Offset point along inward normal
	var offset_point := p1 + normal * offset
	return {"point": offset_point, "direction": dir}


## Compute intersection of two lines
static func _line_intersection(line_a: Dictionary, line_b: Dictionary) -> Vector2:
	var p1: Vector2 = line_a["point"]
	var d1: Vector2 = line_a["direction"]
	var p2: Vector2 = line_b["point"]
	var d2: Vector2 = line_b["direction"]

	var cross := d1.x * d2.y - d1.y * d2.x
	if abs(cross) < 0.0001:
		return p1  # Parallel lines, use p1 as fallback

	var t := ((p2.x - p1.x) * d2.y - (p2.y - p1.y) * d2.x) / cross
	return p1 + d1 * t


## Compute polygon centroid
static func _polygon_centroid(polygon: PackedVector2Array) -> Vector2:
	var center := Vector2.ZERO
	for p in polygon:
		center += p
	return center / polygon.size()


## Find the index of the edge in target_polygon that matches (start, end)
## For Voronoi cells, shared edges are always in opposite winding directions
static func _find_matching_edge(start: Vector2, end: Vector2, target_polygon: PackedVector2Array) -> int:
	var n := target_polygon.size()
	var tolerance := 1.0  # Generous tolerance for floating point Voronoi vertices

	for i in n:
		var t_start := target_polygon[i]
		var t_end := target_polygon[(i + 1) % n]

		# Check if edges match in reverse order (neighbor sees edge from other side)
		# This is the expected case for Voronoi cell edges
		if (start.distance_to(t_end) < tolerance and end.distance_to(t_start) < tolerance):
			return i

	return -1

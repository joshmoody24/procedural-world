class_name BoundaryExtractor
extends RefCounted

enum EdgeType { FENCE, PATH, BOUNDARY_ONLY }

class Edge:
	var start: Vector2
	var end: Vector2
	var type: EdgeType
	var cell_a_idx: int  # -1 for fence edges
	var cell_b_idx: int  # -1 for fence edges
	var territory_a: TerritoryType  # May be null for fence edges
	var territory_b: TerritoryType  # May be null for fence edges

	func _init(
		p_start: Vector2,
		p_end: Vector2,
		p_type: EdgeType,
		p_cell_a: int,
		p_cell_b: int,
		p_type_a: TerritoryType,
		p_type_b: TerritoryType
	) -> void:
		start = p_start
		end = p_end
		type = p_type
		cell_a_idx = p_cell_a
		cell_b_idx = p_cell_b
		territory_a = p_type_a
		territory_b = p_type_b


class _EdgeInfo:
	var start: Vector2
	var end: Vector2
	var cell_idx: int
	var territory: TerritoryType

	func _init(p_start: Vector2, p_end: Vector2, p_cell_idx: int, p_territory: TerritoryType) -> void:
		start = p_start
		end = p_end
		cell_idx = p_cell_idx
		territory = p_territory

	func get_key() -> String:
		return GeometryUtils.edge_key(start, end)


static func extract_boundaries(cells: Array[VoronoiSolver.TerritoryCell]) -> Array[Edge]:
	# Collect all edges with their owning cells
	var edge_map := {}  # key -> Array[_EdgeInfo]

	for cell_idx in cells.size():
		var cell := cells[cell_idx]
		var polygon := cell.polygon
		for i in polygon.size():
			var start := polygon[i]
			var end := polygon[(i + 1) % polygon.size()]
			var edge_info := _EdgeInfo.new(start, end, cell_idx, cell.type)
			var key := edge_info.get_key()

			if not edge_map.has(key):
				edge_map[key] = []
			edge_map[key].append(edge_info)

	# Process edges: shared edges become paths, unique edges are fence
	var edges: Array[Edge] = []

	# Track which cells touch the fence
	var fence_adjacent_cells := {}

	for key in edge_map:
		var edge_infos: Array = edge_map[key]

		if edge_infos.size() == 1:
			# Unique edge = fence boundary
			var info: _EdgeInfo = edge_infos[0]
			fence_adjacent_cells[info.cell_idx] = true
			edges.append(Edge.new(
				info.start,
				info.end,
				EdgeType.FENCE,
				info.cell_idx,
				-1,
				info.territory,
				null
			))
		elif edge_infos.size() == 2:
			# Shared edge = internal path between two territories
			var info_a: _EdgeInfo = edge_infos[0]
			var info_b: _EdgeInfo = edge_infos[1]
			edges.append(Edge.new(
				info_a.start,
				info_a.end,
				EdgeType.PATH,
				info_a.cell_idx,
				info_b.cell_idx,
				info_a.territory,
				info_b.territory
			))
		# edges.size() > 2 would be weird, ignore

	# Downgrade PATH edges where both cells touch fence
	for edge in edges:
		if edge.type == EdgeType.PATH:
			if fence_adjacent_cells.has(edge.cell_a_idx) and fence_adjacent_cells.has(edge.cell_b_idx):
				edge.type = EdgeType.BOUNDARY_ONLY

	return edges

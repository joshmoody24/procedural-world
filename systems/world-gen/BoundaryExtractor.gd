class_name BoundaryExtractor
extends RefCounted

enum EdgeType { FENCE, PATH, BOUNDARY_ONLY }

class Edge:
	var start: Vector2
	var end: Vector2
	var type: EdgeType
	var cell_a: TerritoryCell  # null for fence edges on the outside
	var cell_b: TerritoryCell  # null for fence edges

	func _init(
		p_start: Vector2,
		p_end: Vector2,
		p_type: EdgeType,
		p_cell_a: TerritoryCell,
		p_cell_b: TerritoryCell
	) -> void:
		start = p_start
		end = p_end
		type = p_type
		cell_a = p_cell_a
		cell_b = p_cell_b


static func extract_boundaries(cells: Array[TerritoryCell]) -> Array[Edge]:
	# key -> { start, end, cells[] }
	var edge_map: Dictionary[String, Dictionary] = {}

	for cell in cells:
		for i in cell.polygon.size():
			var start := cell.polygon[i]
			var end := cell.polygon[(i + 1) % cell.polygon.size()]
			var key := GeometryUtils.edge_key(start, end)

			if not edge_map.has(key):
				edge_map[key] = { "start": start, "end": end, "cells": [] }
			edge_map[key]["cells"].append(cell)

	# Build edges and track fence-adjacent cells
	var edges: Array[Edge] = []
	var fence_adjacent_cells := {}

	for data in edge_map.values():
		var edge_cells: Array = data["cells"]

		if edge_cells.size() == 1:
			# unique edge = fence boundary
			fence_adjacent_cells[edge_cells[0].get_instance_id()] = true
			edges.append(Edge.new(data["start"], data["end"], EdgeType.FENCE, edge_cells[0], null))
		elif edge_cells.size() == 2:
			# shared edge = path between two cells
			edges.append(Edge.new(data["start"], data["end"], EdgeType.PATH, edge_cells[0], edge_cells[1]))

	# downgrade PATH edges where both cells touch fence
	for edge in edges:
		if edge.type == EdgeType.PATH:
			var a_touches := fence_adjacent_cells.has(edge.cell_a.get_instance_id())
			var b_touches := fence_adjacent_cells.has(edge.cell_b.get_instance_id())
			if a_touches and b_touches:
				edge.type = EdgeType.BOUNDARY_ONLY

	return edges

class_name BoundaryExtractor
extends RefCounted

enum EdgeType { FENCE, PATH, BOUNDARY_ONLY }

class Edge:
	var start: Vector2
	var end: Vector2
	var type: EdgeType
	var cell_a: TerritoryCell
	var cell_b: TerritoryCell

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


static func extract_boundaries(cells: Array[TerritoryCell], boundary_type: TerritoryType) -> Array[Edge]:
	var edge_map: Dictionary[String, Dictionary] = {}

	for cell in cells:
		for i in cell.polygon.size():
			var start := cell.polygon[i]
			var end := cell.polygon[(i + 1) % cell.polygon.size()]
			var key := GeometryUtils.edge_key(start, end)

			if not edge_map.has(key):
				edge_map[key] = { "start": start, "end": end, "cells": [] }
			edge_map[key]["cells"].append(cell)

	var edges: Array[Edge] = []

	for data in edge_map.values():
		var edge_cells: Array = data["cells"]

		if edge_cells.size() == 1:
			# World boundary edge (on the square) — not visible
			edges.append(Edge.new(data["start"], data["end"], EdgeType.BOUNDARY_ONLY, edge_cells[0], null))
		elif edge_cells.size() == 2:
			var a_is_boundary: bool = edge_cells[0].type == boundary_type
			var b_is_boundary: bool = edge_cells[1].type == boundary_type

			if a_is_boundary != b_is_boundary:
				# One boundary, one interior = FENCE
				edges.append(Edge.new(data["start"], data["end"], EdgeType.FENCE, edge_cells[0], edge_cells[1]))
			elif a_is_boundary and b_is_boundary:
				# Both boundary = not visible
				edges.append(Edge.new(data["start"], data["end"], EdgeType.BOUNDARY_ONLY, edge_cells[0], edge_cells[1]))
			else:
				# Neither boundary = PATH
				edges.append(Edge.new(data["start"], data["end"], EdgeType.PATH, edge_cells[0], edge_cells[1]))

	return edges

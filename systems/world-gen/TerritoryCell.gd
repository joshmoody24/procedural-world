class_name TerritoryCell
extends RefCounted

var point: Vector2
var polygon: PackedVector2Array
var type: TerritoryType


func _init(p_point: Vector2, p_polygon: PackedVector2Array, p_type: TerritoryType) -> void:
	point = p_point
	polygon = p_polygon
	type = p_type

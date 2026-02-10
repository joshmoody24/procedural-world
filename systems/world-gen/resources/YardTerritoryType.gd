class_name YardTerritoryType
extends TerritoryType

const MIN_EDGE_LENGTH := 10.0  # meters


func generate_candidate_position(context: PlacementContext) -> Vector2:
	# Find long flat edges (> MIN_EDGE_LENGTH)
	var long_edges := []
	for i in context.fence_polygon.size():
		var p0 := context.fence_polygon[i]
		var p1 := context.fence_polygon[(i + 1) % context.fence_polygon.size()]
		if p0.distance_to(p1) >= MIN_EDGE_LENGTH:
			long_edges.append([p0, p1])

	if long_edges.is_empty():
		return super.generate_candidate_position(context)  # fallback

	# Pick random long edge
	var edge: Array = long_edges[context.rng.randi() % long_edges.size()]
	var p0: Vector2 = edge[0]
	var p1: Vector2 = edge[1]

	# Use midpoint of the edge
	var edge_midpoint := (p0 + p1) * 0.5

	# Compute inward direction
	var edge_dir := (p1 - p0).normalized()
	var inward := Vector2(-edge_dir.y, edge_dir.x)

	# Ensure inward points toward center
	var center := Vector2.ZERO
	for p in context.fence_polygon:
		center += p
	center /= context.fence_polygon.size()
	if inward.dot(center - edge_midpoint) < 0:
		inward = -inward

	# Offset by half exclusion_radius
	return edge_midpoint + inward * exclusion_radius * 0.5

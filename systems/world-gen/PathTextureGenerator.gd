class_name PathTextureGenerator
extends RefCounted

## Generates a path distance texture.
## R channel = normalized distance to nearest path (0 = on path, 1 = far from path)


static func generate(
	edges: Array[BoundaryExtractor.Edge],
	bounds_min: Vector2,
	bounds_max: Vector2,
	resolution: int = 512,
	max_distance: float = 50.0
) -> ImageTexture:
	var path_edges := edges.filter(func(e): return e.type == BoundaryExtractor.EdgeType.PATH)
	if path_edges.is_empty():
		var image := Image.create(resolution, resolution, false, Image.FORMAT_R8)
		image.fill(Color(1, 1, 1, 1))
		return ImageTexture.create_from_image(image)

	var size_world := bounds_max - bounds_min
	var pixel_size := size_world / float(resolution)

	# Start with max distance everywhere
	var distances := PackedFloat32Array()
	distances.resize(resolution * resolution)
	distances.fill(max_distance)

	# For each edge, update distances in its bounding box + max_distance margin
	for edge in path_edges:
		var edge_min: Vector2 = edge.start.min(edge.end) - Vector2(max_distance, max_distance)
		var edge_max: Vector2 = edge.start.max(edge.end) + Vector2(max_distance, max_distance)

		# Convert to pixel coords
		var px_min := Vector2i(((edge_min - bounds_min) / size_world * resolution).floor()).clampi(0, resolution - 1)
		var px_max := Vector2i(((edge_max - bounds_min) / size_world * resolution).ceil()).clampi(0, resolution - 1)

		for py in range(px_min.y, px_max.y + 1):
			for px in range(px_min.x, px_max.x + 1):
				var world_pos: Vector2 = bounds_min + Vector2(px, py) * pixel_size + pixel_size * 0.5
				var dist := _point_to_segment_distance(world_pos, edge.start, edge.end)
				var idx := py * resolution + px
				distances[idx] = minf(distances[idx], dist)

	# Convert to image
	var image := Image.create(resolution, resolution, false, Image.FORMAT_R8)
	for py in resolution:
		for px in resolution:
			var dist := distances[py * resolution + px]
			var normalized := clampf(dist / max_distance, 0.0, 1.0)
			image.set_pixel(px, py, Color(normalized, 0, 0, 1))

	return ImageTexture.create_from_image(image)


static func _point_to_segment_distance(point: Vector2, seg_start: Vector2, seg_end: Vector2) -> float:
	var ab := seg_end - seg_start
	var ab_len_sq := ab.length_squared()
	if ab_len_sq < 0.0001:
		return point.distance_to(seg_start)
	var t := clampf((point - seg_start).dot(ab) / ab_len_sq, 0.0, 1.0)
	return point.distance_to(seg_start + ab * t)

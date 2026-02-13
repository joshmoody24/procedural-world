class_name PreserveGenerator
extends RefCounted

class CellData:
	var territory: TerritoryCell
	var mesh: ArrayMesh

	func _init(p_territory: TerritoryCell, p_mesh: ArrayMesh) -> void:
		territory = p_territory
		mesh = p_mesh


class GenerationResult:
	var cells: Array[CellData]
	var edges: Array[BoundaryExtractor.Edge]
	var fence_mesh: ArrayMesh
	var path_texture: ImageTexture
	var bounds_min: Vector2
	var bounds_max: Vector2
	var used_seed: int


static func generate(config: PreserveConfig) -> GenerationResult:
	var result := GenerationResult.new()

	# Initialize RNG
	var rng := RandomNumberGenerator.new()
	if config.generation_seed == 0:
		rng.randomize()
	else:
		rng.seed = config.generation_seed
	result.used_seed = rng.seed

	# Build square world boundary
	var s := config.world_half_size
	var square_polygon := PackedVector2Array([
		Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)
	])

	# Build preserve circle for interior placement
	var preserve_circle := PointPlacer.generate_preserve_circle(config.preserve_radius)

	var points := PointPlacer.place_points(config, preserve_circle, rng)
	var territories := VoronoiSolver.compute_cells(points, square_polygon)
	result.edges = BoundaryExtractor.extract_boundaries(territories, config.boundary_type)

	var noise := FastNoiseLite.new()
	noise.seed = config.generation_seed
	noise.frequency = config.height_frequency
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX

	result.cells.assign(territories.map(func(territory: TerritoryCell) -> CellData:
		var mesh := MeshBuilder.build_cell_mesh(territory, config, noise)
		return CellData.new(territory, mesh)
	))

	# Compute bounds from preserve circle (path texture only needs to cover interior)
	result.bounds_min = Vector2(INF, INF)
	result.bounds_max = Vector2(-INF, -INF)
	for p in preserve_circle:
		result.bounds_min = result.bounds_min.min(p)
		result.bounds_max = result.bounds_max.max(p)

	# Generate path texture for shader sampling
	result.path_texture = PathTextureGenerator.generate(
		result.edges,
		result.bounds_min,
		result.bounds_max,
		config.path_texture_resolution,
		config.path_max_distance
	)

	return result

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
	var fence_polygon: PackedVector2Array
	var fence_mesh: ArrayMesh
	var used_seed: int


static func generate(config: PreserveConfig) -> GenerationResult:
	var result := GenerationResult.new()

	# initialize RNG
	var rng := RandomNumberGenerator.new()
	if config.generation_seed == 0:
		rng.randomize()
	else:
		rng.seed = config.generation_seed
	result.used_seed = rng.seed

	result.fence_polygon = PointPlacer.generate_fence_polygon(config, rng)
	var points := PointPlacer.place_points(config, result.fence_polygon, rng)
	var territories := VoronoiSolver.compute_cells(points, result.fence_polygon)
	result.edges = BoundaryExtractor.extract_boundaries(territories)

	var noise := FastNoiseLite.new()
	noise.seed = config.generation_seed
	noise.frequency = config.height_frequency
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX

	result.cells.assign(territories.map(func(territory: TerritoryCell) -> CellData:
		var mesh := MeshBuilder.build_cell_mesh(territory, result.edges, config, noise)
		return CellData.new(territory, mesh)
	))

	result.fence_mesh = MeshBuilder.build_fence_mesh(result.edges, config)

	return result

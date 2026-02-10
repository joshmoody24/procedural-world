class_name PreserveGenerator
extends RefCounted

class GenerationResult:
	var cells: Array[VoronoiSolver.TerritoryCell]  # Voronoi cells (full polygons, not inset)
	var edges: Array[BoundaryExtractor.Edge]       # Edges with type (fence/path)
	var fence_polygon: PackedVector2Array
	var cell_meshes: Array[ArrayMesh]              # One mesh per cell
	var fence_mesh: ArrayMesh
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

	# Step 1: Generate fence polygon
	result.fence_polygon = PointPlacer.generate_fence_polygon(config, rng)

	# Step 2: Place territory points
	var points := PointPlacer.place_points(config, result.fence_polygon, rng)

	# Step 3: Compute Power Diagram cells
	result.cells = VoronoiSolver.compute_cells(points, result.fence_polygon)

	# Step 4: Extract edges (with fence/path classification)
	result.edges = BoundaryExtractor.extract_boundaries(result.cells)

	# Step 5: Build meshes
	var mesh_config := config.duplicate()
	mesh_config.generation_seed = result.used_seed  # Use actual seed for consistent noise

	# Create noise once for all cells
	var noise := FastNoiseLite.new()
	noise.seed = mesh_config.generation_seed
	noise.frequency = mesh_config.height_frequency
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX

	# Build one mesh per cell
	result.cell_meshes = []
	for cell_idx in result.cells.size():
		var cell := result.cells[cell_idx]
		var cell_mesh := MeshBuilder.build_cell_mesh(
			cell,
			cell_idx,
			result.edges,
			mesh_config,
			noise
		)
		result.cell_meshes.append(cell_mesh)

	# Build fence mesh
	result.fence_mesh = MeshBuilder.build_fence_mesh(result.edges, mesh_config)

	return result

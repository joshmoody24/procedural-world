class_name PreserveGenerator
extends RefCounted

class GenerationResult:
	var cells: Array[VoronoiSolver.TerritoryCell]           # Original Voronoi cells
	var inset_cells: Array[VoronoiSolver.TerritoryCell]     # Cells with inset boundaries for paths
	var boundaries: Array[BoundaryExtractor.PathSegment]
	var path_polygons: Array[BoundaryExtractor.PathPolygon] # Path quads with shared vertices
	var junction_polygons: Array[BoundaryExtractor.JunctionPolygon] # Junction fill polygons
	var fence_polygon: PackedVector2Array
	var territory_mesh: ArrayMesh
	var path_mesh: ArrayMesh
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

	# Step 4: Extract boundaries (for fence edges)
	result.boundaries = BoundaryExtractor.extract_boundaries(result.cells)

	# Step 5: Compute inset cells, path polygons, and junction polygons
	var inset_result := BoundaryExtractor.compute_inset_and_paths(result.cells, config.path_width)
	result.inset_cells = inset_result.inset_cells
	result.path_polygons = inset_result.path_polygons
	result.junction_polygons = inset_result.junction_polygons

	# Step 6: Build meshes using INSET cells
	var mesh_config := config.duplicate()
	mesh_config.generation_seed = result.used_seed  # Use actual seed for consistent noise

	# Build territory mesh from INSET cells and get shared edge subdivisions
	var territory_result := MeshBuilder.build_territory_mesh(result.inset_cells, mesh_config)
	result.territory_mesh = territory_result.mesh

	# Build path mesh using SAME edge subdivisions for perfect vertex alignment
	# Includes both path strips and junction fill polygons
	result.path_mesh = MeshBuilder.build_path_mesh(
		result.path_polygons,
		result.junction_polygons,
		result.inset_cells,
		mesh_config,
		territory_result.edge_subdivisions
	)

	# Build fence mesh from boundaries (uses original cell edges, not inset)
	result.fence_mesh = MeshBuilder.build_fence_mesh(result.boundaries, mesh_config)

	return result

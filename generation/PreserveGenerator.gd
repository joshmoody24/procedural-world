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
	var water_mesh: ArrayMesh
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
	var lake_inner_polygons: Array[Dictionary] = []
	for cell in result.inset_cells:
		if cell.type and cell.type.water_enabled:
			var smooth_iterations := maxi(0, cell.type.water_smooth_iterations)
			var shore_width := maxf(0.0, cell.type.lake_shore_width)
			var smoothed := GeometryUtils.smooth_polygon(cell.polygon, smooth_iterations)
			var inset := GeometryUtils.inset_polygon(smoothed, shore_width)
			if inset.size() >= 3:
				lake_inner_polygons.append({
					"polygon": inset,
					"depth_offset": cell.type.lake_depth_offset
				})

	var edge_subdivisions := MeshBuilder.build_edge_subdivisions(
		result.inset_cells,
		mesh_config.tessellation_edge_length
	)
	var path_height_overrides := MeshBuilder.build_path_height_overrides(
		result.path_polygons,
		result.inset_cells,
		edge_subdivisions,
		mesh_config,
		lake_inner_polygons
	)

	var territory_result := MeshBuilder.build_territory_mesh(
		result.inset_cells,
		mesh_config,
		edge_subdivisions,
		lake_inner_polygons,
		path_height_overrides
	)
	result.territory_mesh = territory_result.mesh

	# Build path mesh using SAME edge subdivisions for perfect vertex alignment
	# Includes both path strips and junction fill polygons
	var empty_offsets: Array[Dictionary] = []
	result.path_mesh = MeshBuilder.build_path_mesh(
		result.path_polygons,
		result.junction_polygons,
		result.inset_cells,
		mesh_config,
		edge_subdivisions,
		empty_offsets,
		path_height_overrides
	)

	# Build fence mesh from boundaries (uses original cell edges, not inset)
	result.fence_mesh = MeshBuilder.build_fence_mesh(result.boundaries, mesh_config)
	result.water_mesh = MeshBuilder.build_water_mesh(
		result.inset_cells,
		mesh_config,
		edge_subdivisions
	)

	return result

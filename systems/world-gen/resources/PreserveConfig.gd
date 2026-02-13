class_name PreserveConfig
extends Resource

@export var generation_seed: int = 0  ## 0 = random
@export var preserve_radius: float = 500.0

@export var territory_types: Array[TerritoryType] = []
@export var distance_constraints: Array[DistanceConstraint] = []

@export_group("Fence")
@export var fence_height: float = 15.0
@export var fence_color: Color = Color(0.4, 0.3, 0.2)

@export_group("Boundary")
@export var world_half_size: float = 2000.0  ## Half-width of the square world boundary
@export var boundary_type: TerritoryType  ## Territory type for boundary ring cells
@export var boundary_point_count: int = 20  ## Seed points in boundary ring

@export_group("Paths")
@export var path_texture_resolution: int = 512  ## Resolution of path distance texture
@export var path_max_distance: float = 50.0  ## Max distance encoded in path texture

@export_group("Terrain")
@export var tessellation_edge_length: float = 40.0  ## Larger = chunkier N64-style triangles
@export var height_scale: float = 8.0  ## Vertical terrain variation
@export var height_frequency: float = 0.01  ## Noise frequency for terrain

@export_group("Placement")
@export var max_placement_attempts: int = 100

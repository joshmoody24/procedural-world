class_name PreserveConfig
extends Resource

@export var generation_seed: int = 0  ## 0 = random
@export var preserve_radius: float = 500.0

@export var territory_types: Array[TerritoryType] = []
@export var distance_constraints: Array[DistanceConstraint] = []

@export_group("Fence")
@export var fence_point_count: int = 24
@export var fence_irregularity: float = 0.3  ## 0 = circle, 1 = very irregular
@export var fence_height: float = 15.0
@export var fence_color: Color = Color(0.4, 0.3, 0.2)

@export_group("Paths")
@export var path_texture_resolution: int = 512  ## Resolution of path distance texture
@export var path_max_distance: float = 50.0  ## Max distance encoded in path texture

@export_group("Terrain")
@export var tessellation_edge_length: float = 40.0  ## Larger = chunkier N64-style triangles
@export var height_scale: float = 8.0  ## Vertical terrain variation
@export var height_frequency: float = 0.01  ## Noise frequency for terrain

@export_group("Placement")
@export var max_placement_attempts: int = 100

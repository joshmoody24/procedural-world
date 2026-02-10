class_name TerritoryType
extends Resource

@export var id: StringName = &"unnamed"
@export var display_name: String = "Unnamed Territory"
@export var color: Color = Color.WHITE

@export_group("Cell Size")
@export var weight: float = 1.0            ## Power diagram weight (higher = larger cells)
@export var exclusion_radius: float = 50.0 ## Min distance from other points

@export_group("Placement")
@export var placement_count: int = 1

@export_group("Sub-Areas")
@export var sub_config: Resource = null  ## PreserveConfig for recursive generation
@export var sub_paths_visible: bool = false

@export_group("Water")
@export var water_enabled: bool = false
@export var water_surface_offset: float = -0.2
@export var water_color: Color = Color(0.2, 0.4, 0.7, 0.5)
@export var lake_depth_offset: float = -4.0
@export var lake_shore_width: float = 5.0
@export var water_smooth_iterations: int = 2

class_name TreeSpecies
extends Resource

@export_group("Trunk")
@export var trunk_height_range: Vector2 = Vector2(4.0, 12.0)
@export var trunk_radius_range: Vector2 = Vector2(0.3, 0.8)
@export var trunk_taper: float = 0.4       ## top_radius = bottom_radius * taper
@export var trunk_sides: int = 6           ## vertices per ring
@export var trunk_rings: int = 4           ## cross-sections along trunk
@export var trunk_color: Color = Color(0.45, 0.3, 0.15)

@export_group("Branches")
@export var branch_count: int = 5          ## star points
@export var branch_height_ratio: float = 0.75  ## where branches fork (fraction of trunk height)
@export var branch_length_range: Vector2 = Vector2(2.0, 5.0)
@export var branch_radius_ratio: float = 0.3   ## branch_radius = trunk_top_radius * ratio
@export var branch_pitch: float = 1.0      ## angle from vertical (radians, ~57 deg)
@export var branch_angle_jitter: float = 0.15  ## azimuthal randomness (radians)
@export var branch_sides: int = 4          ## vertices per branch ring

@export_group("Roots")
@export var root_count: int = 4            ## number of roots radiating from base
@export var root_length_range: Vector2 = Vector2(1.5, 3.0)
@export var root_pitch: float = 0.4        ## angle below horizontal (radians)
@export var root_radius_ratio: float = 0.5 ## relative to trunk bottom radius
@export var root_angle_jitter: float = 0.3 ## azimuthal randomness (radians)

@export_group("Leaves")
@export var leaf_color: Color = Color(0.2, 0.55, 0.15)
@export var leaf_overshoot: float = 1.0    ## 1.0 = just touching, >1 = overlap

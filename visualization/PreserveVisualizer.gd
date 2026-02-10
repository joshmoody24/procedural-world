class_name PreserveVisualizer
extends Node3D

@export var config: PreserveConfig

var _terrain_mesh_instance: MeshInstance3D
var _path_mesh_instance: MeshInstance3D
var _fence_mesh_instance: MeshInstance3D
var _water_mesh_instance: MeshInstance3D
var _collision_body: StaticBody3D

var _terrain_material: StandardMaterial3D
var _path_material: StandardMaterial3D
var _fence_material: StandardMaterial3D
var _water_material: StandardMaterial3D


func _ready() -> void:
	_setup_materials()
	_setup_mesh_instances()

	if config:
		regenerate()


func _setup_materials() -> void:
	# Terrain material - vertex colors, unshaded for N64 look
	_terrain_material = StandardMaterial3D.new()
	_terrain_material.vertex_color_use_as_albedo = true
	_terrain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Path material
	_path_material = StandardMaterial3D.new()
	_path_material.vertex_color_use_as_albedo = true
	_path_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Fence material
	_fence_material = StandardMaterial3D.new()
	_fence_material.vertex_color_use_as_albedo = true
	_fence_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fence_material.cull_mode = BaseMaterial3D.CULL_DISABLED  # Visible from both sides

	# Water material
	_water_material = StandardMaterial3D.new()
	_water_material.vertex_color_use_as_albedo = true
	_water_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water_material.cull_mode = BaseMaterial3D.CULL_DISABLED


func _setup_mesh_instances() -> void:
	_terrain_mesh_instance = MeshInstance3D.new()
	_terrain_mesh_instance.name = "TerrainMesh"
	_terrain_mesh_instance.material_override = _terrain_material
	add_child(_terrain_mesh_instance)

	_path_mesh_instance = MeshInstance3D.new()
	_path_mesh_instance.name = "PathMesh"
	_path_mesh_instance.material_override = _path_material
	add_child(_path_mesh_instance)

	_fence_mesh_instance = MeshInstance3D.new()
	_fence_mesh_instance.name = "FenceMesh"
	_fence_mesh_instance.material_override = _fence_material
	add_child(_fence_mesh_instance)

	_water_mesh_instance = MeshInstance3D.new()
	_water_mesh_instance.name = "WaterMesh"
	_water_mesh_instance.material_override = _water_material
	add_child(_water_mesh_instance)

	# Collision body for terrain
	_collision_body = StaticBody3D.new()
	_collision_body.name = "TerrainCollision"
	add_child(_collision_body)


func regenerate() -> void:
	if not config:
		push_error("PreserveVisualizer: No config assigned")
		return

	var result := PreserveGenerator.generate(config)

	_terrain_mesh_instance.mesh = result.territory_mesh
	_path_mesh_instance.mesh = result.path_mesh
	_fence_mesh_instance.mesh = result.fence_mesh
	_water_mesh_instance.mesh = result.water_mesh

	# Update collision (include both territory and path meshes)
	_update_collision(result.territory_mesh, result.path_mesh)

	print("Generated preserve with %d cells, %d boundary segments" % [
		result.cells.size(),
		result.boundaries.size()
	])


func _update_collision(terrain_mesh: ArrayMesh, path_mesh: ArrayMesh) -> void:
	# Remove old collision shapes
	for child in _collision_body.get_children():
		child.queue_free()

	# Create trimesh collision from terrain
	if terrain_mesh != null:
		var terrain_shape := terrain_mesh.create_trimesh_shape()
		if terrain_shape:
			var collision_shape := CollisionShape3D.new()
			collision_shape.shape = terrain_shape
			_collision_body.add_child(collision_shape)

	# Create trimesh collision from paths
	if path_mesh != null:
		var path_shape := path_mesh.create_trimesh_shape()
		if path_shape:
			var collision_shape := CollisionShape3D.new()
			collision_shape.shape = path_shape
			_collision_body.add_child(collision_shape)


func regenerate_with_seed(new_seed: int) -> void:
	if config:
		config.generation_seed = new_seed
		regenerate()

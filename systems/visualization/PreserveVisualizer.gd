class_name PreserveVisualizer
extends Node3D

@export var config: PreserveConfig

var _terrain_container: Node3D  # Container for cell mesh instances
var _fence_mesh_instance: MeshInstance3D
var _collision_body: StaticBody3D

var _terrain_material: ShaderMaterial
var _fence_material: StandardMaterial3D

const TERRAIN_SHADER = preload("res://systems/visualization/terrain.gdshader")


func _ready() -> void:
	_setup_materials()
	_setup_mesh_instances()

	if config:
		regenerate()


func _setup_materials() -> void:
	# Terrain material - shader with path blending
	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = TERRAIN_SHADER

	# Fence material
	_fence_material = StandardMaterial3D.new()
	_fence_material.vertex_color_use_as_albedo = true
	_fence_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fence_material.cull_mode = BaseMaterial3D.CULL_DISABLED  # Visible from both sides


func _setup_mesh_instances() -> void:
	_terrain_container = Node3D.new()
	_terrain_container.name = "TerrainCells"
	add_child(_terrain_container)

	_fence_mesh_instance = MeshInstance3D.new()
	_fence_mesh_instance.name = "FenceMesh"
	_fence_mesh_instance.material_override = _fence_material
	add_child(_fence_mesh_instance)

	# Collision body for terrain
	_collision_body = StaticBody3D.new()
	_collision_body.name = "TerrainCollision"
	add_child(_collision_body)


func regenerate() -> void:
	if not config:
		push_error("PreserveVisualizer: No config assigned")
		return

	var result := PreserveGenerator.generate(config)

	# Pass path texture and bounds to shader
	_terrain_material.set_shader_parameter("path_texture", result.path_texture)
	_terrain_material.set_shader_parameter("bounds_min", result.bounds_min)
	_terrain_material.set_shader_parameter("bounds_max", result.bounds_max)

	# Clear old cell meshes (use free() not queue_free() so they're gone before collision update)
	for child in _terrain_container.get_children():
		child.free()

	# Add new cell meshes and track interior mesh instances for fence height sampling
	var interior_mesh_instances: Array[MeshInstance3D] = []

	for i in result.cells.size():
		var cell_data := result.cells[i]
		if cell_data.mesh != null:
			var mesh_instance := MeshInstance3D.new()
			mesh_instance.name = "CellMesh_%d" % i
			mesh_instance.mesh = cell_data.mesh
			mesh_instance.material_override = _terrain_material
			_terrain_container.add_child(mesh_instance)

			# Let territory type customize its cell
			cell_data.territory.type.apply_to_cell(mesh_instance, cell_data.territory, config)

			if cell_data.territory.type != config.boundary_type:
				interior_mesh_instances.append(mesh_instance)

	# Rebuild fence mesh from interior cell terrain vertices
	var interior_terrain_verts := PackedVector3Array()
	for mesh_inst in interior_mesh_instances:
		if mesh_inst.mesh:
			var mesh := mesh_inst.mesh as ArrayMesh
			if mesh and mesh.get_surface_count() > 0:
				var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				interior_terrain_verts.append_array(verts)

	_fence_mesh_instance.mesh = MeshBuilder.build_fence_mesh_from_terrain(
		result.edges, config, interior_terrain_verts
	)

	# Update collision from modified meshes (after apply_to_cell)
	_update_collision()

	print("Generated preserve with %d cells, %d edges" % [
		result.cells.size(),
		result.edges.size()
	])


func _update_collision() -> void:
	# Remove old collision shapes
	for child in _collision_body.get_children():
		child.queue_free()

	# Create trimesh collision from each cell mesh (after territory types have modified them)
	for cell_node in _terrain_container.get_children():
		var mesh_instance := cell_node as MeshInstance3D
		if mesh_instance and mesh_instance.mesh:
			var shape := mesh_instance.mesh.create_trimesh_shape()
			if shape:
				var collision_shape := CollisionShape3D.new()
				collision_shape.shape = shape
				_collision_body.add_child(collision_shape)

	# Fence collision
	if _fence_mesh_instance.mesh:
		var fence_shape := _fence_mesh_instance.mesh.create_trimesh_shape()
		if fence_shape:
			var collision_shape := CollisionShape3D.new()
			collision_shape.shape = fence_shape
			_collision_body.add_child(collision_shape)


func regenerate_with_seed(new_seed: int) -> void:
	if config:
		config.generation_seed = new_seed
		regenerate()

class_name TreeGenerator
extends RefCounted


## Generate a single contiguous tree mesh from a species definition.
## size_factor (0.0–1.0) biases parameter ranges — use per-cell for forest variety.
static func generate(species: TreeSpecies, rng: RandomNumberGenerator, size_factor: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Resolve parameters from species ranges using size_factor + small jitter
	var jitter := rng.randf_range(-0.1, 0.1)
	var t := clampf(size_factor + jitter, 0.0, 1.0)

	var trunk_height := lerpf(species.trunk_height_range.x, species.trunk_height_range.y, t)
	var trunk_radius_bottom := lerpf(species.trunk_radius_range.x, species.trunk_radius_range.y, t)
	var trunk_radius_top := trunk_radius_bottom * species.trunk_taper
	var branch_length := lerpf(species.branch_length_range.x, species.branch_length_range.y, t)
	var branch_radius := trunk_radius_top * species.branch_radius_ratio

	# Build trunk
	var trunk_axis := Vector3.UP
	var prev_ring: PackedVector3Array
	for ring_i in species.trunk_rings:
		var frac := float(ring_i) / float(species.trunk_rings - 1)
		var y := trunk_height * frac
		var radius := lerpf(trunk_radius_bottom, trunk_radius_top, frac)
		var center := Vector3(0.0, y, 0.0)
		var ring := MeshPrimitives.generate_ring(center, trunk_axis, radius, species.trunk_sides)

		if ring_i == 0:
			# Cap the bottom
			MeshPrimitives.cap_ring(st, ring, Vector3.ZERO, species.trunk_color)
		else:
			MeshPrimitives.connect_rings(st, prev_ring, ring, species.trunk_color)

		prev_ring = ring

	# Build roots from trunk base
	var root_length := lerpf(species.root_length_range.x, species.root_length_range.y, t)
	var root_radius := trunk_radius_bottom * species.root_radius_ratio
	var root_angle_step := TAU / float(species.root_count)

	for root_i in species.root_count:
		var azimuth := root_angle_step * float(root_i) + rng.randf_range(
			-species.root_angle_jitter, species.root_angle_jitter)
		var pitch := species.root_pitch

		# Root direction: outward and downward
		var dir := Vector3(
			cos(azimuth) * cos(pitch),
			-sin(pitch),
			sin(azimuth) * cos(pitch)
		).normalized()

		# Root base at trunk bottom, offset outward to sit on trunk surface
		var horizontal_offset := Vector3(cos(azimuth), 0.0, sin(azimuth)) * trunk_radius_bottom * 0.5
		var root_base := horizontal_offset

		# Generate root tube (3 rings: base, mid, tip)
		var root_rings: Array[PackedVector3Array] = []
		for seg_i in 3:
			var seg_frac := float(seg_i) / 2.0
			var seg_center := root_base + dir * root_length * seg_frac
			var seg_radius := lerpf(root_radius, root_radius * 0.15, seg_frac)
			root_rings.append(MeshPrimitives.generate_ring(
				seg_center, dir, seg_radius, species.branch_sides))

		for seg_i in 2:
			MeshPrimitives.connect_rings(st, root_rings[seg_i], root_rings[seg_i + 1],
				species.trunk_color)

	# Build branches and leaves
	var branch_base_y := trunk_height * species.branch_height_ratio
	var trunk_radius_at_branch := lerpf(trunk_radius_bottom, trunk_radius_top,
		species.branch_height_ratio)
	var angle_step := TAU / float(species.branch_count)

	for branch_i in species.branch_count:
		var azimuth := angle_step * float(branch_i) + rng.randf_range(
			-species.branch_angle_jitter, species.branch_angle_jitter)
		var pitch := species.branch_pitch

		# Branch direction vector
		var dir := Vector3(
			cos(azimuth) * sin(pitch),
			cos(pitch),
			sin(azimuth) * sin(pitch)
		).normalized()

		# Branch base penetrates slightly into trunk to avoid gap
		var horizontal_offset := Vector3(cos(azimuth), 0.0, sin(azimuth)) * trunk_radius_at_branch * 0.5
		var branch_base := Vector3(0.0, branch_base_y, 0.0) + horizontal_offset

		# Generate branch tube (3 rings: base, mid, tip)
		var branch_rings: Array[PackedVector3Array] = []
		for seg_i in 3:
			var seg_frac := float(seg_i) / 2.0
			var seg_center := branch_base + dir * branch_length * seg_frac
			var seg_radius := lerpf(branch_radius, branch_radius * 0.3, seg_frac)
			branch_rings.append(MeshPrimitives.generate_ring(
				seg_center, dir, seg_radius, species.branch_sides))

		for seg_i in 2:
			MeshPrimitives.connect_rings(st, branch_rings[seg_i], branch_rings[seg_i + 1],
				species.trunk_color)

		# Leaf plane at branch tip
		var tip := branch_base + dir * branch_length
		_add_leaf_plane(st, tip, azimuth, dir, branch_length, pitch, species)

	st.generate_normals()
	return st.commit()


static func _add_leaf_plane(
	st: SurfaceTool,
	tip: Vector3,
	azimuth: float,
	_branch_dir: Vector3,
	branch_length: float,
	pitch: float,
	species: TreeSpecies
) -> void:
	# Leaf half-width sized so adjacent leaves just barely touch
	var horizontal_reach := branch_length * sin(pitch)
	var leaf_half_width := horizontal_reach * sin(PI / float(species.branch_count)) * species.leaf_overshoot

	# Vertical leaf plane: branch direction is the plane normal
	# "right" is perpendicular to branch in the horizontal plane
	var right := Vector3(-sin(azimuth), 0.0, cos(azimuth))
	# "up" is vertical
	var up := Vector3.UP

	# Quad spans sideways (right) and vertically (up), centered at tip
	var leaf_half_height := leaf_half_width * 0.8
	var a := tip + right * leaf_half_width + up * leaf_half_height
	var b := tip - right * leaf_half_width + up * leaf_half_height
	var c := tip - right * leaf_half_width - up * leaf_half_height
	var d := tip + right * leaf_half_width - up * leaf_half_height

	MeshPrimitives.add_quad(st, a, b, c, d, species.leaf_color)

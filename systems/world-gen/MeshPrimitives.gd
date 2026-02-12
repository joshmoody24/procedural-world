class_name MeshPrimitives
extends RefCounted


## Generate a ring of vertices perpendicular to an axis direction.
static func generate_ring(center: Vector3, axis: Vector3, radius: float, segments: int) -> PackedVector3Array:
	var ring := PackedVector3Array()
	if segments < 3 or radius <= 0.0:
		return ring

	# Build perpendicular basis vectors
	var ref := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var right := axis.cross(ref).normalized()
	var forward := right.cross(axis).normalized()

	for i in segments:
		var angle := TAU * float(i) / float(segments)
		var offset := right * cos(angle) * radius + forward * sin(angle) * radius
		ring.append(center + offset)

	return ring


## Bridge two rings with a triangle strip (2 triangles per quad segment).
## Both rings must have the same number of vertices.
static func connect_rings(st: SurfaceTool, ring_a: PackedVector3Array, ring_b: PackedVector3Array, color: Color) -> void:
	var n := ring_a.size()
	for i in n:
		var next := (i + 1) % n
		# Triangle 1 (CCW from outside)
		_add_vertex(st, ring_a[i], color)
		_add_vertex(st, ring_a[next], color)
		_add_vertex(st, ring_b[i], color)
		# Triangle 2 (CCW from outside)
		_add_vertex(st, ring_a[next], color)
		_add_vertex(st, ring_b[next], color)
		_add_vertex(st, ring_b[i], color)


## Fill a ring with fan triangulation from a center point (e.g. trunk bottom cap).
static func cap_ring(st: SurfaceTool, ring: PackedVector3Array, center: Vector3, color: Color) -> void:
	var n := ring.size()
	for i in n:
		var next := (i + 1) % n
		_add_vertex(st, center, color)
		_add_vertex(st, ring[i], color)
		_add_vertex(st, ring[next], color)


## Add a double-sided flat quad as 4 triangles. Vertices in order (a-b-c-d forms a quad).
static func add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	# Front face
	_add_vertex(st, a, color)
	_add_vertex(st, b, color)
	_add_vertex(st, c, color)
	_add_vertex(st, a, color)
	_add_vertex(st, c, color)
	_add_vertex(st, d, color)
	# Back face
	_add_vertex(st, a, color)
	_add_vertex(st, c, color)
	_add_vertex(st, b, color)
	_add_vertex(st, a, color)
	_add_vertex(st, d, color)
	_add_vertex(st, c, color)


static func _add_vertex(st: SurfaceTool, pos: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(pos)

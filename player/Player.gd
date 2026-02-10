extends CharacterBody3D

@export var move_speed: float = 5.0  # ~jogging speed in m/s
@export var sprint_multiplier: float = 20.0
@export var mouse_sensitivity: float = 0.003
@export var camera_distance: float = 6.0
@export var camera_height: float = 2.5
@export var rotation_speed: float = 10.0  # How fast player turns to face movement direction

var _camera_pivot: Node3D
var _camera: Camera3D
var _facing_indicator: MeshInstance3D
var _yaw: float = 0.0
var _target_yaw: float = 0.0  # Target for smooth camera rotation
var _facing_yaw: float = 0.0  # Direction player is facing (based on last movement)
var _snapping_camera: bool = false

func _ready() -> void:
	# Create camera pivot (rotates horizontally around player)
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "CameraPivot"
	add_child(_camera_pivot)

	# Create camera offset from pivot
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.position = Vector3(0, camera_height, camera_distance)
	_camera.current = true  # Start as the active camera
	_camera_pivot.add_child(_camera)
	_camera.look_at(_camera_pivot.global_position)

	# Create facing direction indicator (arrow pointing forward)
	_facing_indicator = MeshInstance3D.new()
	_facing_indicator.name = "FacingIndicator"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.4, 0.6, 0.1)  # Small arrow above head
	_facing_indicator.mesh = prism
	_facing_indicator.position = Vector3(0, 2.1, 0)  # Just above head
	_facing_indicator.rotation.x = -PI / 2  # Point forward instead of up
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.3, 0.3)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_facing_indicator.material_override = mat
	add_child(_facing_indicator)


func _input(event: InputEvent) -> void:
	if not _camera.current:
		return

	# Capture mouse on click
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			get_window().grab_focus()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_yaw -= event.relative.x * mouse_sensitivity
			_camera_pivot.rotation.y = _yaw

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if not _camera.current:
		# Still apply gravity when not in control
		if not is_on_floor():
			velocity.y -= 9.8 * delta
		else:
			velocity.y = 0
		move_and_slide()
		return

	# Get input direction relative to camera facing
	var input_dir := Vector2.ZERO
	if Input.is_action_pressed("move_forward"):
		input_dir.y -= 1
	if Input.is_action_pressed("move_backward"):
		input_dir.y += 1
	if Input.is_action_pressed("move_left"):
		input_dir.x -= 1
	if Input.is_action_pressed("move_right"):
		input_dir.x += 1

	input_dir = input_dir.normalized()

	# Convert to world direction based on camera yaw
	var forward := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var move_dir := (forward * -input_dir.y + right * input_dir.x).normalized()

	# Apply movement
	var speed_multiplier := sprint_multiplier if Input.is_action_pressed("sprint") else 1.0
	var speed := move_speed * speed_multiplier
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed

	# Track facing direction when moving
	if input_dir.length() > 0.1:
		_facing_yaw = atan2(-move_dir.x, -move_dir.z)

	# Smoothly rotate indicator toward facing direction
	var current_rot := _facing_indicator.rotation.y
	var angle_diff := wrapf(_facing_yaw - current_rot, -PI, PI)
	_facing_indicator.rotation.y += angle_diff * rotation_speed * delta

	# Snap camera behind player (smooth)
	if Input.is_action_just_pressed("target"):
		_snapping_camera = true
		_target_yaw = _facing_yaw

	if _snapping_camera:
		var cam_angle_diff := wrapf(_target_yaw - _yaw, -PI, PI)
		if absf(cam_angle_diff) < 0.01:
			_yaw = _target_yaw
			_snapping_camera = false
		else:
			_yaw += cam_angle_diff * rotation_speed * delta
		_camera_pivot.rotation.y = _yaw

	# Gravity
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0

	move_and_slide()


func activate() -> void:
	_camera.current = true


func deactivate() -> void:
	_camera.current = false

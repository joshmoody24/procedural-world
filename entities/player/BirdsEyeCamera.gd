class_name BirdsEyeCamera
extends Node3D

@export var fly_speed: float = 200.0
@export var height: float = 1500

var _camera: Camera3D


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.rotation.x = -PI / 2  # Look straight down
	_camera.current = false
	add_child(_camera)

	position.y = height
	# get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME



func _input(event: InputEvent) -> void:
	if not _camera.current:
		return

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if not _camera.current:
		return

	# Simple WASD panning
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

	# Move in world XZ plane
	position.x += input_dir.x * fly_speed * delta
	position.z += input_dir.y * fly_speed * delta


func activate() -> void:
	_camera.current = true


func deactivate() -> void:
	_camera.current = false

class_name ViewManager
extends Node

## Manages switching between player view and bird's eye view

@export_node_path("CharacterBody3D") var player_path: NodePath
@export_node_path("Node3D") var birds_eye_path: NodePath

var _player: Node
var _birds_eye: Node
var _is_birds_eye: bool = false


func _ready() -> void:
	_player = get_node_or_null(player_path)
	_birds_eye = get_node_or_null(birds_eye_path)

	# Start with player view
	if _player and _player.has_method("activate"):
		_player.activate()
	if _birds_eye and _birds_eye.has_method("deactivate"):
		_birds_eye.deactivate()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_view"):
		_toggle_view()
	if event.is_action_pressed("toggle_render_mode"):
		_toggle_render_mode()


func _toggle_view() -> void:
	_is_birds_eye = not _is_birds_eye
	print("Toggling view, birds_eye=%s, player=%s, birds_eye_node=%s" % [_is_birds_eye, _player, _birds_eye])

	if _is_birds_eye:
		if _player and _player.has_method("deactivate"):
			_player.deactivate()
		if _birds_eye and _birds_eye.has_method("activate"):
			_birds_eye.activate()
	else:
		if _birds_eye and _birds_eye.has_method("deactivate"):
			_birds_eye.deactivate()
		if _player and _player.has_method("activate"):
			_player.activate()


func _toggle_render_mode() -> void:
	var vp := get_viewport()
	if vp.debug_draw == Viewport.DEBUG_DRAW_WIREFRAME:
		vp.debug_draw = Viewport.DEBUG_DRAW_DISABLED
	else:
		vp.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME

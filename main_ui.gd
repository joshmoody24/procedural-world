extends Node

var visualizer: PreserveVisualizer
var player: CharacterBody3D
var regenerate_button: Button
var seed_input: SpinBox
var regenerate_seeded_button: Button


func _ready() -> void:
	# Get references using relative paths
	var ui_root := get_parent()
	var main := ui_root.get_parent()

	visualizer = main.get_node("PreserveVisualizer")
	player = main.get_node("Player")
	regenerate_button = ui_root.get_node("VBoxContainer/RegenerateButton")
	seed_input = ui_root.get_node("VBoxContainer/SeedInput")
	regenerate_seeded_button = ui_root.get_node("VBoxContainer/RegenerateSeededButton")

	regenerate_button.pressed.connect(_on_regenerate_random)
	regenerate_seeded_button.pressed.connect(_on_regenerate_seeded)


func _on_regenerate_random() -> void:
	visualizer.config.generation_seed = 0
	visualizer.regenerate()
	seed_input.value = 0  # Clear the seed input for fresh generation
	_reset_player_position()


func _on_regenerate_seeded() -> void:
	visualizer.regenerate_with_seed(int(seed_input.value))
	_reset_player_position()


func _reset_player_position() -> void:
	if player:
		player.position = Vector3(0, 20, 0)
		player.velocity = Vector3.ZERO

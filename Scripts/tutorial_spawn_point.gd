extends Node3D

@export var tutorial_scene: PackedScene

func _ready():

	if tutorial_scene== null:
		push_error("No tutorial scene assigned!")
		return

	var markers = get_children()

	for marker in markers:
		if marker is Marker3D:
			var tutorial = tutorial_scene.instantiate()
			tutorial.name = marker.name + "_tutorial"
			add_child(tutorial)
			tutorial.global_position = marker.global_position

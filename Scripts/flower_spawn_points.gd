extends Node3D

@export var flower_scene: PackedScene

func _ready():

	if flower_scene == null:
		push_error("No flower scene assigned!")
		return

	var markers = get_children()

	for marker in markers:
		if marker is Marker3D:
			var flower = flower_scene.instantiate()
			flower.name = marker.name + "_flower"
			add_child(flower)
			flower.global_position = marker.global_position

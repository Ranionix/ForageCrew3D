extends Node3D

@export var flower_scene: PackedScene

func _ready():

	if flower_scene == null:
		push_error("No mushroom scene assigned!")
		return

	var markers = get_children()

	for marker in markers:
		if marker is Marker3D:
			var flower = flower_scene.instantiate()
			add_child(flower)
			flower.global_position = marker.global_position

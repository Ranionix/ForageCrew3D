extends Node3D

@export var mushroom_scene: PackedScene

func _ready():

	if mushroom_scene == null:
		return

	var markers = get_children()

	for marker in markers:
		if marker is Marker3D:
			var mushroom = mushroom_scene.instantiate()
			add_child(mushroom)
			mushroom.global_position = marker.global_position
			print("Spawned mushroom at: ", marker.global_position)

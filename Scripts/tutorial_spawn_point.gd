extends Node3D

@export var tutorial_scene: PackedScene
@export var paper_scale: float = 3.0
@export var height_offset: float = 0.6

func _ready() -> void:
	if tutorial_scene == null:
		push_error("No tutorial scene assigned!")
		return

	for marker in get_children():
		if marker is Marker3D:
			var tutorial := tutorial_scene.instantiate() as Node3D
			tutorial.name = marker.name + "_tutorial"
			add_child(tutorial)
			tutorial.global_transform = marker.global_transform
			tutorial.global_position += Vector3.UP * height_offset
			tutorial.scale = Vector3.ONE * paper_scale

extends Node3D

@export var tutorial_scene: PackedScene
@export var paper_scale: float = 3.0
@export var height_offset: float = 0.6

@onready var paper_spawner: MultiplayerSpawner = get_node_or_null("../TutorialPaperSpawner")


func _ready() -> void:
	if tutorial_scene == null:
		push_error("No tutorial scene assigned!")
		return
	if paper_spawner == null:
		push_error("TutorialPaperSpawner was not found beside TutorialSpawnPoint.")
		return

	# Every peer registers the same spawn function. Only the server calls spawn();
	# MultiplayerSpawner invokes this function on all peers with identical data.
	paper_spawner.spawn_function = _spawn_tutorial_paper

	if not multiplayer.is_server():
		return

	# The host can finish loading the map before a client has entered its scene.
	# Give connected peers time to create their MultiplayerSpawner before the
	# initial spawn event is sent.
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree() or not multiplayer.is_server():
		return

	for marker in get_children():
		if marker is Marker3D:
			var spawn_transform: Transform3D = get_parent().global_transform.affine_inverse() * marker.global_transform
			spawn_transform.origin += Vector3.UP * height_offset
			paper_spawner.spawn({
				"name": marker.name + "_tutorial",
				"transform": spawn_transform,
				"scale": paper_scale
			})


func _spawn_tutorial_paper(data: Variant) -> Node:
	var spawn_data: Dictionary = data
	var tutorial := tutorial_scene.instantiate() as Node3D
	tutorial.name = str(spawn_data["name"])
	tutorial.transform = spawn_data["transform"]
	tutorial.scale = Vector3.ONE * float(spawn_data["scale"])
	return tutorial

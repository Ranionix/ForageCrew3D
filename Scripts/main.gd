extends Node3D

const CHARACTER = preload("uid://txiqvo8ar4u")

var players: Array[CharacterBody3D] = []

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	Networking.host_created.connect(on_host_created)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	
func on_host_created() -> void:
	# Spawn the server Player
	spawn_player(multiplayer.get_unique_id())
	multiplayer.peer_connected.connect(spawn_player)

# Player just connected
func spawn_player(peer_id: int) -> void:
	if has_node(str(peer_id)):
		return
		
	var new_player := CHARACTER.instantiate() as CharacterBody3D
	new_player.name = str(peer_id)
	new_player.color_index = randi_range(0, 7)
	add_child(new_player)
	initialize_player(new_player)

func initialize_player(player: CharacterBody3D) -> void:
	player.position = $SpawnPoint.position
	#for other in players:
		#player.add_collision_exception_with(other)
	players.append(player)


func _on_multiplayer_spawner_spawned(node: Node) -> void:
	if node is CharacterBody3D:
		initialize_player(node)
		
func _on_peer_disconnected(peer_id: int) -> void:
	var player = get_node_or_null(str(peer_id))

	if player:
		players.erase(player)
		player.queue_free()

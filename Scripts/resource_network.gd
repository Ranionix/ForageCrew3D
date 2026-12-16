extends Node

@rpc("any_peer", "call_remote", "reliable")
func request_pickup(item_path: NodePath, player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return

	var item = get_node_or_null(item_path)
	var player = get_node_or_null(player_path)

	if item == null or player == null:
		push_error("Could not find item or player on host.")
		return

	print("Host received pickup request")
	print("Player: ", player.name)
	print("Item: ", item.name)

	item.interact(player)

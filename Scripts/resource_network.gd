extends Node

@rpc("any_peer", "call_remote", "reliable")
func request_pickup(item_path: NodePath, player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1

	var item := get_node_or_null(item_path)
	var player := get_node_or_null(player_path)

	if item == null or player == null:
		push_warning("Pickup request rejected: item or player was not found.")
		return

	if player.get_multiplayer_authority() != sender_id:
		push_warning("Pickup request rejected: sender does not own this player.")
		return

	if not item.has_method("interact") or item.get("is_being_picked_up") == true:
		return

	# The server decides who gets the item, then every peer updates its local copy.
	rpc("sync_pickup", item_path, player_path)


@rpc("authority", "call_local", "reliable")
func sync_pickup(item_path: NodePath, player_path: NodePath) -> void:
	var item := get_node_or_null(item_path)
	var player := get_node_or_null(player_path)

	if item == null or player == null:
		push_warning("Pickup synchronization failed: item or player was not found.")
		return

	item.interact(player)


@rpc("any_peer", "call_remote", "reliable")
func request_drop(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1

	var player := get_node_or_null(player_path)
	if player == null or player.get_multiplayer_authority() != sender_id:
		push_warning("Drop request rejected: sender does not own this player.")
		return

	var hold_point := player.find_child("HoldPoint", true, false)
	if hold_point == null or hold_point.get_child_count() == 0:
		return

	var drop_position: Vector3 = player.global_position - player.global_basis.z * 1.2

	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		drop_position + Vector3.UP * 2.0,
		drop_position + Vector3.DOWN * 10.0
	)
	query.collision_mask = 2

	var result: Dictionary = space.intersect_ray(query)

	if not result.is_empty():
		drop_position = result["position"] + Vector3.UP * 0.05
	else:
		drop_position += Vector3.UP * 0.05

	if result:
		drop_position = result.position + Vector3.UP * 0.05
	else:
		drop_position += Vector3.UP * 0.05

	# Resolve the held item locally on each peer to avoid a path changing
	# while the pickup tween is finishing.
	rpc("sync_drop", player_path, drop_position)


@rpc("authority", "call_local", "reliable")
func sync_drop(player_path: NodePath, drop_position: Vector3) -> void:
	var player := get_node_or_null(player_path)
	if player == null:
		push_warning("Drop synchronization failed: player was not found.")
		return

	var hold_point := player.find_child("HoldPoint", true, false)
	if hold_point == null or hold_point.get_child_count() == 0:
		return

	player.drop_item_at(hold_point.get_child(0), drop_position)


@rpc("any_peer", "call_remote", "reliable")
func request_store_item(player_path: NodePath, slot_index: int) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1

	var player := get_node_or_null(player_path)
	if player == null or player.get_multiplayer_authority() != sender_id:
		push_warning("Inventory request rejected: sender does not own this player.")
		return

	if slot_index < 0 or slot_index >= 4:
		return

	var inventory_ui = player.find_child("InvertoryUI", true, false)
	if inventory_ui == null or inventory_ui.is_slot_full(slot_index):
		return

	var hold_point := player.find_child("HoldPoint", true, false)
	if hold_point == null or hold_point.get_child_count() == 0:
		return

	var item_id: String = player.get_held_item_id()
	if item_id.is_empty():
		return

	# The server confirms the slot and item, then every peer updates that player's inventory.
	rpc("sync_store_item", player_path, slot_index, item_id)


@rpc("authority", "call_local", "reliable")
func sync_store_item(player_path: NodePath, slot_index: int, item_id: String) -> void:
	var player := get_node_or_null(player_path)
	if player == null:
		push_warning("Inventory synchronization failed: player was not found.")
		return

	player.store_held_item(slot_index, item_id)

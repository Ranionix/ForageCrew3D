extends Node


func _get_pickup_item_id(item: Node) -> String:
	if item.find_child("Mushroom_Common2", true, false):
		return "mushroom_common"
	if item.find_child("Mushroom_Laetiporus2", true, false):
		return "mushroom_laetiporus"
	if item.find_child("Flower_4_Single2", true, false):
		return "flower"
	return ""


@rpc("authority", "call_local", "reliable")
func sync_collection_data(player_path: NodePath, counts: Dictionary) -> void:
	var player := get_node_or_null(player_path)
	if player:
		player.apply_collection_data(counts)

@rpc("any_peer", "call_remote", "reliable")
func request_open_field_guide(item_path: NodePath, player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1

	var item := get_node_or_null(item_path)
	var player := get_node_or_null(player_path)
	if item == null or player == null:
		return
	if player.get_multiplayer_authority() != sender_id or player.is_dead:
		return
	if not item.is_in_group("field_guide") or not item.has_method("interact"):
		return

	# Opening the guide does not occupy the player's hands or enter inventory.
	rpc("sync_open_field_guide", item_path, player_path)


@rpc("authority", "call_local", "reliable")
func sync_open_field_guide(item_path: NodePath, player_path: NodePath) -> void:
	var item := get_node_or_null(item_path)
	var player := get_node_or_null(player_path)
	if item == null or player == null:
		return
	if item.is_in_group("field_guide") and item.has_method("interact"):
		item.interact(player)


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

	if player.is_dead or player.is_picking_up:
		return

	var hold_point := player.find_child("HoldPoint", true, false)
	if hold_point == null or hold_point.get_child_count() > 0:
		return
	if not item.has_method("interact") or item.get("is_being_picked_up") == true:
		return

	# Record collection on the server and replicate the totals to every peer.
	var collected_item_id := _get_pickup_item_id(item)
	if not collected_item_id.is_empty():
		player.collected_items[collected_item_id] = int(player.collected_items.get(collected_item_id, 0)) + 1
		rpc("sync_collection_data", player_path, player.collected_items)

	# Lock this player's hand immediately so a second pickup cannot race the tween.
	player.is_picking_up = true
	# The server decides who gets the item, then every peer updates its local copy.
	rpc("sync_pickup", item_path, player_path)


@rpc("authority", "call_local", "reliable")
func sync_pickup(item_path: NodePath, player_path: NodePath) -> void:
	var item := get_node_or_null(item_path)
	var player := get_node_or_null(player_path)

	if item == null or player == null:
		if player:
			player.is_picking_up = false
		push_warning("Pickup synchronization failed: item or player was not found.")
		return

	player.is_picking_up = true
	var collected_item_id := _get_pickup_item_id(item)
	item.interact(player)
	if not collected_item_id.is_empty() and player.is_multiplayer_authority():
		player.play_game_sfx(collected_item_id)


@rpc("any_peer", "call_remote", "reliable")
func request_drop(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1

	var player := get_node_or_null(player_path)
	if player == null or player.get_multiplayer_authority() != sender_id or player.is_dead:
		push_warning("Drop request rejected: sender does not own this player or is dead.")
		return

	var hold_point := player.find_child("HoldPoint", true, false)
	if hold_point == null or hold_point.get_child_count() == 0:
		return

	var drop_position: Vector3 = player.global_position - player.global_basis.z * 1.8

	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		drop_position + Vector3.UP * 3.0,
		drop_position + Vector3.DOWN * 20.0
	)
	# Terrain is on collision layer 1; layer 2 is reserved for pickable items.
	query.collision_mask = 1
	query.exclude = [player.get_rid()]

	var result: Dictionary = space.intersect_ray(query)
	if not result.is_empty():
		drop_position = result["position"] + Vector3.UP * 0.15
	else:
		drop_position += Vector3.UP * 0.15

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
func request_inventory_action(player_path: NodePath, slot_index: int) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1

	var player := get_node_or_null(player_path)
	if player == null or player.get_multiplayer_authority() != sender_id or player.is_dead:
		push_warning("Inventory request rejected: sender does not own this player or is dead.")
		return

	if slot_index < 0 or slot_index >= 4:
		return

	var inventory_ui = player.find_child("InvertoryUI", true, false)
	var hold_point := player.find_child("HoldPoint", true, false)
	if inventory_ui == null or hold_point == null:
		return

	var slot_is_full: bool = inventory_ui.is_slot_full(slot_index)
	var hands_are_full: bool = hold_point.get_child_count() > 0

	# Only allow one-way movement: hand -> empty slot, or occupied slot -> empty hand.
	if slot_is_full == hands_are_full:
		return

	if not slot_is_full and player.get_held_item_id().is_empty():
		return

	if slot_is_full:
		var storage := player.get_node_or_null("InventoryStorage")
		if storage == null:
			return
		var storage_slot := storage.get_node_or_null("Slot%d" % (slot_index + 1))
		if storage_slot == null or storage_slot.get_child_count() == 0:
			return

	# Server validates the request; every peer moves its matching local item instance.
	rpc("sync_inventory_action", player_path, slot_index)


@rpc("authority", "call_local", "reliable")
func sync_inventory_action(player_path: NodePath, slot_index: int) -> void:
	var player := get_node_or_null(player_path)
	if player == null:
		push_warning("Inventory synchronization failed: player was not found.")
		return

	player.apply_inventory_action(slot_index)


@rpc("any_peer", "call_remote", "reliable")
func request_survival_tick(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	var player := get_node_or_null(player_path)
	if player == null or player.get_multiplayer_authority() != sender_id or player.is_dead:
		return
	var world := get_tree().current_scene
	if world.has_method("is_player_fully_underwater") and world.is_player_fully_underwater(player):
		player.health = 0.0
	else:
		var is_night: bool = world.has_method("is_night_time") and world.is_night_time()
		player.survival_time_seconds += 1.0
		player.apply_survival_tick(is_night)
		rpc("sync_survival_values", player_path, player.health, player.hunger)

	if player.health <= 0.0 and not player.is_dead:
		rpc("sync_player_death", player_path)
		if world.has_method("check_all_players_dead"):
			world.check_all_players_dead()


@rpc("authority", "call_local", "reliable")
func sync_player_death(player_path: NodePath) -> void:
	var player := get_node_or_null(player_path)
	if player == null:
		return
	player.apply_death_state()


@rpc("authority", "call_local", "reliable")
func sync_survival_values(player_path: NodePath, new_health: float, new_hunger: float) -> void:
	var player := get_node_or_null(player_path)
	if player == null:
		return
	player.apply_survival_values(new_health, new_hunger)


@rpc("any_peer", "call_remote", "reliable")
func request_use_item(player_path: NodePath, item_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	var player := get_node_or_null(player_path)
	if player == null or player.get_multiplayer_authority() != sender_id or player.is_dead:
		return
	if player.get_held_item_id() != item_id:
		return
	if item_id not in ["mushroom_common", "flower", "mushroom_laetiporus"]:
		return

	player.consumed_items += 1

	# Calculate the consumable result once on the server. Peers receive absolute
	# values rather than independently applying the healing/food bonus.
	var new_health: float = player.health
	var new_hunger: float = player.hunger
	match item_id:
		"mushroom_common":
			new_hunger = minf(100.0, new_hunger + 10.0)
		"flower":
			new_health = minf(100.0, new_health + 10.0)
		"mushroom_laetiporus":
			new_hunger = minf(100.0, new_hunger + 20.0)

	rpc("sync_consumable_result", player_path, item_id, new_health, new_hunger)


@rpc("authority", "call_local", "reliable")
func sync_consumable_result(player_path: NodePath, item_id: String, new_health: float, new_hunger: float) -> void:
	var player := get_node_or_null(player_path)
	if player == null:
		return
	player.apply_consumable_result(item_id, new_health, new_hunger)

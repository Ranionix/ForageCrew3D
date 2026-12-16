extends CharacterBody3D

@onready var pivot: Node3D = $CameraOrigin
@export var sens = 0.5
@onready var cam: Camera3D = $CameraOrigin/SpringArm3D/Camera3D
@onready var online_menu: Node3D = $"."
@onready var rayCast: RayCast3D = $CameraOrigin/SpringArm3D/Camera3D/RayCast3D
@onready var r_hand: MeshInstance3D = $"Body/R hand"
@onready var drop_prompt: Label = $"drop-prompt"

var current_interactable = null

@onready var health_bar: ProgressBar = $"CharacterUI/HUD/VBoxContainer/HealthBar"
@onready var hunger_bar: ProgressBar = $"CharacterUI/HUD/VBoxContainer/Hunger"

const SURVIVAL_TICK_SECONDS: float = 1.0
const HUNGER_LOSS_PER_TICK: float = 1.0
const HEALTH_LOSS_PER_TICK: float = 1.0
const STARVATION_HEALTH_LOSS_PER_TICK: float = 2.0
const HEALTH_TICKS_PER_LOSS: int = 5
const STARVATION_THRESHOLD: float = 40.0

var health: float = 100.0
var hunger: float = 100.0
var survival_tick_timer: float = 0.0
var health_tick_counter: int = 0
var hunger_threshold_marker: ColorRect

const PLAYER_COLORS: Array[Color] = [
	Color("#E74C3C"), # Red
	Color("#3498DB"), # Blue
	Color("#2ECC71"), # Green
	Color("#F1C40F"), # Yellow
	Color("#9B59B6"), # Purple
	Color("#E67E22"), # Orange
	Color("#1ABC9C"), # Turquoise
	Color("#EC87BF"), # Pink
]
const SPEED = 5.0
const JUMP_VELOCITY = 4.5
const SPRINT = 3

func _enter_tree() -> void:
	set_multiplayer_authority(name.to_int())

func _ready() -> void:
	apply_player_color()
	_ensure_inventory_storage()
	drop_prompt.hide()
	apply_survival_values(100.0, 100.0)
	if not is_multiplayer_authority():
		var hud := find_child("HUD", true, false) as Control
		if hud:
			hud.hide()
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	cam.current = true
	add_to_group("player")
	_create_hunger_threshold_marker()
	update_held_item_prompt()

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var pressed_key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		match pressed_key:
			KEY_1:
				request_inventory_action(0)
			KEY_2:
				request_inventory_action(1)
			KEY_3:
				request_inventory_action(2)
			KEY_4:
				request_inventory_action(3)

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		rotate_y(deg_to_rad(-event.relative.x * sens))
		pivot.rotate_x(deg_to_rad(-event.relative.y * sens))
		pivot.rotation.x = clamp(pivot.rotation.x, deg_to_rad(-90), deg_to_rad(45))


func _ensure_inventory_storage() -> void:
	var storage := get_node_or_null("InventoryStorage") as Node3D
	if storage == null:
		storage = Node3D.new()
		storage.name = "InventoryStorage"
		add_child(storage)

	for i in range(4):
		var slot_name := "Slot%d" % (i + 1)
		if storage.get_node_or_null(slot_name) == null:
			var slot := Node3D.new()
			slot.name = slot_name
			storage.add_child(slot)


func request_inventory_action(slot_index: int) -> void:
	var inventory_ui = find_child("InvertoryUI", true, false)
	var hold_point := find_child("HoldPoint", true, false)
	if inventory_ui == null or hold_point == null:
		return

	var slot_is_full: bool = inventory_ui.is_slot_full(slot_index)
	var hands_are_full: bool = hold_point.get_child_count() > 0

	if slot_is_full and hands_are_full:
		inventory_ui.show_message("Hands are full!")
		return
	if not slot_is_full and not hands_are_full:
		return

	var resource_network = get_tree().current_scene.get_node_or_null("ResourceNetwork")
	if resource_network == null:
		push_warning("ResourceNetwork was not found.")
		return

	if multiplayer.is_server():
		resource_network.request_inventory_action(get_path(), slot_index)
	else:
		resource_network.rpc_id(1, "request_inventory_action", get_path(), slot_index)


func request_survival_tick() -> void:
	var resource_network = get_tree().current_scene.get_node_or_null("ResourceNetwork")
	if resource_network == null:
		return
	if multiplayer.is_server():
		resource_network.request_survival_tick(get_path())
	else:
		resource_network.rpc_id(1, "request_survival_tick", get_path())


func request_use_item() -> void:
	var item_id := get_held_item_id()
	if item_id.is_empty():
		return
	var resource_network = get_tree().current_scene.get_node_or_null("ResourceNetwork")
	if resource_network == null:
		return
	if multiplayer.is_server():
		resource_network.request_use_item(get_path(), item_id)
	else:
		resource_network.rpc_id(1, "request_use_item", get_path(), item_id)


func apply_survival_values(new_health: float, new_hunger: float) -> void:
	health = clampf(new_health, 0.0, 100.0)
	hunger = clampf(new_hunger, 0.0, 100.0)
	health_bar.value = health
	hunger_bar.value = hunger


func apply_survival_tick() -> void:
	hunger = maxf(0.0, hunger - HUNGER_LOSS_PER_TICK)
	health_tick_counter += 1

	if health_tick_counter >= HEALTH_TICKS_PER_LOSS:
		health_tick_counter = 0
		var health_loss := HEALTH_LOSS_PER_TICK
		if hunger < STARVATION_THRESHOLD:
			health_loss = STARVATION_HEALTH_LOSS_PER_TICK
		health = maxf(0.0, health - health_loss)

	apply_survival_values(health, hunger)


func apply_consumable_result(item_id: String, new_health: float, new_hunger: float) -> void:
	# Apply the server's absolute values on every peer; never add the bonus locally.
	apply_survival_values(new_health, new_hunger)

	var hold_point := find_child("HoldPoint", true, false)
	if hold_point != null and hold_point.get_child_count() > 0 and get_held_item_id() == item_id:
		hold_point.get_child(0).queue_free()

	update_held_item_prompt()


func _create_hunger_threshold_marker() -> void:
	if hunger_bar == null:
		return

	hunger_threshold_marker = ColorRect.new()
	hunger_threshold_marker.name = "StarvationThresholdMarker"
	hunger_threshold_marker.color = Color(1.0, 0.9, 0.2, 0.95)
	hunger_threshold_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hunger_threshold_marker.z_index = 10
	hunger_threshold_marker.anchor_left = STARVATION_THRESHOLD / 100.0
	hunger_threshold_marker.anchor_right = STARVATION_THRESHOLD / 100.0
	hunger_threshold_marker.anchor_top = 0.0
	hunger_threshold_marker.anchor_bottom = 1.0
	hunger_threshold_marker.offset_left = -2.0
	hunger_threshold_marker.offset_right = 2.0
	hunger_threshold_marker.offset_top = 0.0
	hunger_threshold_marker.offset_bottom = 0.0
	hunger_bar.add_child(hunger_threshold_marker)


func update_held_item_prompt() -> void:
	if not is_multiplayer_authority():
		drop_prompt.hide()
		return

	var hold_point := find_child("HoldPoint", true, false)
	var has_item := hold_point != null and hold_point.get_child_count() > 0
	if not has_item:
		drop_prompt.hide()
		return

	var item_id := get_held_item_id()
	if item_id in ["mushroom_common", "flower", "mushroom_laetiporus"]:
		drop_prompt.text = "Press F To Use  |  G To Drop"
	else:
		drop_prompt.text = "Press G To Drop"
	drop_prompt.show()


func get_held_item_id() -> String:
	var hold_point := find_child("HoldPoint", true, false)
	if hold_point == null or hold_point.get_child_count() == 0:
		return ""

	var held_item := hold_point.get_child(0)
	if held_item.find_child("Mushroom_Common2", true, false):
		return "mushroom_common"
	if held_item.find_child("Mushroom_Laetiporus2", true, false):
		return "mushroom_laetiporus"
	if held_item.find_child("Flower_4_Single2", true, false):
		return "flower"

	return ""


func apply_inventory_action(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= 4:
		return

	var inventory_ui = find_child("InvertoryUI", true, false)
	var hold_point := find_child("HoldPoint", true, false)
	var storage := get_node_or_null("InventoryStorage") as Node3D
	if inventory_ui == null or hold_point == null or storage == null:
		return

	var storage_slot := storage.get_node("Slot%d" % (slot_index + 1)) as Node3D
	var slot_is_full: bool = inventory_ui.is_slot_full(slot_index)
	var hands_are_full: bool = hold_point.get_child_count() > 0

	# Empty slot + item in hand: store that exact item instance.
	if not slot_is_full and hands_are_full:
		var held_item := hold_point.get_child(0) as Node3D
		var item_id := get_held_item_id()
		if item_id.is_empty() or not inventory_ui.store_item(slot_index, item_id):
			return

		held_item.reparent(storage_slot, false)
		held_item.hide()
		var body := held_item.get_node_or_null("StaticBody3D") as StaticBody3D
		var collision := held_item.get_node_or_null("StaticBody3D/CollisionShape3D") as CollisionShape3D
		if body:
			body.set_deferred("collision_layer", 0)
			body.set_deferred("collision_mask", 0)
		if collision:
			collision.set_deferred("disabled", true)
		var prompt := held_item.get_node_or_null("Label3D") as Label3D
		if prompt:
			prompt.hide()
		drop_prompt.visible = false
		return

	# Occupied slot + empty hands: return the stored item to the hand.
	if slot_is_full and not hands_are_full:
		if storage_slot.get_child_count() == 0:
			push_warning("Inventory slot data exists but its stored item is missing.")
			return

		var stored_item := storage_slot.get_child(0) as Node3D
		inventory_ui.remove_item(slot_index)
		stored_item.reparent(hold_point, false)
		stored_item.show()
		var stored_prompt := stored_item.get_node_or_null("Label3D") as Label3D
		if stored_prompt:
			stored_prompt.hide()
		drop_prompt.visible = is_multiplayer_authority()


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	check_hover()
	update_held_item_prompt()

	survival_tick_timer += delta
	if survival_tick_timer >= SURVIVAL_TICK_SECONDS:
		survival_tick_timer -= SURVIVAL_TICK_SECONDS
		request_survival_tick()

	if Input.is_action_just_pressed("use"):
		request_use_item()
	if rayCast.is_colliding():
		var target = get_interactable(rayCast.get_collider())
		if target and Input.is_action_just_pressed("interact"):
			var resource_network = get_tree().current_scene.get_node("ResourceNetwork")
			if multiplayer.is_server():
				resource_network.request_pickup(target.get_path(), get_path())
			else:
				resource_network.rpc_id(1, "request_pickup", target.get_path(), get_path())

	if not is_on_floor():
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	if Input.is_action_just_pressed("drop"):
		var resource_network = get_tree().current_scene.get_node("ResourceNetwork")
		if multiplayer.is_server():
			resource_network.request_drop(get_path())
		else:
			resource_network.rpc_id(1, "request_drop", get_path())

	var input_dir := Input.get_vector("left", "right", "forward", "backward")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
		if Input.is_action_pressed("sprint"):
			velocity.z *= SPRINT
			velocity.x *= SPRINT
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	move_and_slide()

func check_hover():
	if rayCast.is_colliding():
		var hover_collider = get_interactable(rayCast.get_collider())
		if hover_collider and hover_collider.has_method("show_prompt"):
			if current_interactable != hover_collider:
				hide_current_prompt()
				current_interactable = hover_collider
				current_interactable.show_prompt()
		else:
			hide_current_prompt()
	else:
		hide_current_prompt()

func hide_current_prompt():
	if current_interactable:
		current_interactable.hide_prompt()
		current_interactable = null

func apply_player_color() -> void:
	var color_index = (get_multiplayer_authority() - 1) % PLAYER_COLORS.size()
	var player_color = PLAYER_COLORS[color_index]
	var material = StandardMaterial3D.new()
	material.albedo_color = player_color
	$Body.material = material

func get_interactable(collider):
	if collider == null:
		return null
	if collider.has_method("interact"):
		return collider
	var parent = collider.get_parent()
	if parent and parent.has_method("interact"):
		return parent
	return null

func drop_item_at(item: Node3D, drop_position: Vector3) -> void:
	var hold_point = find_child("HoldPoint", true, false)
	if hold_point == null or item.get_parent() != hold_point:
		return

	item.reparent(get_tree().current_scene, true)
	item.global_position = drop_position

	var body = item.get_node("StaticBody3D")
	var collision = item.get_node("StaticBody3D/CollisionShape3D")
	body.set_deferred("collision_layer", 2)
	body.set_deferred("collision_mask", 2)
	collision.set_deferred("disabled", false)

	var mushroom_model = item.find_child("Mushroom_Common2", true, false)
	if mushroom_model:
		mushroom_model.rotation_degrees = Vector3.ZERO
		var random_rotation = randf_range(-25.0, 25.0)
		var tween = item.create_tween()
		tween.tween_property(
			mushroom_model,
			"rotation_degrees",
			Vector3(0, random_rotation, randf_range(-8.0, 8.0)),
			0.2
		)
		tween.tween_property(
			mushroom_model,
			"position:y",
			mushroom_model.position.y + 0.12,
			0.12
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(
			mushroom_model,
			"position:y",
			mushroom_model.position.y,
			0.12
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	item.is_being_picked_up = false
	drop_prompt.visible = false

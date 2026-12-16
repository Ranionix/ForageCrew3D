extends CharacterBody3D

@onready var pivot: Node3D = $CameraOrigin
@export var sens = 0.5
@onready var cam: Camera3D = $CameraOrigin/SpringArm3D/Camera3D
@onready var online_menu: Node3D = $"."
@onready var rayCast: RayCast3D = $CameraOrigin/SpringArm3D/Camera3D/RayCast3D
@onready var r_hand: MeshInstance3D = $"Body/R hand"
@onready var drop_prompt: Label = $"drop-prompt"

var current_interactable = null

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
	if not is_multiplayer_authority():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	cam.current = is_multiplayer_authority()
	add_to_group("player")
	drop_prompt.visible = false

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				request_inventory_store(0)
			KEY_2:
				request_inventory_store(1)
			KEY_3:
				request_inventory_store(2)
			KEY_4:
				request_inventory_store(3)

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		rotate_y(deg_to_rad(-event.relative.x * sens))
		pivot.rotate_x(deg_to_rad(-event.relative.y * sens))
		pivot.rotation.x = clamp(pivot.rotation.x, deg_to_rad(-90), deg_to_rad(45))

func request_inventory_store(slot_index: int) -> void:
	var inventory_ui = find_child("InvertoryUI", true, false)
	if inventory_ui == null:
		return

	if inventory_ui.is_slot_full(slot_index):
		inventory_ui.show_full_message(slot_index + 1)
		return

	var hold_point := find_child("HoldPoint", true, false)
	if hold_point == null or hold_point.get_child_count() == 0:
		return

	var resource_network = get_tree().current_scene.get_node_or_null("ResourceNetwork")
	if resource_network == null:
		push_warning("ResourceNetwork was not found.")
		return

	if multiplayer.is_server():
		resource_network.request_store_item(get_path(), slot_index)
	else:
		resource_network.rpc_id(1, "request_store_item", get_path(), slot_index)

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

func store_held_item(slot_index: int, item_id: String) -> void:
	var inventory_ui = find_child("InvertoryUI", true, false)
	if inventory_ui == null or not inventory_ui.store_item(slot_index, item_id):
		return

	var hold_point := find_child("HoldPoint", true, false)
	if hold_point and hold_point.get_child_count() > 0:
		hold_point.get_child(0).queue_free()

	drop_prompt.visible = false

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	check_hover()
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

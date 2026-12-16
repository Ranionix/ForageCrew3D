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
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
		
	if event is InputEventMouseMotion:
		rotate_y(deg_to_rad(-event.relative.x * sens))
		pivot.rotate_x(deg_to_rad(-event.relative.y * sens))
		pivot.rotation.x = clamp(pivot.rotation.x, deg_to_rad(-90),deg_to_rad(45))
	
func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	check_hover()
	if rayCast.is_colliding():
		var target = get_interactable(rayCast.get_collider())
		if target:
			if Input.is_action_just_pressed("interact"):
				var resource_network = get_tree().current_scene.get_node("ResourceNetwork")

				if multiplayer.is_server():
					resource_network.request_pickup(target.get_path(), get_path())
				else:
					resource_network.rpc_id(
					1,
					"request_pickup",
					target.get_path(),
					get_path()
					)
		
	
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta
	
	# Handle jump.
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		
	if Input.is_action_just_pressed("drop"):
		drop_item()
		
	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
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
	

func drop_item():
	var hold_point = find_child("HoldPoint", true, false)

	if hold_point == null or hold_point.get_child_count() == 0:
		return

	var item = hold_point.get_child(0)

	item.reparent(get_tree().current_scene, true)

	var drop_position = global_position - global_basis.z * 1.2

	var space = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(
		drop_position + Vector3.UP * 2.0,
		drop_position + Vector3.DOWN * 10.0
	)

	query.collision_mask = 2

	var result = space.intersect_ray(query)

	if result:
		item.global_position = result.position + Vector3.UP * 0.05
	else:
		item.global_position = drop_position + Vector3.UP * 0.05

	var body = item.get_node("StaticBody3D")
	var collision = item.get_node("StaticBody3D/CollisionShape3D")

	body.set_deferred("collision_layer", 2)
	body.set_deferred("collision_mask", 2)
	collision.set_deferred("disabled", false)
	# Small random landing rotation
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

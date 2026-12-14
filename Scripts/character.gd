extends CharacterBody3D

@onready var pivot: Node3D = $CameraOrigin
@export var sens = 0.5
@onready var cam: Camera3D = $CameraOrigin/SpringArm3D/Camera3D
@onready var online_menu: Node3D = $"."
@onready var rayCast: RayCast3D = $CameraOrigin/SpringArm3D/Camera3D/RayCast3D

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
	
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		rotate_y(deg_to_rad(-event.relative.x * sens))
		pivot.rotate_x(deg_to_rad(-event.relative.y * sens))
		pivot.rotation.x = clamp(pivot.rotation.x, deg_to_rad(-90),deg_to_rad(45))
	
func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	check_hover()
	if rayCast.is_colliding():
		var target = rayCast.get_collider()
		if target and target.has_method("interact"):
			print("pickable")
			if Input.is_action_just_pressed("interact"):
				target.interact()

	
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta
	
	# Handle jump.
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		
	if Input.is_action_just_pressed("quit"):
		get_tree().quit()
		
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
		var hover_collider = rayCast.get_collider()
		if hover_collider and is_instance_valid(hover_collider) and hover_collider.has_method("interact") and hover_collider.has_method("show_prompt"):
			if current_interactable != hover_collider:
				if current_interactable:
					current_interactable.hide_prompt()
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

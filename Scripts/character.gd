extends CharacterBody3D

@onready var pivot: Node3D = $CameraOrigin
@export var sens = 0.5
@onready var cam: Camera3D = $CameraOrigin/SpringArm3D/Camera3D
@onready var online_menu: Node3D = $"."
@onready var rayCast: RayCast3D = $CameraOrigin/SpringArm3D/Camera3D/RayCast3D
@onready var r_hand: MeshInstance3D = $"Body/R hand"
@onready var drop_prompt: Label = $"drop-prompt"
@onready var username_label: Label3D = $UsernameLabel

var current_interactable = null
var is_picking_up: bool = false
var is_dead: bool = false
var spectate_targets: Array[Node3D] = []
var spectate_index: int = 0
var spectate_refresh_timer: float = 0.0
var spectator_label: Label
var footstep_player: AudioStreamPlayer
var sprint_player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer
var death_player: AudioStreamPlayer
var footstep_timer: float = 0.0
var was_on_floor: bool = true
var esc_menu: CanvasLayer
var esc_menu_open: bool = false

const ESC_MENU_SCENE: PackedScene = preload("res://Scenes/esc_menu.tscn")

const FOOTSTEP_SOUND: AudioStream = preload("res://Assets/SFX/FootSteps.mp3")
const SPRINT_SOUND: AudioStream = preload("res://Assets/SFX/Sprint.mp3")
const JUMP_UP_SOUND: AudioStream = preload("res://Assets/SFX/JumpUp.mp3")
const JUMP_LANDING_SOUND: AudioStream = preload("res://Assets/SFX/JumpLanding.mp3")
const GAME_SFX: Dictionary = {
	"mushroom_common": preload("res://Assets/SFX/MushroomPickup.mp3"),
	"mushroom_laetiporus": preload("res://Assets/SFX/LaetiporusPickup.wav"),
	"flower": preload("res://Assets/SFX/FlowePickup.mp3"),
	"eat_mushroom": preload("res://Assets/SFX/MushroomsUse-eat.mp3"),
	"eat_flower": preload("res://Assets/SFX/FlowerUse-eat.mp3"),
	"slot": preload("res://Assets/SFX/ItemSnappingIntoSlot.mp3"),
	"paper": preload("res://Assets/SFX/PaperRustling.mp3"),
	"death": preload("res://Assets/SFX/Death.mp3"),
	"jump_up": JUMP_UP_SOUND,
	"jump_landing": JUMP_LANDING_SOUND
}

@onready var health_bar: ProgressBar = $"CharacterUI/HUD/VBoxContainer/HealthBar"
@onready var hunger_bar: ProgressBar = $"CharacterUI/HUD/VBoxContainer/Hunger"

const SURVIVAL_TICK_SECONDS: float = 1.0
const HUNGER_LOSS_PER_TICK: float = 1.0
const HUNGER_DRAIN_INTERVAL: float = 5.0
const NIGHT_DRAIN_MULTIPLIER: float = 0.5
const STARVATION_HP_LOSS_PER_SECOND: float = 1.0
const STARVATION_THRESHOLD: float = 30.0

var health: float = 100.0
var hunger: float = 100.0
var survival_tick_timer: float = 0.0
var hunger_drain_accumulator: float = 0.0
var hunger_threshold_marker: ColorRect
var day_counter_label: Label
var player_username: String = "Survivor"
var consumed_items: int = 0
var survival_time_seconds: float = 0.0
var hp_lost_total: float = 0.0
var collected_items: Dictionary = {
	"mushroom_common": 0,
	"mushroom_laetiporus": 0,
	"flower": 0
}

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
	username_label.text = player_username
	_ensure_inventory_storage()
	add_to_group("player")
	drop_prompt.hide()
	apply_survival_values(100.0, 100.0)
	# Every peer creates this player so all players hear any death event.
	death_player = AudioStreamPlayer.new()
	death_player.name = "DeathSFX"
	death_player.stream = preload("res://Assets/SFX/Death.mp3")
	death_player.volume_db = -8.0
	add_child(death_player)
	if not is_multiplayer_authority():
		cam.current = false
		var hud := find_child("HUD", true, false) as Control
		if hud:
			hud.hide()
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	cam.current = true
	_create_hunger_threshold_marker()
	_create_day_counter()
	update_held_item_prompt()
	_setup_character_audio()
	_setup_esc_menu()

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle_esc_menu()
		get_viewport().set_input_as_handled()
		return

	if esc_menu_open:
		return

	if is_dead:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_LEFT:
					_cycle_spectate_target(-1)
				KEY_RIGHT:
					_cycle_spectate_target(1)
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


func _setup_esc_menu() -> void:
	esc_menu = ESC_MENU_SCENE.instantiate() as CanvasLayer
	add_child(esc_menu)
	# The scene's Root Control starts hidden; keep the CanvasLayer active so it can be shown later.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _toggle_esc_menu() -> void:
	if esc_menu == null:
		return
	esc_menu_open = not esc_menu_open
	esc_menu.get_node("Root").visible = esc_menu_open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if esc_menu_open else Input.MOUSE_MODE_CAPTURED


func _setup_character_audio() -> void:
	footstep_player = AudioStreamPlayer.new()
	footstep_player.name = "FootstepSFX"
	footstep_player.stream = FOOTSTEP_SOUND
	footstep_player.volume_db = -3.0
	add_child(footstep_player)

	sprint_player = AudioStreamPlayer.new()
	sprint_player.name = "SprintSFX"
	sprint_player.stream = SPRINT_SOUND
	sprint_player.volume_db = -17.0
	if sprint_player.stream is AudioStreamMP3:
		(sprint_player.stream as AudioStreamMP3).loop = true
	add_child(sprint_player)

	sfx_player = AudioStreamPlayer.new()
	sfx_player.name = "GameplaySFX"
	sfx_player.volume_db = -8.0
	add_child(sfx_player)


func play_game_sfx(sound_key: String) -> void:
	if not is_multiplayer_authority() or sfx_player == null:
		return
	var stream := GAME_SFX.get(sound_key) as AudioStream
	if stream == null:
		return
	sfx_player.stop()
	sfx_player.stream = stream
	sfx_player.play()


func _update_movement_audio(delta: float, is_moving: bool, is_sprinting: bool) -> void:
	if is_sprinting and is_moving:
		footstep_timer = 0.0
		if sprint_player and not sprint_player.playing:
			sprint_player.play()
		return

	if sprint_player and sprint_player.playing:
		sprint_player.stop()

	if is_moving:
		footstep_timer += delta
		if footstep_timer >= 0.42 and footstep_player and not footstep_player.playing:
			footstep_timer = 0.0
			footstep_player.pitch_scale = randf_range(0.94, 1.06)
			footstep_player.play()
	else:
		# Do not stop a footstep sample that is already playing. Let it finish.
		footstep_timer = 0.0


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

	# Reading the paper is a local UI action; it does not consume or remove it.
	if item_id == "tutorial_paper":
		var hold_point := find_child("HoldPoint", true, false)
		if hold_point and hold_point.get_child_count() > 0:
			var paper := hold_point.get_child(0)
			if paper.has_method("open_tutorial"):
				paper.open_tutorial(self)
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


func apply_survival_tick(is_night: bool) -> void:
	if is_dead:
		return

	var hp_before_tick := health
	var drain_multiplier: float = NIGHT_DRAIN_MULTIPLIER if is_night else 1.0

	# Hunger loses 1% per 5 seconds during the day (half as fast at night).
	hunger_drain_accumulator += drain_multiplier
	if hunger_drain_accumulator >= HUNGER_DRAIN_INTERVAL:
		hunger_drain_accumulator -= HUNGER_DRAIN_INTERVAL
		hunger = maxf(0.0, hunger - HUNGER_LOSS_PER_TICK)

	# Below 30% hunger, HP loses 1% each second (half as fast at night).
	if hunger < STARVATION_THRESHOLD:
		health = maxf(0.0, health - STARVATION_HP_LOSS_PER_SECOND * drain_multiplier)

	hp_lost_total += maxf(0.0, hp_before_tick - health)
	apply_survival_values(health, hunger)


func apply_player_profile(new_username: String) -> void:
	player_username = new_username
	username_label.text = player_username


func apply_collection_data(new_counts: Dictionary) -> void:
	collected_items = new_counts.duplicate(true)


func apply_death_state() -> void:
	if is_dead:
		return
	is_dead = true
	velocity = Vector3.ZERO
	drop_prompt.hide()
	if death_player:
		death_player.stop()
		death_player.play()

	var collider := get_node_or_null("Collider") as CollisionShape3D
	if collider:
		collider.set_deferred("disabled", true)
	var body_model := get_node_or_null("Body") as Node3D
	if body_model:
		body_model.hide()
	if username_label:
		username_label.hide()

	if not is_multiplayer_authority():
		return

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var inventory_ui := find_child("InvertoryUI", true, false) as CanvasItem
	if inventory_ui:
		inventory_ui.hide()
	var hud_bars := find_child("VBoxContainer", true, false) as CanvasItem
	if hud_bars:
		hud_bars.hide()

	_create_spectator_label()
	_refresh_spectate_targets()


func _create_spectator_label() -> void:
	var hud := find_child("HUD", true, false) as Control
	if hud == null:
		return
	spectator_label = Label.new()
	spectator_label.name = "SpectatorInstructions"
	spectator_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	spectator_label.offset_left = -300.0
	spectator_label.offset_top = -105.0
	spectator_label.offset_right = 300.0
	spectator_label.offset_bottom = -55.0
	spectator_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spectator_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	spectator_label.add_theme_font_size_override("font_size", 24)
	spectator_label.add_theme_color_override("font_color", Color.WHITE)
	spectator_label.add_theme_color_override("font_outline_color", Color.BLACK)
	spectator_label.add_theme_constant_override("outline_size", 5)
	hud.add_child(spectator_label)


func _refresh_spectate_targets() -> void:
	spectate_targets.clear()
	for candidate in get_tree().get_nodes_in_group("player"):
		if candidate == self or not is_instance_valid(candidate):
			continue
		if candidate.get("is_dead") == true:
			continue
		spectate_targets.append(candidate as Node3D)

	if spectate_targets.is_empty():
		cam.current = true
		if spectator_label:
			spectator_label.text = "You are dead\nWaiting for another survivor..."
		return

	spectate_index = clampi(spectate_index, 0, spectate_targets.size() - 1)
	_set_spectate_target()


func _set_spectate_target() -> void:
	if spectate_targets.is_empty():
		return
	var target := spectate_targets[spectate_index]
	if not is_instance_valid(target) or target.get("is_dead") == true:
		_refresh_spectate_targets()
		return
	var target_camera := target.get_node_or_null("CameraOrigin/SpringArm3D/Camera3D") as Camera3D
	if target_camera:
		target_camera.make_current()
		if spectator_label:
			spectator_label.text = "Spectating Player %s\n← / → Switch player" % target.name


func _cycle_spectate_target(direction: int) -> void:
	_refresh_spectate_targets()
	if spectate_targets.is_empty():
		return
	spectate_index = posmod(spectate_index + direction, spectate_targets.size())
	_set_spectate_target()


func _process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	_update_day_counter()
	if not is_dead:
		return
	spectate_refresh_timer += delta
	if spectate_refresh_timer >= 0.5:
		spectate_refresh_timer = 0.0
		if spectate_targets.is_empty() or spectate_index >= spectate_targets.size() or not is_instance_valid(spectate_targets[spectate_index]) or spectate_targets[spectate_index].get("is_dead") == true:
			_refresh_spectate_targets()


func apply_consumable_result(item_id: String, new_health: float, new_hunger: float) -> void:
	# Apply the server's absolute values on every peer; never add the bonus locally.
	apply_survival_values(new_health, new_hunger)
	if is_multiplayer_authority():
		play_game_sfx("eat_flower" if item_id == "flower" else "eat_mushroom")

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


func _create_day_counter() -> void:
	var hud := find_child("HUD", true, false) as Control
	if hud == null:
		return

	day_counter_label = Label.new()
	day_counter_label.name = "DayCounter"
	day_counter_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	day_counter_label.anchor_left = 1.0
	day_counter_label.anchor_right = 1.0
	day_counter_label.offset_left = -190.0
	day_counter_label.offset_top = 18.0
	day_counter_label.offset_right = -24.0
	day_counter_label.offset_bottom = 58.0
	day_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	day_counter_label.add_theme_font_size_override("font_size", 26)
	day_counter_label.add_theme_color_override("font_color", Color.WHITE)
	day_counter_label.add_theme_color_override("font_outline_color", Color.BLACK)
	day_counter_label.add_theme_constant_override("outline_size", 5)
	hud.add_child(day_counter_label)
	_update_day_counter()


func _update_day_counter() -> void:
	if day_counter_label == null:
		return
	var world := get_tree().current_scene
	if world and world.has_method("get_day_number"):
		day_counter_label.text = "Day %d" % world.get_day_number()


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
	if item_id == "tutorial_paper":
		drop_prompt.text = "Press F To Read  |  G To Drop"
	elif item_id in ["mushroom_common", "flower", "mushroom_laetiporus"]:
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
	if held_item.is_in_group("tutorial_paper"):
		return "tutorial_paper"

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

		play_game_sfx("slot")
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

		play_game_sfx("slot")
		var stored_item := storage_slot.get_child(0) as Node3D
		inventory_ui.remove_item(slot_index)
		stored_item.reparent(hold_point, false)
		stored_item.show()
		var stored_prompt := stored_item.get_node_or_null("Label3D") as Label3D
		if stored_prompt:
			stored_prompt.hide()
		drop_prompt.visible = is_multiplayer_authority()


func _physics_process(delta: float) -> void:
	# A peer can be disconnected while its character is being removed.
	# Never ask CharacterBody3D/Jolt to move a body outside the active scene tree.
	if not is_inside_tree() or is_queued_for_deletion():
		set_physics_process(false)
		return
	if not is_multiplayer_authority() or is_dead:
		return
	if esc_menu_open:
		survival_tick_timer += delta
		if survival_tick_timer >= SURVIVAL_TICK_SECONDS:
			survival_tick_timer -= SURVIVAL_TICK_SECONDS
			request_survival_tick()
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
			var current_world := get_tree().current_scene
			if current_world == null:
				return
			var resource_network = current_world.get_node_or_null("ResourceNetwork")
			if resource_network == null:
				return
			# The field guide is a shared world interaction, not an inventory pickup.
			if target.is_in_group("field_guide"):
				if multiplayer.is_server():
					resource_network.request_open_field_guide(target.get_path(), get_path())
				else:
					resource_network.rpc_id(1, "request_open_field_guide", target.get_path(), get_path())
			else:
				if multiplayer.is_server():
					resource_network.request_pickup(target.get_path(), get_path())
				else:
					resource_network.rpc_id(1, "request_pickup", target.get_path(), get_path())

	var was_grounded := is_on_floor()
	if not was_grounded:
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("jump") and was_grounded:
		velocity.y = JUMP_VELOCITY
		play_game_sfx("jump_up")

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
		var should_sprint := Input.is_action_pressed("sprint") and hunger >= STARVATION_THRESHOLD
		if should_sprint:
			velocity.z *= SPRINT
			velocity.x *= SPRINT
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	move_and_slide()
	var landed := not was_grounded and is_on_floor()
	if landed:
		play_game_sfx("jump_landing")
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving_on_ground := is_on_floor() and horizontal_speed > 0.2
	var sprinting_on_ground := moving_on_ground and Input.is_action_pressed("sprint") and hunger >= STARVATION_THRESHOLD
	_update_movement_audio(delta, moving_on_ground, sprinting_on_ground)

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
	item.show()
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

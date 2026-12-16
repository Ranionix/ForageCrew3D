extends Node3D

const CHARACTER = preload("uid://txiqvo8ar4u")

@export var full_day_length_seconds: float = 600.0
const GAME_DURATION_DAYS: int = 3
const USERNAME_ADJECTIVES: Array[String] = ["Misty", "Mossy", "Sleepy", "Lucky", "Rusty", "Sunny", "Tiny", "Wild", "Quiet", "Brave"]
const USERNAME_NOUNS: Array[String] = ["Mushroom", "Fox", "Otter", "Fern", "Badger", "Pine", "Squirrel", "Beetle", "Raven", "Frog"]
@export_range(0.0, 1.0) var night_start_fraction: float = 0.5
@export var night_light_energy: float = 0.12
@export var night_drain_multiplier: float = 0.5

var players: Array[CharacterBody3D] = []
var pending_player_profiles: Dictionary = {}
var world_time_seconds: float = 0.0
var day_number: int = 1
var is_night: bool = false
var time_sync_timer: float = 0.0
var day_light: DirectionalLight3D
var world_environment: WorldEnvironment
var initial_light_rotation: Vector3
var initial_light_energy: float = 1.0
var initial_ambient_energy: float = 1.0
var initial_background_energy: float = 1.0


func _ready() -> void:
	_show_level_loading_screen()
	day_light = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	world_environment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if day_light:
		initial_light_rotation = day_light.rotation
		initial_light_energy = day_light.light_energy
	if world_environment and world_environment.environment:
		initial_ambient_energy = world_environment.environment.ambient_light_energy
		initial_background_energy = world_environment.environment.background_energy_multiplier

	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if multiplayer.is_server():
		_start_server_player_spawning()
	_update_day_night_visuals()


func _process(delta: float) -> void:
	if multiplayer.is_server():
		if not is_game_time_complete():
			world_time_seconds = minf(world_time_seconds + delta, full_day_length_seconds * GAME_DURATION_DAYS - 0.001)
		time_sync_timer += delta
		if time_sync_timer >= 1.0:
			time_sync_timer = 0.0
			# Keep clients synchronized even after the three-day clock stops.
			rpc("sync_world_clock", world_time_seconds)
	_update_day_night_visuals()


@rpc("authority", "call_remote", "unreliable")
func sync_world_clock(server_time: float) -> void:
	if multiplayer.is_server():
		return
	world_time_seconds = server_time


func get_day_number() -> int:
	return mini(int(floor(world_time_seconds / full_day_length_seconds)) + 1, GAME_DURATION_DAYS)


func is_game_time_complete() -> bool:
	return world_time_seconds >= full_day_length_seconds * GAME_DURATION_DAYS - 0.001


func is_night_time() -> bool:
	return is_night


func _update_day_night_visuals() -> void:
	if full_day_length_seconds <= 0.0:
		return

	day_number = get_day_number()
	var cycle_progress := fposmod(world_time_seconds, full_day_length_seconds) / full_day_length_seconds
	is_night = cycle_progress >= night_start_fraction

	if day_light:
		var sun_angle := cycle_progress * TAU
		day_light.rotation = initial_light_rotation + Vector3(sun_angle, 0.0, 0.0)
		var daylight_factor := 1.0
		if is_night:
			daylight_factor = night_light_energy
		else:
			daylight_factor = lerpf(1.0, night_light_energy, clampf(cycle_progress / night_start_fraction, 0.0, 1.0) * 0.25)
		day_light.light_energy = initial_light_energy * daylight_factor

	if world_environment and world_environment.environment:
		var ambient_factor := 0.35 if is_night else 1.0
		world_environment.environment.ambient_light_energy = initial_ambient_energy * ambient_factor
		world_environment.environment.background_energy_multiplier = initial_background_energy * (0.55 if is_night else 1.0)


func on_host_created() -> void:
	_start_server_player_spawning()


func _start_server_player_spawning() -> void:
	if not has_node(str(multiplayer.get_unique_id())):
		spawn_player(multiplayer.get_unique_id())
	if not multiplayer.peer_connected.is_connected(spawn_player):
		multiplayer.peer_connected.connect(spawn_player)


func spawn_player(peer_id: int) -> void:
	if has_node(str(peer_id)):
		return
	var new_player := CHARACTER.instantiate() as CharacterBody3D
	new_player.name = str(peer_id)
	new_player.player_username = _generate_player_username()
	add_child(new_player)
	initialize_player(new_player)
	rpc("sync_player_profile", new_player.get_path(), new_player.player_username)


func initialize_player(player: CharacterBody3D) -> void:
	player.position = $SpawnPoint.position
	if not players.has(player):
		players.append(player)


func _generate_player_username() -> String:
	return "%s%s%03d" % [
		USERNAME_ADJECTIVES.pick_random(),
		USERNAME_NOUNS.pick_random(),
		randi_range(100, 999)
	]


@rpc("authority", "call_local", "reliable")
func sync_player_profile(player_path: NodePath, username: String) -> void:
	var player := get_node_or_null(player_path)
	if player:
		player.apply_player_profile(username)
	else:
		# The profile RPC can arrive just before the MultiplayerSpawner finishes
		# creating the remote player. Keep it until the spawned signal arrives.
		pending_player_profiles[str(player_path)] = username


func _show_level_loading_screen() -> void:
	var layer := CanvasLayer.new()
	layer.name = "LevelLoadingScreen"
	layer.layer = 100
	add_child(layer)

	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.015, 0.035, 0.055, 1.0)
	layer.add_child(background)

	var title := Label.new()
	title.text = "LOADING ISLAND"
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.offset_left = -240.0
	title.offset_top = -45.0
	title.offset_right = 240.0
	title.offset_bottom = 15.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color.WHITE)
	background.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Preparing the world..."
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	subtitle.offset_left = -240.0
	subtitle.offset_top = 18.0
	subtitle.offset_right = 240.0
	subtitle.offset_bottom = 55.0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)
	subtitle.add_theme_color_override("font_color", Color(0.8, 0.9, 0.95))
	background.add_child(subtitle)

	_fade_loading_screen(layer)


func _fade_loading_screen(layer: CanvasLayer) -> void:
	await get_tree().create_timer(1.0).timeout

	# CanvasLayer is not a CanvasItem, so fade its full-screen ColorRect instead.
	var background := layer.get_node_or_null("ColorRect") as ColorRect
	if background == null:
		layer.queue_free()
		return

	var tween := create_tween()
	tween.tween_property(background, "modulate:a", 0.0, 0.6)
	await tween.finished
	layer.queue_free()


func _on_multiplayer_spawner_spawned(node: Node) -> void:
	if node is CharacterBody3D:
		initialize_player(node)
		var profile_key := str(node.get_path())
		if pending_player_profiles.has(profile_key):
			node.apply_player_profile(str(pending_player_profiles[profile_key]))
			pending_player_profiles.erase(profile_key)


func _on_peer_disconnected(peer_id: int) -> void:
	var player = get_node_or_null(str(peer_id))
	if player:
		players.erase(player)
		player.queue_free()

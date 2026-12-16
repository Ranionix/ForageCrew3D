extends Node3D

const CHARACTER = preload("uid://txiqvo8ar4u")

@export var full_day_length_seconds: float = 600.0
@export_range(0.0, 1.0) var night_start_fraction: float = 0.5
@export var night_light_energy: float = 0.12
@export var night_drain_multiplier: float = 0.5

var players: Array[CharacterBody3D] = []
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
	day_light = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	world_environment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if day_light:
		initial_light_rotation = day_light.rotation
		initial_light_energy = day_light.light_energy
	if world_environment and world_environment.environment:
		initial_ambient_energy = world_environment.environment.ambient_light_energy
		initial_background_energy = world_environment.environment.background_energy_multiplier

	Networking.host_created.connect(on_host_created)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_update_day_night_visuals()


func _process(delta: float) -> void:
	if multiplayer.is_server():
		world_time_seconds += delta
		time_sync_timer += delta
		if time_sync_timer >= 1.0:
			time_sync_timer = 0.0
			rpc("sync_world_clock", world_time_seconds)
	_update_day_night_visuals()


@rpc("authority", "call_remote", "unreliable")
func sync_world_clock(server_time: float) -> void:
	if multiplayer.is_server():
		return
	world_time_seconds = server_time


func get_day_number() -> int:
	return int(floor(world_time_seconds / full_day_length_seconds)) + 1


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
	spawn_player(multiplayer.get_unique_id())
	multiplayer.peer_connected.connect(spawn_player)


func spawn_player(peer_id: int) -> void:
	if has_node(str(peer_id)):
		return
	var new_player := CHARACTER.instantiate() as CharacterBody3D
	new_player.name = str(peer_id)
	add_child(new_player)
	initialize_player(new_player)


func initialize_player(player: CharacterBody3D) -> void:
	player.position = $SpawnPoint.position
	players.append(player)


func _on_multiplayer_spawner_spawned(node: Node) -> void:
	if node is CharacterBody3D:
		initialize_player(node)


func _on_peer_disconnected(peer_id: int) -> void:
	var player = get_node_or_null(str(peer_id))
	if player:
		players.erase(player)
		player.queue_free()

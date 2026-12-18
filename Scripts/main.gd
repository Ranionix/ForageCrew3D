extends Node3D

const CHARACTER = preload("uid://txiqvo8ar4u")

@export var full_day_length_seconds: float = 600.0
const GAME_DURATION_DAYS: int = 3
const USERNAME_ADJECTIVES: Array[String] = ["Misty", "Mossy", "Sleepy", "Lucky", "Rusty", "Sunny", "Tiny", "Wild", "Quiet", "Brave"]
const USERNAME_NOUNS: Array[String] = ["Mushroom", "Fox", "Otter", "Fern", "Badger", "Pine", "Squirrel", "Beetle", "Raven", "Frog"]
@export_range(0.0, 1.0) var night_start_fraction: float = 0.5
@export var night_light_energy: float = 0.12
@export var night_drain_multiplier: float = 0.5
@export var water_surface_height: float = 83.58
@export var player_body_height: float = 2.4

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
var results_sent: bool = false
var game_ended_early: bool = false

var music_player_a: AudioStreamPlayer
var music_player_b: AudioStreamPlayer
var current_music_player: AudioStreamPlayer
var current_music_key: String = ""
var music_transition_tween: Tween
var ambience_players: Array[AudioStreamPlayer] = []

const AMBIENCE_TRACKS: Array[AudioStream] = [
	preload("res://Assets/SFX/CalmWaves.mp3"),
	preload("res://Assets/SFX/EasyBreeze.mp3")
]

const MUSIC_TRACKS: Dictionary = {
	"morning": preload("res://Assets/SFX/MorningBackground.mp3"),
	"day": preload("res://Assets/SFX/Background.mp3"),
	"sunset": preload("res://Assets/SFX/SunsetBackground.mp3"),
	"night": preload("res://Assets/SFX/NightBackground.mp3")
}
const MUSIC_VOLUME_DB: float = -28.0
const MUSIC_CROSSFADE_SECONDS: float = 3.0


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
	if not Networking.connection_failed.is_connected(_on_network_connection_failed):
		Networking.connection_failed.connect(_on_network_connection_failed)
	if multiplayer.is_server():
		_start_server_player_spawning()
	_setup_background_music()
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
	if multiplayer.is_server() and is_game_time_complete() and not results_sent:
		_finish_game()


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


func is_player_fully_underwater(player: CharacterBody3D) -> bool:
	return player.global_position.y + player_body_height < water_surface_height


func check_all_players_dead() -> void:
	if not multiplayer.is_server() or results_sent or players.is_empty():
		return
	for player in players:
		if is_instance_valid(player) and not player.is_dead:
			return
	game_ended_early = true
	_finish_game()


func _setup_background_music() -> void:
	music_player_a = AudioStreamPlayer.new()
	music_player_a.name = "BackgroundMusicA"
	music_player_a.bus = "Master"
	music_player_a.volume_db = -40.0
	add_child(music_player_a)

	music_player_b = AudioStreamPlayer.new()
	music_player_b.name = "BackgroundMusicB"
	music_player_b.bus = "Master"
	music_player_b.volume_db = -40.0
	add_child(music_player_b)

	for i in range(AMBIENCE_TRACKS.size()):
		var ambience := AudioStreamPlayer.new()
		ambience.name = "IslandAmbience%d" % (i + 1)
		ambience.stream = AMBIENCE_TRACKS[i]
		if ambience.stream is AudioStreamMP3:
			(ambience.stream as AudioStreamMP3).loop = true
		# Keep the island ambience clearly audible above the quiet music.
		ambience.volume_db = -15.0 if i == 0 else -18.0
		add_child(ambience)
		ambience.play()
		ambience_players.append(ambience)


func _update_background_music(cycle_progress: float) -> void:
	# Daytime music plays for the first 40% of daylight, sunset is the final 10%,
	# and the night track plays for the second half of each day.
	var desired_track := "morning"
	if cycle_progress >= night_start_fraction:
		desired_track = "night"
	elif cycle_progress >= night_start_fraction - 0.1:
		desired_track = "sunset"
	elif cycle_progress >= 0.2:
		desired_track = "day"

	if desired_track == current_music_key:
		return
	_play_background_track(desired_track)


func _play_background_track(track_key: String) -> void:
	var next_player := music_player_b if current_music_player == music_player_a else music_player_a
	var old_player := current_music_player
	var stream := MUSIC_TRACKS.get(track_key) as AudioStream
	if stream == null:
		return

	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true

	if music_transition_tween and music_transition_tween.is_running():
		music_transition_tween.kill()

	next_player.stop()
	next_player.stream = stream
	next_player.volume_db = -40.0
	next_player.play()
	current_music_player = next_player
	current_music_key = track_key

	music_transition_tween = create_tween()
	music_transition_tween.set_parallel(true)
	music_transition_tween.tween_property(next_player, "volume_db", MUSIC_VOLUME_DB, MUSIC_CROSSFADE_SECONDS)
	if old_player and old_player.playing:
		music_transition_tween.tween_property(old_player, "volume_db", -40.0, MUSIC_CROSSFADE_SECONDS)
		music_transition_tween.chain().tween_callback(old_player.stop)


func _update_day_night_visuals() -> void:
	if full_day_length_seconds <= 0.0:
		return

	day_number = get_day_number()
	var cycle_progress := fposmod(world_time_seconds, full_day_length_seconds) / full_day_length_seconds
	is_night = cycle_progress >= night_start_fraction
	_update_background_music(cycle_progress)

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
	var existing_players := players.duplicate()
	add_child(new_player)
	initialize_player(new_player)

	# A player joining later must also receive profiles for players who were
	# already in the world (especially the host, whose first profile RPC
	# happened before this client entered the game scene).
	for existing_player in existing_players:
		if is_instance_valid(existing_player):
			rpc_id(peer_id, "sync_player_profile", existing_player.get_path(), existing_player.player_username)

	# Send the new player's profile to every peer. The receiver queues it if
	# MultiplayerSpawner has not created that player node yet.
	rpc("sync_player_profile", new_player.get_path(), new_player.player_username)
	if peer_id != multiplayer.get_unique_id():
		_send_player_profiles_to_peer(peer_id)


func _send_player_profiles_to_peer(peer_id: int) -> void:
	# Retry briefly because the joining client may still be changing from the
	# online menu into this scene when the peer_connected signal fires.
	for attempt in range(6):
		await get_tree().create_timer(0.5).timeout
		if not multiplayer.get_peers().has(peer_id):
			return
		for existing_player in players:
			if is_instance_valid(existing_player):
				rpc_id(peer_id, "sync_player_profile", existing_player.get_path(), existing_player.player_username)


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


func _finish_game() -> void:
	if results_sent:
		return
	results_sent = true
	rpc("show_results_scene", _build_match_results())


func _build_match_results() -> Dictionary:
	var all_players: Array[Dictionary] = []
	var survivors: Array[Dictionary] = []
	var dead_players: Array[Dictionary] = []

	for player in players:
		if not is_instance_valid(player):
			continue
		var pickup_total := 0
		for amount in player.collected_items.values():
			pickup_total += int(amount)
		var entry := {
			"peer_id": player.name.to_int(),
			"username": player.player_username,
			"pickups": pickup_total,
			"consumed": int(player.consumed_items),
			"survival_seconds": int(player.survival_time_seconds),
			"hp_lost": int(round(player.hp_lost_total)),
			"dead": player.is_dead,
			"score": 0,
			"place": 0
		}
		all_players.append(entry)
		if player.is_dead:
			dead_players.append(entry)
		else:
			survivors.append(entry)

	# If everyone died before Day 3 ended, rank all players using the data
	# collected up to their deaths. Otherwise, only living players can win.
	var ranking_pool: Array[Dictionary] = survivors if not survivors.is_empty() else all_players
	_award_category_points(ranking_pool, "pickups")
	_award_category_points(ranking_pool, "consumed")
	_award_category_points(ranking_pool, "survival_seconds")

	ranking_pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.score) != int(b.score):
			return int(a.score) > int(b.score)
		if int(a.pickups) != int(b.pickups):
			return int(a.pickups) > int(b.pickups)
		if int(a.consumed) != int(b.consumed):
			return int(a.consumed) > int(b.consumed)
		if int(a.survival_seconds) != int(b.survival_seconds):
			return int(a.survival_seconds) > int(b.survival_seconds)
		return int(a.peer_id) < int(b.peer_id)
	)

	for i in range(ranking_pool.size()):
		ranking_pool[i]["place"] = i + 1

	var awards := {}
	if not ranking_pool.is_empty():
		var pickup_leader := _player_with_highest(ranking_pool, "pickups")
		var consumption_leader := _player_with_highest(ranking_pool, "consumed")
		awards["longest_survivor"] = _player_with_highest(ranking_pool, "survival_seconds")
		if int(pickup_leader.pickups) > 0:
			awards["most_pickups"] = pickup_leader
		if int(consumption_leader.consumed) > 0:
			awards["most_consumed"] = consumption_leader

	if not all_players.is_empty():
		var hp_rank := all_players.duplicate()
		hp_rank.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.hp_lost) > int(b.hp_lost)
		)
		if int(hp_rank[0].hp_lost) > 0:
			awards["most_hp_lost"] = hp_rank[0]

	return {
		"winners": ranking_pool.slice(0, mini(3, ranking_pool.size())),
		"dead": dead_players,
		"awards": awards,
		"early_end": game_ended_early
	}


func _award_category_points(players_to_score: Array[Dictionary], stat_name: String) -> void:
	var ranked := players_to_score.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a[stat_name]) == int(b[stat_name]):
			return int(a.peer_id) < int(b.peer_id)
		return int(a[stat_name]) > int(b[stat_name])
	)
	var previous_value := -1
	var previous_points := 0
	for i in range(ranked.size()):
		var current_value := int(ranked[i][stat_name])
		var points := previous_points if i > 0 and current_value == previous_value else maxi(0, 3 - i)
		if points > 0:
			ranked[i]["score"] = int(ranked[i]["score"]) + points
		previous_value = current_value
		previous_points = points


func _player_with_highest(entries: Array[Dictionary], stat_name: String) -> Dictionary:
	var best: Dictionary = entries[0]
	for entry in entries:
		if int(entry[stat_name]) > int(best[stat_name]):
			best = entry
	return best


@rpc("authority", "call_local", "reliable")
func show_results_scene(results: Dictionary) -> void:
	Networking.match_results = results
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://Scenes/winner_scene.tscn")


func _on_network_connection_failed(message: String) -> void:
	if message != "The host disconnected.":
		return
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Networking.leave_lobby()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file("res://Scenes/online_menu.tscn")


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
	# MultiplayerSpawner owns remote-player despawning. Only the server may
	# remove a spawned player; doing queue_free() on clients makes them send
	# an unauthorized despawn and leaves stale replication cache references.
	if not multiplayer.is_server():
		return

	var player := get_node_or_null(str(peer_id))
	if player:
		players.erase(player)
		player.queue_free()

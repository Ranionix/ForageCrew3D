extends Node3D

const CHARACTER_SCENE: PackedScene = preload("res://Scenes/character.tscn")

var stage_camera: Camera3D
var winner_music: AudioStreamPlayer


func _ready() -> void:
	winner_music = AudioStreamPlayer.new()
	winner_music.name = "WinnerSceneMusic"
	winner_music.stream = preload("res://Assets/SFX/WinnerScene-NoLoop.mp3")
	winner_music.volume_db = -12.0
	add_child(winner_music)
	winner_music.play()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_create_stage()
	var results: Dictionary = Networking.match_results
	var winners: Array = results.get("winners", [])
	_create_winner_models(winners)
	_create_results_ui(results)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _create_stage() -> void:
	stage_camera = Camera3D.new()
	stage_camera.position = Vector3(0.0, 4.8, 16.0)
	add_child(stage_camera)
	stage_camera.look_at(Vector3(0.0, 1.65, 0.0))
	stage_camera.current = true

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	key_light.light_energy = 1.3
	add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-15.0, 145.0, 0.0)
	fill_light.light_energy = 0.55
	add_child(fill_light)


func _create_winner_models(winners: Array) -> void:
	# The marker positions are authored in the WinnerScene itself. Rank 1 is
	# centered; ranks 2 and 3 use the matching side markers.
	var marker_names := {
		1: "First",
		2: "Second",
		3: "Third"
	}

	for entry in winners:
		var place := int(entry.get("place", 0))
		if not marker_names.has(place):
			continue
		var marker := get_node_or_null("TopCharacterMarkers/" + str(marker_names[place])) as Marker3D
		if marker == null:
			push_warning("Winner marker is missing for place %d." % place)
			continue

		var avatar := CHARACTER_SCENE.instantiate() as CharacterBody3D
		avatar.name = str(entry.get("peer_id", place))
		add_child(avatar)
		avatar.global_transform = marker.global_transform
		avatar.scale = Vector3.ONE * 1.7
		avatar.rotation.y = marker.rotation.y

		var collider := avatar.get_node_or_null("Collider") as CollisionShape3D
		if collider:
			collider.disabled = true

		var body := avatar.get_node_or_null("Body") as Node3D
		if body:
			body.show()

		var username := avatar.get_node_or_null("UsernameLabel") as Label3D
		if username:
			username.text = str(entry.get("username", "Survivor"))
			username.show()

		var drop_prompt := avatar.get_node_or_null("drop-prompt") as CanvasItem
		if drop_prompt:
			drop_prompt.hide()
		var crosshair := avatar.get_node_or_null("TextureRect") as CanvasItem
		if crosshair:
			crosshair.hide()

		var inventory_layer := avatar.get_node_or_null("CharacterUI/Inventory/CanvasLayer") as CanvasLayer
		if inventory_layer:
			inventory_layer.visible = false
		var gameplay_hud := avatar.get_node_or_null("CharacterUI/HUD") as CanvasItem
		if gameplay_hud:
			gameplay_hud.hide()

		# Winner models are display-only; no player scripts should keep running.
		avatar.set_physics_process(false)
		avatar.set_process(false)
		avatar.set_process_input(false)
		avatar.set_process_unhandled_input(false)
		for node in avatar.find_children("*", "", true, false):
			node.set_process(false)
			node.set_physics_process(false)
			node.set_process_input(false)
			node.set_process_unhandled_input(false)

	stage_camera.current = true


func _create_results_ui(results: Dictionary) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.015, 0.025, 0.035, 0.68)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(background)

	var title_text := "ALL PLAYERS ELIMINATED" if results.get("early_end", false) else "THREE DAYS SURVIVED"
	var title := _make_label(title_text, 42, Color.WHITE)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 20.0
	title.offset_top = 18.0
	title.offset_right = -20.0
	title.offset_bottom = 72.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	var awards_label := _make_label(_build_awards_text(results.get("awards", {})), 17, Color(0.95, 0.85, 0.55))
	awards_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	awards_label.offset_left = 35.0
	awards_label.offset_top = 82.0
	awards_label.offset_right = -35.0
	awards_label.offset_bottom = 132.0
	awards_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	awards_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	awards_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(awards_label)

	var winners: Array = results.get("winners", [])
	_populate_rank_panels(winners)

	var dead: Array = results.get("dead", [])
	var dead_names: Array[String] = []
	for entry in dead:
		dead_names.append("%s — DIED" % str(entry.get("username", "Survivor")))
	var dead_text := "DEAD: " + ", ".join(dead_names) if not dead_names.is_empty() else "Everyone survived!"
	var dead_label := _make_label(dead_text, 16, Color(1.0, 0.65, 0.65))
	dead_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dead_label.offset_left = 30.0
	dead_label.offset_top = -43.0
	dead_label.offset_right = -250.0
	dead_label.offset_bottom = -8.0
	dead_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(dead_label)

	var menu_button := Button.new()
	menu_button.text = "BACK TO MENU"
	menu_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	menu_button.offset_left = -220.0
	menu_button.offset_top = -55.0
	menu_button.offset_right = -25.0
	menu_button.offset_bottom = -12.0
	menu_button.pressed.connect(_return_to_menu)
	root.add_child(menu_button)


func _populate_rank_panels(winners: Array) -> void:
	var board := get_node_or_null("Board") as CanvasLayer
	if board:
		# Keep the authored panel design above the translucent results overlay.
		board.layer = 11

	# The authored layout is Second / First / Third from left to right.
	var panel_ranks: Array[Dictionary] = [
		{"node": "Panel", "place": 2},
		{"node": "Panel2", "place": 1},
		{"node": "Panel3", "place": 3}
	]

	for config in panel_ranks:
		var panel := get_node_or_null("Board/WinnerBoard/" + str(config.node)) as Panel
		if panel == null:
			push_warning("Winner stats panel is missing: " + str(config.node))
			continue

		var place := int(config.place)
		var entry: Dictionary = {}
		for candidate in winners:
			if int(candidate.get("place", 0)) == place:
				entry = candidate
				break

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 16)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_top", 12)
		margin.add_theme_constant_override("margin_bottom", 12)
		panel.add_child(margin)

		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 5)
		margin.add_child(content)

		var place_text := ["", "FIRST PLACE", "SECOND PLACE", "THIRD PLACE"][place]
		content.add_child(_make_label(place_text, 22, Color(0.98, 0.85, 0.45)))
		if entry.is_empty():
			content.add_child(_make_label("No player", 19, Color.WHITE))
			continue

		content.add_child(_make_label(str(entry.get("username", "Survivor")), 21, Color.WHITE))
		content.add_child(_make_label("Picked up: %d" % int(entry.get("pickups", 0)), 16, Color(0.82, 0.9, 0.92)))
		content.add_child(_make_label("Consumed: %d" % int(entry.get("consumed", 0)), 16, Color(0.82, 0.9, 0.92)))
		content.add_child(_make_label("Survived: %s" % _format_time(int(entry.get("survival_seconds", 0))), 16, Color(0.82, 0.9, 0.92)))
		content.add_child(_make_label("HP lost: %d" % int(entry.get("hp_lost", 0)), 16, Color(0.82, 0.9, 0.92)))
		content.add_child(_make_label("Award points: %d" % int(entry.get("score", 0)), 16, Color(0.95, 0.85, 0.55)))


func _make_winner_card(entry: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(280.0, 205.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.045, 0.06, 0.94)
	style.border_color = Color(0.65, 0.56, 0.3, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", style)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	panel.add_child(content)

	var place := int(entry.get("place", 0))
	var medal := ["", "🥇  1ST PLACE", "🥈  2ND PLACE", "🥉  3RD PLACE"]
	content.add_child(_make_label(medal[clampi(place, 0, 3)], 23, Color(0.98, 0.85, 0.45)))
	content.add_child(_make_label(str(entry.get("username", "Survivor")), 21, Color.WHITE))
	content.add_child(_make_label("Picked up: %d" % int(entry.get("pickups", 0)), 16, Color(0.82, 0.9, 0.92)))
	content.add_child(_make_label("Consumed: %d" % int(entry.get("consumed", 0)), 16, Color(0.82, 0.9, 0.92)))
	content.add_child(_make_label("Survived: %s" % _format_time(int(entry.get("survival_seconds", 0))), 16, Color(0.82, 0.9, 0.92)))
	content.add_child(_make_label("HP lost: %d" % int(entry.get("hp_lost", 0)), 16, Color(0.82, 0.9, 0.92)))
	content.add_child(_make_label("Award points: %d" % int(entry.get("score", 0)), 16, Color(0.95, 0.85, 0.55)))
	return panel


func _build_awards_text(awards: Dictionary) -> String:
	var parts: Array[String] = []
	if awards.has("most_pickups"):
		parts.append("MOST PICKUPS: %s" % str(awards.most_pickups.get("username", "—")))
	if awards.has("most_consumed"):
		parts.append("MOST CONSUMED: %s" % str(awards.most_consumed.get("username", "—")))
	if awards.has("longest_survivor"):
		parts.append("LONGEST SURVIVOR: %s" % str(awards.longest_survivor.get("username", "—")))
	if awards.has("most_hp_lost"):
		parts.append("MOST HP LOST: %s" % str(awards.most_hp_lost.get("username", "—")))
	return "   •   ".join(parts)


func _format_time(total_seconds: int) -> String:
	var minutes := int(floor(float(total_seconds) / 60.0))
	var seconds := total_seconds % 60
	return "%02d:%02d" % [minutes, seconds]


func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	return label


func _return_to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file("res://Scenes/online_menu.tscn")

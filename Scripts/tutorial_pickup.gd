extends Node3D

const ITEM_PREVIEW_SCENE: PackedScene = preload("res://Scenes/item_preview.tscn")

var is_being_picked_up: bool = false
var page_layer: CanvasLayer
var pause_menu: Control


func _ready() -> void:
	# This node now only provides the tutorial page UI. The visible, pickable
	# paper is placed in map.tscn and is the player's actual inventory item.
	add_to_group("field_guide")
	hide()
	var body := get_node_or_null("StaticBody3D") as StaticBody3D
	if body:
		body.collision_layer = 0
		body.collision_mask = 0
	var collision := get_node_or_null("StaticBody3D/CollisionShape3D") as CollisionShape3D
	if collision:
		collision.disabled = true
	var marker := get_node_or_null("Label3D") as Label3D
	if marker:
		marker.hide()


func show_prompt() -> void:
	return


func hide_prompt() -> void:
	return


func interact(player: Node) -> void:
	# This is a shared field guide, not a consumable pickup. Keep it in the
	# world so every player can open it whenever they need the instructions.
	if player.is_multiplayer_authority() and page_layer == null:
		player.play_game_sfx("paper")
		_show_tutorial_page(player)


func _show_tutorial_page(player: Node) -> void:
	page_layer = CanvasLayer.new()
	page_layer.name = "FieldGuidePage"
	page_layer.layer = 30
	player.add_child(page_layer)
	player.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause_menu = get_tree().current_scene.get_node_or_null("CanvasLayer/PauseMenu") as Control
	if pause_menu:
		pause_menu.set_process_unhandled_input(false)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.035, 0.045, 0.88)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	page_layer.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 640)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.91, 0.87, 0.73, 1.0)
	panel_style.border_color = Color(0.29, 0.23, 0.15, 1.0)
	panel_style.set_border_width_all(4)
	panel_style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)

	var heading := Label.new()
	heading.text = "FORAGECREW FIELD GUIDE"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 34)
	heading.add_theme_color_override("font_color", Color(0.16, 0.23, 0.17))
	layout.add_child(heading)

	var subtitle := Label.new()
	subtitle.text = "A little knowledge goes a long way. Gather wisely!"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color(0.34, 0.31, 0.24))
	layout.add_child(subtitle)

	_add_guide_row(layout, "Mushroom1", "COMMON MUSHROOMS", "Look beneath trees. They're common and restore 10% Hunger.", Color(0.45, 0.25, 0.14))
	_add_guide_row(layout, "Mushroom2", "LAETIPORUS", "Head up the mountain to find it. Restores 20% Hunger.", Color(0.68, 0.39, 0.12))
	_add_guide_row(layout, "Flower1", "FLOWERS", "Look around bushes. They restore 10% HP.", Color(0.25, 0.42, 0.25))

	var warnings := VBoxContainer.new()
	warnings.add_theme_constant_override("separation", 3)
	layout.add_child(warnings)

	var water_warning := Label.new()
	water_warning.text = "AVOID WATER: Falling into the water will kill you."
	water_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	water_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	water_warning.add_theme_font_size_override("font_size", 18)
	water_warning.add_theme_color_override("font_color", Color(0.65, 0.12, 0.10))
	warnings.add_child(water_warning)

	var hunger_warning := Label.new()
	hunger_warning.text = "HUNGER WARNING: You cannot sprint when Hunger is below 30%."
	hunger_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hunger_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hunger_warning.add_theme_font_size_override("font_size", 18)
	hunger_warning.add_theme_color_override("font_color", Color(0.65, 0.12, 0.10))
	warnings.add_child(hunger_warning)

	var goal := Label.new()
	goal.text = "YOUR GOAL: SURVIVE FOR 3 DAYS."
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.add_theme_font_size_override("font_size", 25)
	goal.add_theme_color_override("font_color", Color(0.15, 0.27, 0.18))
	layout.add_child(goal)

	var close_button := Button.new()
	close_button.text = "CLOSE FIELD GUIDE"
	close_button.custom_minimum_size = Vector2(220, 44)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(_close_tutorial_page)
	layout.add_child(close_button)

	set_process_unhandled_input(true)


func _add_guide_row(parent: VBoxContainer, preview_name: String, heading_text: String, description: String, accent: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)

	var preview := ITEM_PREVIEW_SCENE.instantiate() as SubViewport
	preview.name = "GuidePreview_" + preview_name
	preview.size = Vector2i(128, 128)
	preview.own_world_3d = true
	preview.world_3d = World3D.new()
	preview.transparent_bg = true
	var preview_environment := Environment.new()
	preview_environment.background_mode = Environment.BG_COLOR
	preview_environment.background_color = Color(0, 0, 0, 0)
	preview_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	preview_environment.ambient_light_color = Color.WHITE
	preview_environment.ambient_light_energy = 0.8
	preview.world_3d.environment = preview_environment
	preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for model_name in ["Mushroom1", "Mushroom2", "Flower1"]:
		var model := preview.get_node_or_null(model_name) as Node3D
		if model:
			model.visible = model_name == preview_name
	var preview_camera := preview.get_node("Camera3D") as Camera3D
	preview_camera.current = true
	page_layer.add_child(preview)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(92, 82)
	icon.texture = preview.get_texture()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 5)
	row.add_child(text_column)

	var title := Label.new()
	title.text = heading_text
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", accent)
	text_column.add_child(title)

	var detail := Label.new()
	detail.text = description
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 18)
	detail.add_theme_color_override("font_color", Color(0.20, 0.19, 0.16))
	text_column.add_child(detail)


func _unhandled_input(event: InputEvent) -> void:
	if page_layer == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_tutorial_page()
		get_viewport().set_input_as_handled()


func _close_tutorial_page() -> void:
	if page_layer:
		var player := page_layer.get_parent() as CharacterBody3D
		if player:
			player.play_game_sfx("paper")
			player.set_physics_process(true)
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		page_layer.queue_free()
		page_layer = null
	if pause_menu:
		pause_menu.set_process_unhandled_input(true)
		pause_menu = null
	set_process_unhandled_input(false)

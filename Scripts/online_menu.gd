extends Node3D

var loading_layer: CanvasLayer
var status_label: Label


func _ready() -> void:
	Networking.client_joined.connect(_on_client_joined)
	Networking.host_created.connect(_on_host_created)
	Networking.connection_failed.connect(_on_connection_failed)

	if not Networking.is_steam_available():
		_show_steam_unavailable()


func _on_host_pressed() -> void:
	if not Networking.is_steam_available():
		_show_steam_unavailable()
		return
	_show_loading_screen("Creating Steam lobby...")
	Networking.host_lobby()


func _on_host_created() -> void:
	_change_to_main_level()


func _on_client_joined() -> void:
	_change_to_main_level()


func _change_to_main_level() -> void:
	_show_loading_screen("Connecting to the island...")
	get_tree().change_scene_to_file("res://Scenes/main.tscn")


func _on_connection_failed(message: String) -> void:
	_remove_loading_screen()
	_show_message(message)


func _on_play_pressed() -> void:
	get_tree().quit()


func _show_steam_unavailable() -> void:
	var host_button := get_node_or_null("CanvasLayer/Control/Host") as Button
	var quit_button := get_node_or_null("CanvasLayer/Control/Play") as Button
	if host_button:
		host_button.disabled = true
	if quit_button:
		quit_button.text = "RETURN / QUIT"
	_show_message("Steam is not Launched")


func _show_message(message: String) -> void:
	_remove_loading_screen()
	loading_layer = CanvasLayer.new()
	loading_layer.name = "StatusOverlay"
	loading_layer.layer = 50
	add_child(loading_layer)

	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.015, 0.025, 0.04, 0.88)
	loading_layer.add_child(background)

	status_label = Label.new()
	status_label.text = message
	status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	status_label.offset_left = -300.0
	status_label.offset_top = -70.0
	status_label.offset_right = 300.0
	status_label.offset_bottom = -10.0
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 32)
	status_label.add_theme_color_override("font_color", Color.WHITE)
	background.add_child(status_label)

	var quit_button := Button.new()
	quit_button.text = "RETURN / QUIT"
	quit_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	quit_button.offset_left = -130.0
	quit_button.offset_top = 30.0
	quit_button.offset_right = 130.0
	quit_button.offset_bottom = 90.0
	quit_button.add_theme_font_size_override("font_size", 24)
	quit_button.pressed.connect(_on_play_pressed)
	background.add_child(quit_button)


func _show_loading_screen(message: String) -> void:
	_remove_loading_screen()
	loading_layer = CanvasLayer.new()
	loading_layer.name = "ConnectionLoadingScreen"
	loading_layer.layer = 50
	add_child(loading_layer)

	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.015, 0.035, 0.055, 1.0)
	loading_layer.add_child(background)

	var title := Label.new()
	title.text = message
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.offset_left = -300.0
	title.offset_top = -45.0
	title.offset_right = 300.0
	title.offset_bottom = 15.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color.WHITE)
	background.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Please wait..."
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	subtitle.offset_left = -240.0
	subtitle.offset_top = 20.0
	subtitle.offset_right = 240.0
	subtitle.offset_bottom = 60.0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color(0.8, 0.9, 0.95))
	background.add_child(subtitle)


func _remove_loading_screen() -> void:
	if is_instance_valid(loading_layer):
		loading_layer.queue_free()
	loading_layer = null

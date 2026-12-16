extends Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("esc") and not event.is_echo():
		show_hide_menu()
		get_viewport().set_input_as_handled()

func show_hide_menu() -> void:
	_set_paused(not visible)

func _set_paused(should_pause: bool) -> void:
	visible = should_pause
	get_tree().paused = should_pause

	if should_pause:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_back_to_menu_pressed() -> void:
	_set_paused(false)
	get_tree().change_scene_to_file("res://Scenes/online_menu.tscn")

func _on_quit_pressed() -> void:
	get_tree().quit()

func _on_resume_pressed() -> void:
	_set_paused(false)

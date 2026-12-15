extends Control

var menu_toggle = false

func _ready() -> void:
	self.visible = false

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("esc"):
		show_hide_menu()
		

func show_hide_menu():
	menu_toggle = !menu_toggle
	get_tree().paused = menu_toggle
	self.visible = menu_toggle

	if menu_toggle:
		move_to_front()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_back_to_menu_pressed() -> void:
	show_hide_menu()
	get_tree().change_scene_to_file("res://Scenes/online_menu.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_resume_pressed() -> void:
	show_hide_menu()

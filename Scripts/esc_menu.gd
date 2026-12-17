extends CanvasLayer

@onready var resume_button: Button = $Root/CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ResumeButton
@onready var exit_button: Button = $Root/CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ExitButton

func _ready() -> void:
	resume_button.pressed.connect(_on_resume_pressed)
	exit_button.pressed.connect(_on_exit_pressed)
	process_mode = Node.PROCESS_MODE_ALWAYS

func _on_resume_pressed() -> void:
	var player := get_parent()
	if player and player.has_method("_toggle_esc_menu"):
		player._toggle_esc_menu()

func _on_exit_pressed() -> void:
	get_tree().paused = false
	Networking.leave_lobby()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://Scenes/online_menu.tscn")

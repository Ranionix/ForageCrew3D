extends Node3D

#var peer = ENetMultiplayerPeer.new()
#@export var playerScene : PackedScene
func _ready() -> void:
	Networking.client_joined.connect(_on_client_joined)

func _on_client_joined() -> void:
	get_tree().change_scene_to_file("res://Scenes/main.tscn")
	
func _on_host_pressed() -> void:
	Networking.host_lobby()
	get_tree().change_scene_to_file("res://Scenes/main.tscn")
	$CanvasLayer.hide()

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/main.tscn")
	$CanvasLayer.hide()

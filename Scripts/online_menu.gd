extends Node3D

#var peer = ENetMultiplayerPeer.new()
#@export var playerScene : PackedScene

func _on_host_pressed() -> void:
	Networking.host_lobby()
	get_tree().change_scene_to_file("res://Scenes/main.tscn")
	$CanvasLayer.hide()

func _on_join_pressed() -> void:
	pass
	##peer.create_client("127.0.0.1", 1027)
	##multiplayer.multiplayer_peer = peer
	#$CanvasLayer.hide()
func _ready() -> void:
	Networking.client_joined.connect(_on_client_joined)

func _on_client_joined() -> void:
	get_tree().change_scene_to_file("res://Scenes/main.tscn")
#
#func add_player(id = 1):
	#var player = playerScene.instantiate()
	#player.name =str(id)
	#call_deferred("add_child", player)
#
#func exit_game(id): 
	#multiplayer.peer_disconnected.connect(del_player)
	#del_player(id)
	#
#func del_player(id):
	#rpc("_del_player", id)
#
#
#@rpc("any_peer", "call_local")
#func _del_player(id):
	#get_node(str(id)).queue_free()
	#

extends Node

signal host_created()
signal client_joined()
signal connection_failed(message: String)

const LOBBY_TYPE := Steam.LobbyType.LOBBY_TYPE_FRIENDS_ONLY
const MAX_MEMBERS := 8

var peer: SteamMultiplayerPeer
var steam_available: bool = false
var match_results: Dictionary = {}


func _ready() -> void:
	# GodotSteam registers Steam as an Engine singleton, not a ClassDB class.
	# ClassDB.class_exists("Steam") can therefore return false even when the
	# extension is loaded and the Steam client is running.
	steam_available = Engine.has_singleton("Steam")
	if steam_available:
		steam_available = Steam.isSteamRunning()

	if not steam_available:
		push_warning("Steam is not launched or GodotSteam could not detect it. Online multiplayer is unavailable.")
		return

	Steam.initRelayNetworkAccess()
	Steam.lobby_created.connect(on_lobby_created)
	Steam.lobby_joined.connect(on_lobby_joined)
	Steam.join_requested.connect(on_join_requested)
	multiplayer.server_disconnected.connect(on_server_disconnected)


func _process(_delta: float) -> void:
	if steam_available:
		Steam.run_callbacks()


func refresh_steam_status() -> bool:
	# Re-check when the player presses Host. Steam may have started after the
	# game/menu initialized, or the first startup check may have happened early.
	steam_available = Engine.has_singleton("Steam")
	if steam_available:
		steam_available = Steam.isSteamRunning()
	return steam_available


func is_steam_available() -> bool:
	return steam_available


func host_lobby() -> void:
	if not steam_available:
		connection_failed.emit("Steam is not Launched")
		return
	Steam.createLobby(LOBBY_TYPE, MAX_MEMBERS)


func on_lobby_created(result: int, _lobby_id: int) -> void:
	if result == Steam.RESULT_OK:
		peer = SteamMultiplayerPeer.new()
		peer.server_relay = true
		var error := peer.create_host()
		if error != OK:
			connection_failed.emit("Could not create the Steam host. Error: %s" % error)
			return
		multiplayer.multiplayer_peer = peer
		host_created.emit()
	else:
		connection_failed.emit("Steam could not create the lobby. Error: %s" % result)


func on_lobby_joined(lobby_id: int, _lobby_permissions: int, _locked: bool, response: int) -> void:
	if response != Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS:
		connection_failed.emit("Could not join the Steam lobby. Error: %s" % response)
		return

	if Steam.getLobbyOwner(lobby_id) == Steam.getSteamID():
		return

	peer = SteamMultiplayerPeer.new()
	peer.server_relay = true
	var error := peer.create_client(Steam.getLobbyOwner(lobby_id))
	if error != OK:
		connection_failed.emit("Could not connect to the host. Error: %s" % error)
		return
	multiplayer.multiplayer_peer = peer
	client_joined.emit()


func on_join_requested(lobby_id: int, _steam_id: int) -> void:
	if steam_available:
		Steam.joinLobby(lobby_id)


func on_server_disconnected() -> void:
	connection_failed.emit("The host disconnected.")

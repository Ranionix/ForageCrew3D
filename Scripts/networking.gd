extends Node
 
signal host_created()
signal client_joined()

const LOBBY_TYPE := Steam.LobbyType.LOBBY_TYPE_FRIENDS_ONLY
const MAX_MEMBERS := 8 

var peer : SteamMultiplayerPeer

func _ready() -> void:
	Steam.initRelayNetworkAccess()
	Steam.lobby_created.connect(on_lobby_created)
	Steam.lobby_joined.connect(on_lobby_joined)
	Steam.join_requested.connect(on_join_requested)
	multiplayer.server_disconnected.connect(on_server_disconnected) 

func _process(_delta: float) -> void:
	Steam.run_callbacks()

func host_lobby() -> void:
	# Emitting "lobby_joined/created" signals
	Steam.createLobby(LOBBY_TYPE, MAX_MEMBERS)
	
# Called after creating a local host
func on_lobby_created(result: int, _lobby_id: int) -> void:
	# Acting as a server
	if result == Steam.RESULT_OK:
		peer = SteamMultiplayerPeer.new()
		peer.server_relay = true
		peer.create_host()
		multiplayer.multiplayer_peer = peer
		host_created.emit()
		
func on_lobby_joined(lobby_id: int, _Lobby_permissions: int, _locked: bool, response: int) -> void:
	if response == Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS:
		# If we are hosting
		if Steam.getLobbyOwner(lobby_id) == Steam.getSteamID():
			return
		peer =  SteamMultiplayerPeer.new()
		peer.server_relay = true
		peer.create_client(Steam.getLobbyOwner(lobby_id))
		multiplayer.multiplayer_peer = peer
		client_joined.emit()
		
# Join attempts
func on_join_requested(lobby_id: int, _steam_id: int) -> void:
	# Emitting "lobby_joined"
	Steam.joinLobby(lobby_id)

func on_server_disconnected() -> void:
	print("Server disconnected!")

extends Node
## Thin multiplayer transport & RPC contract layer.
## Defaults to ENet for local/LAN prototyping; swap create_host/join_host
## to SteamMultiplayerPeer (GodotSteam) later without changing game logic.

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 4

var local_role: StringName = &"seer" # Example asymmetric roles: &"seer" or &"chanter"


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		EventBus.connection_status_changed.emit("Host failed: %s" % error_string(err))
		return err

	multiplayer.multiplayer_peer = peer
	local_role = &"seer"
	EventBus.connection_status_changed.emit("Hosting on port %d (Peer 1 / Seer)" % port)
	EventBus.game_log_appended.emit("[NET] Server started on port %d" % port)
	return OK


func join_game(address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		EventBus.connection_status_changed.emit("Join failed: %s" % error_string(err))
		return err

	multiplayer.multiplayer_peer = peer
	local_role = &"chanter"
	EventBus.connection_status_changed.emit("Connecting to %s:%d..." % [address, port])
	return OK


func disconnect_game() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	EventBus.connection_status_changed.emit("Disconnected")


func is_host() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.is_server()


func get_local_peer_id() -> int:
	if multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()


# --- Client -> Host intent RPCs (never trust client to mutate state directly) ---

func send_voice_spell_intent(spell_id: StringName, confidence: float) -> void:
	if multiplayer.multiplayer_peer == null:
		# Offline single-player / local test fallback
		GameState.host_handle_spell_intent(1, spell_id, confidence)
		return
	_rpc_submit_spell_intent.rpc_id(1, spell_id, confidence)


func send_taboo_intent(taboo_id: StringName, matched_word: String) -> void:
	if multiplayer.multiplayer_peer == null:
		GameState.host_handle_taboo_intent(1, taboo_id, matched_word)
		return
	_rpc_submit_taboo_intent.rpc_id(1, taboo_id, matched_word)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_spell_intent(spell_id: StringName, confidence: float) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	GameState.host_handle_spell_intent(sender_id, spell_id, confidence)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_taboo_intent(taboo_id: StringName, matched_word: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	GameState.host_handle_taboo_intent(sender_id, taboo_id, matched_word)


# --- Connection callbacks ---

func _on_peer_connected(id: int) -> void:
	EventBus.peer_connected.emit(id)
	EventBus.game_log_appended.emit("[NET] Peer %d connected" % id)
	if is_host():
		GameState.sync_full_state_to_peer(id)


func _on_peer_disconnected(id: int) -> void:
	EventBus.peer_disconnected.emit(id)
	EventBus.game_log_appended.emit("[NET] Peer %d disconnected" % id)


func _on_connected_to_server() -> void:
	EventBus.connection_status_changed.emit(
		"Connected as Peer %d (%s)" % [get_local_peer_id(), String(local_role)]
	)
	EventBus.game_log_appended.emit("[NET] Connected to Host")


func _on_connection_failed() -> void:
	EventBus.connection_status_changed.emit("Connection failed")
	EventBus.game_log_appended.emit("[NET] Connection failed")


func _on_server_disconnected() -> void:
	EventBus.connection_status_changed.emit("Host disconnected")
	EventBus.game_log_appended.emit("[NET] Host disconnected")

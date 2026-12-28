extends Node
## WebSocket room relay transport (identical on HTML5 Web / GitHub Pages and Desktop).
## Only transmits lightweight JSON intents and Host-authoritative state broadcasts.

signal message_received(from_peer_id: int, payload: Dictionary)

var _socket: WebSocketPeer = null
var _was_open: bool = false

var room_code: String = ""
var local_peer_id: int = 1
var host_peer_id: int = 1
var connected_peers: Array[int] = []


func connect_room(relay_base_url: String, target_room_code: String) -> Error:
	disconnect_room()
	var clean_base := relay_base_url.strip_edges().trim_suffix("/")
	var clean_room := target_room_code.strip_edges().to_upper()
	if clean_base.is_empty() or clean_room.is_empty():
		EventBus.connection_status_changed.emit("Invalid relay URL or room code")
		return ERR_INVALID_PARAMETER

	room_code = clean_room
	var full_url := "%s/room/%s" % [clean_base, clean_room]
	_socket = WebSocketPeer.new()
	var err := _socket.connect_to_url(full_url)
	if err != OK:
		_socket = null
		EventBus.connection_status_changed.emit("Connect failed: %s" % error_string(err))
		return err

	_was_open = false
	EventBus.connection_status_changed.emit("Connecting to %s..." % full_url)
	EventBus.game_log_appended.emit("[NET] Connecting to %s" % full_url)
	return OK


func disconnect_room() -> void:
	if _socket != null:
		_socket.close(1000, "Client disconnected")
		_socket = null
	_was_open = false
	connected_peers.clear()
	local_peer_id = 1
	host_peer_id = 1
	EventBus.connection_status_changed.emit("Offline (Solo preview mode)")


func is_online() -> bool:
	return _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_host() -> bool:
	return (not is_online()) or (local_peer_id == host_peer_id)


func get_peer_count() -> int:
	return connected_peers.size() if is_online() else 1


func send_intent_to_host(payload: Dictionary) -> void:
	if not is_online() or is_host():
		GameState.handle_network_message(local_peer_id, payload)
	else:
		_send_relay("host", payload)


func broadcast_from_host(payload: Dictionary) -> void:
	if not is_host():
		return
	GameState.handle_network_message(local_peer_id, payload)
	if is_online():
		_send_relay("others", payload)


func send_from_host_to_peer(target_peer_id: int, payload: Dictionary) -> void:
	if not is_host() or not is_online():
		return
	_send_relay(target_peer_id, payload)


func _send_relay(target: Variant, payload: Dictionary) -> void:
	if not is_online():
		return
	_socket.send_text(JSON.stringify({
		"type": "relay",
		"target": target,
		"payload": payload,
	}))


func _process(_delta: float) -> void:
	if _socket == null:
		return

	_socket.poll()
	var state := _socket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			EventBus.connection_status_changed.emit("Connected to room %s..." % room_code)
		while _socket.get_available_packet_count() > 0:
			_handle_raw_packet(_socket.get_packet().get_string_from_utf8())
	elif state == WebSocketPeer.STATE_CLOSED:
		var code := _socket.get_close_code()
		_socket = null
		_was_open = false
		connected_peers.clear()
		EventBus.connection_status_changed.emit("Disconnected (code %d)" % code)
		EventBus.game_log_appended.emit("[NET] Disconnected (code %d)" % code)


func _handle_raw_packet(raw_text: String) -> void:
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	var msg: Dictionary = parsed
	match str(msg.get("type", "")):
		"welcome":
			local_peer_id = int(msg.get("peer_id", 1))
			host_peer_id = int(msg.get("host_id", 1))
			_update_peer_list(msg.get("peers", []))
			var assigned_role := "seer" if is_host() else "chanter"
			GameState.set_local_role(assigned_role)
			_refresh_status_label()
			EventBus.game_log_appended.emit("[NET] Joined %s as Peer %d (%s)" % [room_code, local_peer_id, assigned_role])

		"peer_joined":
			var joined_id := int(msg.get("peer_id", 0))
			host_peer_id = int(msg.get("host_id", host_peer_id))
			_update_peer_list(msg.get("peers", []))
			EventBus.peer_connected.emit(joined_id)
			_refresh_status_label()
			if is_host() and joined_id != local_peer_id:
				GameState.sync_full_state_to_peer(joined_id)

		"peer_left":
			var left_id := int(msg.get("peer_id", 0))
			var prev_host := host_peer_id
			host_peer_id = int(msg.get("host_id", host_peer_id))
			_update_peer_list(msg.get("peers", []))
			EventBus.peer_disconnected.emit(left_id)
			if host_peer_id != prev_host:
				EventBus.host_changed.emit(host_peer_id)
			_refresh_status_label()

		"relay":
			var from_id := int(msg.get("from", 0))
			var payload: Variant = msg.get("payload", {})
			if typeof(payload) == TYPE_DICTIONARY:
				message_received.emit(from_id, payload)
				GameState.handle_network_message(from_id, payload)


func _update_peer_list(raw_peers: Variant) -> void:
	connected_peers.clear()
	if typeof(raw_peers) == TYPE_ARRAY:
		for p in raw_peers:
			connected_peers.append(int(p))


func _refresh_status_label() -> void:
	var role_label := "HOST (Seer)" if is_host() else "CLIENT (Chanter)"
	EventBus.connection_status_changed.emit(
		"Room %s | Peer %d %s | Players: %d"
		% [room_code, local_peer_id, role_label, connected_peers.size()]
	)

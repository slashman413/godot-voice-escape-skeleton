extends Node
## WebSocket room relay transport (identical on HTML5 Web / itch.io and Desktop).
## Host-authoritative: first peer in a room is host (seer), second is chanter.
## UX: remembered relay/room, generated room codes, invite text, queued
## intents while offline, automatic reconnect with backoff (manual
## disconnect stops it), role retained across reconnects/host migration.

signal message_received(from_peer_id: int, payload: Dictionary)

## Public relay (Cloudflare Worker voice-escape-relay, deployed
## 2026-12-30): every player gets one-tap create/join with zero setup,
## only a room code to exchange. Players may still paste their own
## relay URL; it is remembered in user://settings.cfg and wins.
const DEFAULT_RELAY_URL := "wss://voice-escape-relay.slashman413.workers.dev"
const ROOM_CODE_ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  # no 0/O/1/I/L
const RECONNECT_DELAYS := [2.0, 4.0, 8.0, 15.0, 30.0]
const MAX_QUEUED_INTENTS := 20

var _socket: WebSocketPeer = null
var _was_open: bool = false
var _session_active: bool = false  # between connect_room and manual disconnect
var _manual_disconnect: bool = false
var _relay_url: String = ""
var _session_role: String = ""  # role kept across reconnects
var _reconnect_attempt: int = 0
var _reconnect_timer: float = -1.0
var _queued_intents: Array[Dictionary] = []

var room_code: String = ""
var local_peer_id: int = 1
var host_peer_id: int = 1
var connected_peers: Array[int] = []


static func generate_room_code() -> String:
	var code := ""
	for i in 6:
		code += ROOM_CODE_ALPHABET[randi() % ROOM_CODE_ALPHABET.length()]
	return code


## Accept what players actually paste: bare host, https://, trailing
## /room/CODE, invite text. Returns a ws(s):// base URL or "".
static func normalize_relay_url(raw: String) -> String:
	var url := raw.strip_edges()
	# Invite text may wrap the URL in prose; pull the first URL-ish token.
	for token in url.split(" ", false):
		if token.contains("://") or token.contains("."):
			url = token.strip_edges().trim_suffix("）").trim_suffix(")")
			break
	url = url.trim_suffix("/")
	var room_at := url.find("/room/")
	if room_at >= 0:
		url = url.substr(0, room_at)
	if url.begins_with("https://"):
		url = "wss://" + url.substr(8)
	elif url.begins_with("http://"):
		url = "ws://" + url.substr(7)
	elif not url.contains("://") and not url.is_empty():
		url = ("wss://" if OS.has_feature("web") else "ws://") + url
	if OS.has_feature("web") and url.begins_with("ws://"):
		# https pages cannot open ws:// (mixed content); upgrade silently,
		# the relay behind a TLS terminator speaks wss on the same host.
		url = "wss://" + url.substr(5)
	return url


func saved_relay_url() -> String:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		var saved := str(cfg.get_value("multiplayer", "relay_url", ""))
		if not saved.is_empty():
			return saved
	return DEFAULT_RELAY_URL


func saved_room_code() -> String:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		return str(cfg.get_value("multiplayer", "room_code", ""))
	return ""


func _save_connection() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")  # keep other sections (font etc.)
	cfg.set_value("multiplayer", "relay_url", _relay_url)
	cfg.set_value("multiplayer", "room_code", room_code)
	cfg.save("user://settings.cfg")


func invite_text() -> String:
	return "Voice Escape 雙人連線：選單→雙人連線→加入房間，房號 %s（中繼 %s）" % [room_code, _relay_url]


func connect_room(relay_base_url: String, target_room_code: String) -> Error:
	var clean_base := normalize_relay_url(relay_base_url)
	var clean_room := target_room_code.strip_edges().to_upper()
	if clean_base.is_empty() or clean_room.is_empty():
		EventBus.connection_status_changed.emit("雙人連線：請先填中繼伺服器網址與房號")
		return ERR_INVALID_PARAMETER
	_close_socket()
	_relay_url = clean_base
	room_code = clean_room
	_session_active = true
	_manual_disconnect = false
	_session_role = ""
	_reconnect_attempt = 0
	_reconnect_timer = -1.0
	_queued_intents.clear()
	_save_connection()
	return _open_socket()


func _open_socket() -> Error:
	local_peer_id = 0
	host_peer_id = 0
	connected_peers.clear()
	var full_url := "%s/room/%s" % [_relay_url, room_code]
	_socket = WebSocketPeer.new()
	var err := _socket.connect_to_url(full_url)
	if err != OK:
		_socket = null
		_schedule_reconnect("連線失敗")
		return err
	_was_open = false
	EventBus.connection_status_changed.emit("連線中…房號 %s" % room_code)
	EventBus.game_log_appended.emit("[NET] Connecting to %s" % full_url)
	return OK


func disconnect_room() -> void:
	_manual_disconnect = true
	_session_active = false
	_reconnect_timer = -1.0
	_queued_intents.clear()
	_close_socket()
	connected_peers.clear()
	local_peer_id = 1
	host_peer_id = 1
	EventBus.connection_status_changed.emit("單機模式")


func _close_socket() -> void:
	if _socket != null:
		_socket.close(1000, "Client disconnected")
		_socket = null
	_was_open = false


func is_online() -> bool:
	return _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_session_active() -> bool:
	return _session_active


func is_host() -> bool:
	if not _session_active:
		return true  # solo: local authority
	return local_peer_id != 0 and local_peer_id == host_peer_id


func get_peer_count() -> int:
	return connected_peers.size() if is_online() else 1


func send_intent_to_host(payload: Dictionary) -> void:
	if not _session_active:
		GameState.handle_network_message(local_peer_id, payload)
	elif is_host() and is_online():
		GameState.handle_network_message(local_peer_id, payload)
	elif is_online():
		_send_relay("host", payload)
	else:
		# Offline mid-session (reconnecting): queue instead of dropping or
		# wrongly applying locally as if we were the host.
		if _queued_intents.size() < MAX_QUEUED_INTENTS:
			_queued_intents.append(payload)
		EventBus.toast_requested.emit("連線中斷，操作已排隊，重連後送出…", Color.html("#ffd166"))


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


func _schedule_reconnect(reason: String) -> void:
	if _manual_disconnect or not _session_active:
		return
	if _reconnect_attempt >= RECONNECT_DELAYS.size():
		_session_active = false
		EventBus.connection_status_changed.emit("連線失敗：%s。請確認中繼網址與房號後再試" % reason)
		EventBus.toast_requested.emit("雙人連線失敗，已回到單機模式", Color.html("#ff4d6d"))
		return
	var delay: float = RECONNECT_DELAYS[_reconnect_attempt]
	_reconnect_attempt += 1
	_reconnect_timer = delay
	EventBus.connection_status_changed.emit(
		"斷線了，%d 秒後自動重連（第 %d/%d 次）房號 %s" % [int(delay), _reconnect_attempt, RECONNECT_DELAYS.size(), room_code])


func _process(delta: float) -> void:
	if _reconnect_timer >= 0.0:
		_reconnect_timer -= delta
		if _reconnect_timer < 0.0 and _session_active and not _manual_disconnect:
			_open_socket()
	if _socket == null:
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			_reconnect_attempt = 0
		while _socket.get_available_packet_count() > 0:
			_handle_raw_packet(_socket.get_packet().get_string_from_utf8())
	elif state == WebSocketPeer.STATE_CLOSED:
		var code := _socket.get_close_code()
		var reason := _socket.get_close_reason()
		_socket = null
		_was_open = false
		connected_peers.clear()
		EventBus.game_log_appended.emit("[NET] Closed (%d) %s" % [code, reason])
		if _manual_disconnect or not _session_active:
			return
		if reason.contains("room full"):
			# Retry: a reconnecting partner's dead socket may still hold
			# the seat for a few seconds until the relay reaps it.
			_schedule_reconnect("房間已滿（已有 2 人）")
		else:
			_schedule_reconnect("連線中斷 (%d)" % code)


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
			if _session_role.is_empty():
				_session_role = "seer" if is_host() else "chanter"
			# Reconnect/host-migration keeps your original side of the house.
			GameState.set_local_role(_session_role)
			_refresh_status_label()
			var queued := _queued_intents.duplicate()
			_queued_intents.clear()
			for payload in queued:
				send_intent_to_host(payload)
			if not queued.is_empty():
				EventBus.toast_requested.emit("已重連，送出 %d 個排隊操作" % queued.size(), Color.html("#80ed99"))
		"peer_joined":
			var joined_id := int(msg.get("peer_id", 0))
			host_peer_id = int(msg.get("host_id", host_peer_id))
			_update_peer_list(msg.get("peers", []))
			EventBus.peer_connected.emit(joined_id)
			_refresh_status_label()
			if joined_id != local_peer_id:
				EventBus.toast_requested.emit("隊友加入了房間 %s" % room_code, Color.html("#80ed99"))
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
				if is_host():
					GameState.on_became_host()
					EventBus.toast_requested.emit("房主離線，你接手主持這一局", Color.html("#ffd166"))
			if left_id != local_peer_id:
				EventBus.toast_requested.emit("隊友離線了（等他重連，或繼續單人切換視角）", Color.html("#ffd166"))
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
	var role_zh := "見咒者" if GameState.local_role == "seer" else "唸咒者"
	if connected_peers.size() >= 2:
		EventBus.connection_status_changed.emit(
			"房號 %s｜2 人已連線｜你是%s" % [room_code, role_zh])
	elif is_host():
		EventBus.connection_status_changed.emit(
			"房號 %s｜你是房主（%s），等隊友加入…" % [room_code, role_zh])
	else:
		EventBus.connection_status_changed.emit(
			"房號 %s｜已連線，你是%s" % [room_code, role_zh])

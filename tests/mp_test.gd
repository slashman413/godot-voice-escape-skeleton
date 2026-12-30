extends Node
## TEMP multiplayer E2E test (host/guest via cmdline user args). Deleted after run.
var fails := 0
var role := ""
var face_events: Array = []  # [kind, face_index] seen locally

func check(cond: bool, name: String) -> void:
	print("[%s] %s %s" % [role, "PASS" if cond else "FAIL", name])
	if not cond: fails += 1

func wait_until(cond: Callable, name: String, timeout_sec: float = 12.0) -> bool:
	var t := 0.0
	while t < timeout_sec:
		if cond.call():
			check(true, name)
			return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	check(false, name + " (timeout)")
	return false

func _ready() -> void:
	EventBus.jump_scare_requested.connect(func(kind: String, _msg: String, face_index: int) -> void:
		face_events.append([kind, face_index]))
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "host"
	if role == "host":
		await run_host()
	else:
		await run_guest()
	print("[%s] MP_FAILS=%d" % [role, fails])
	get_tree().quit(1 if fails > 0 else 0)

func run_host() -> void:
	check(NetworkManager.normalize_relay_url("https://relay.example.com/") == "wss://relay.example.com", "normalize https->wss")
	check(NetworkManager.normalize_relay_url("relay.example.com/room/ABC123") == ("wss://" if OS.has_feature("web") else "ws://") + "relay.example.com", "normalize bare host + strip /room/")
	var code := NetworkManager.generate_room_code()
	check(code.length() == 6 and code.is_valid_int(), "room code 6 digits (phone numeric keypad): " + code)
	check(NetworkManager.format_room_code("012345") == "012 345", "format groups 3+3, keeps leading zero")
	check(NetworkManager.clean_room_code("123 456") == "123456", "clean grouped digits")
	check(NetworkManager.clean_room_code("123-456") == "123456", "clean dashed digits")
	check(NetworkManager.clean_room_code("abc123") == "ABC123", "clean old alphanumeric code -> uppercase")
	check(NetworkManager.clean_room_code("https://slashman413.itch.io/voice-escape-v2?room=654321") == "654321", "clean share link ?room=")
	check(NetworkManager.clean_room_code("Voice Escape 雙人連線邀請\n房號：123 456\nhttps://slashman413.itch.io/voice-escape-v2?room=123456") == "123456", "clean pasted invite text")
	check(NetworkManager.clean_room_code("舊邀請 房號 ABC123（中繼 wss://relay.example.com）") == "ABC123", "clean old invite text")
	check(NetworkManager.clean_room_code("房號是 987654 快加入") == "987654", "clean prose with standalone code")
	check(NetworkManager.clean_room_code("") == "" and NetworkManager.clean_room_code("房號") == "", "clean empty/no-code")
	var invite := NetworkManager.build_invite("123456", NetworkManager.DEFAULT_RELAY_URL)
	check(invite.contains("?room=123456") and invite.contains("123 456") and not invite.contains("workers.dev"), "invite has link+grouped code, no relay noise")
	check(NetworkManager.build_invite("123456", "wss://relay.example.com").contains("relay.example.com"), "invite keeps custom relay")
	NetworkManager.connect_room("ws://127.0.0.1:8787", "MPTEST1")
	await wait_until(func(): return NetworkManager.is_online() and NetworkManager.connected_peers.size() == 1, "host connected, alone in room")
	check(NetworkManager.is_host() and NetworkManager.local_peer_id == 1, "host peer_id=1 is_host")
	check(GameState.local_role == "seer", "host assigned seer, role=" + GameState.local_role)
	var pack := PackLoader.load_builtin_pack("taiwan_old_house")
	check(not pack.is_empty(), "pack loaded")
	GameState.apply_loaded_pack(pack, true)
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [
		{"action": "set_flag", "key": "host_marker", "value": true},
		{"action": "give_item", "item": "host_item"},
		{"action": "modify_sanity", "delta": -10.0},
		{"action": "set_flag", "key": "seer_ch1_ready", "value": true},
		{"action": "set_flag", "key": "chanter_ch1_ready", "value": true},
	]})
	await wait_until(func(): return GameState.has_flag("host_marker") and GameState.sanity == 90.0, "host local intent applied (flag+sanity90)")
	await wait_until(func(): return NetworkManager.connected_peers.size() == 2, "guest joined (peer_joined, 2 peers)")
	await wait_until(func(): return GameState.has_flag("guest_marker"), "guest intent_effects reached host")
	await wait_until(func(): return GameState.has_flag("chanter_gate_open"), "guest chanter_unlock spell evaluated on host")
	await wait_until(func(): return GameState.sanity == 85.0, "guest taboo intent applied sanity=85")
	var matcher := SpellMatcher.new()
	add_child(matcher)
	matcher.configure_from_pack(GameState.active_pack)
	var seer_text := ""
	for sp in GameState.active_pack["spells"]:
		if sp["id"] == "taiwan_old_house_seer_unlock":
			seer_text = sp["display_text"]
	matcher.process_transcript(seer_text, false, "voice")  # interim: must not cast
	await get_tree().create_timer(0.3).timeout
	check(not GameState.has_flag("seer_gate_open"), "interim transcript does not cast")
	matcher.process_transcript(seer_text, true, "voice")  # final voice transcript casts
	await wait_until(func(): return GameState.has_flag("seer_gate_open"), "host seer_unlock cast")
	# Key-moment ghost face: targeted at the actor only.
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [
		{"action": "jump_scare", "kind": "face", "face_index": 1, "once_flag": "test_host_face", "sanity": 0, "message": ""},
		{"action": "set_flag", "key": "host_face_done", "value": true}]})
	await get_tree().create_timer(0.5).timeout
	check(face_events == [["face", 1]], "host sees own key-moment face 1: %s" % str(face_events))
	await wait_until(func(): return GameState.has_flag("guest_face_done"), "guest key-moment face triggered", 15.0)
	await get_tree().create_timer(0.5).timeout
	check(face_events == [["face", 1]], "guest face NOT shown to host: %s" % str(face_events))
	await wait_until(func(): return NetworkManager.connected_peers.size() == 1, "guest disconnect seen (peer_left)", 15.0)
	await wait_until(func(): return NetworkManager.connected_peers.size() == 2, "guest reconnected (2 peers again)", 15.0)
	await wait_until(func(): return GameState.has_flag("guest_rejoined"), "guest intent after reconnect reached host", 15.0)
	await wait_until(func(): return GameState.has_flag("queued_while_offline"), "guest queued intent after abrupt drop reached host", 25.0)
	await get_tree().create_timer(0.5).timeout
	NetworkManager.disconnect_room()
	print("[host] leaving room to test host migration")

func run_guest() -> void:
	await get_tree().create_timer(1.5).timeout
	NetworkManager.connect_room("ws://127.0.0.1:8787", "mptest1")
	await wait_until(func(): return NetworkManager.is_online() and NetworkManager.connected_peers.size() == 2, "guest connected, 2 peers")
	check(not NetworkManager.is_host() and NetworkManager.local_peer_id == 2, "guest peer_id=2 not host")
	check(GameState.local_role == "chanter", "guest assigned chanter, role=" + GameState.local_role)
	await wait_until(func(): return GameState.current_pack_id == "taiwan_old_house", "snapshot loaded pack on guest")
	await wait_until(func(): return GameState.has_flag("host_marker"), "snapshot flag host_marker synced")
	await wait_until(func(): return GameState.inventory.has("host_item"), "snapshot inventory synced")
	await wait_until(func(): return GameState.sanity == 90.0, "snapshot sanity=90 synced")
	check(GameState.current_view_id == "C1", "guest start view C1, view=" + GameState.current_view_id)
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [
		{"action": "set_flag", "key": "guest_marker", "value": true}]})
	var matcher := SpellMatcher.new()
	add_child(matcher)
	matcher.configure_from_pack(GameState.active_pack)
	var chanter_text := ""
	for sp in GameState.active_pack["spells"]:
		if sp["id"] == "taiwan_old_house_chanter_unlock":
			chanter_text = sp["display_text"]
	matcher.process_transcript(chanter_text, true, "voice")
	await wait_until(func(): return GameState.has_flag("chanter_gate_open"), "chanter_unlock broadcast back to guest")
	await wait_until(func(): return GameState.has_flag("guest_marker"), "guest_marker broadcast back to guest")
	NetworkManager.send_intent_to_host({"cmd": "intent_taboo", "taboo_id": "t", "matched_word": "test", "penalty": 5.0})
	await wait_until(func(): return GameState.sanity == 85.0, "taboo sanity=85 synced to guest")
	await wait_until(func(): return GameState.has_flag("seer_gate_open"), "host seer_unlock broadcast to guest", 15.0)
	await wait_until(func(): return GameState.has_flag("host_face_done"), "host key-moment face triggered", 15.0)
	await get_tree().create_timer(0.5).timeout
	check(face_events.is_empty(), "host face NOT shown to guest: %s" % str(face_events))
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [
		{"action": "jump_scare", "kind": "face", "face_index": 1, "once_flag": "test_guest_face", "sanity": 0, "message": ""},
		{"action": "set_flag", "key": "guest_face_done", "value": true}]})
	await get_tree().create_timer(0.8).timeout
	check(face_events == [["face", 1]], "guest sees own key-moment face 1: %s" % str(face_events))
	# disconnect + reconnect
	NetworkManager.disconnect_room()
	await get_tree().create_timer(1.2).timeout
	NetworkManager.connect_room("ws://127.0.0.1:8787", "MPTEST1")
	await wait_until(func(): return NetworkManager.is_online() and NetworkManager.connected_peers.size() == 2, "guest reconnected", 15.0)
	print("[guest] new peer_id=%d host_id=%d" % [NetworkManager.local_peer_id, NetworkManager.host_peer_id])
	await wait_until(func(): return GameState.has_flag("seer_gate_open") and GameState.has_flag("guest_marker") and GameState.sanity == 85.0, "resync snapshot after reconnect (flags+sanity)", 15.0)
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [
		{"action": "set_flag", "key": "guest_rejoined", "value": true}]})
	# abrupt drop (not manual): auto-reconnect + queued intent + role kept
	NetworkManager._socket.close(4000, "simulated drop")
	await get_tree().create_timer(0.5).timeout
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [
		{"action": "set_flag", "key": "queued_while_offline", "value": true}]})
	await wait_until(func(): return NetworkManager.is_online() and NetworkManager.connected_peers.size() == 2, "auto-reconnect after abrupt drop", 20.0)
	check(GameState.local_role == "chanter", "role retained after auto-reconnect: " + GameState.local_role)
	await wait_until(func(): return GameState.has_flag("queued_while_offline"), "queued intent flushed after reconnect", 15.0)
	check(GameState.ritual_sync.export_state()["cast_done"].has("taiwan_old_house_seer_unlock"), "ritual cast_done synced in snapshot")
	# host leaves -> migration
	await wait_until(func(): return NetworkManager.is_host(), "host migration: guest becomes host", 20.0)
	check(GameState.has_flag("seer_gate_open") and GameState.sanity == 85.0, "state retained after migration")
	NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": "migrated_marker", "value": true})
	check(GameState.has_flag("migrated_marker"), "new host can broadcast/apply state")

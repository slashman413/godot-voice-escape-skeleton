extends Node
## Walkie-talkie dual-client test (host/guest via cmdline user args,
## relay URL as 2nd arg; defaults to the public relay so chunk size
## is proven against the real Cloudflare Worker). Fake audio payload
## only: MediaRecorder/<audio> playback need a real browser.
var fails := 0
var role := ""
var relay_url := "wss://voice-escape-relay.slashman413.workers.dev"
var room := "WALKIE99"
var walkie: WalkieTalkie
var assembled: Array[Dictionary] = []


func check(cond: bool, name: String) -> void:
	print("[%s] %s %s" % [role, "PASS" if cond else "FAIL", name])
	if not cond:
		fails += 1


func wait_until(cond: Callable, name: String, timeout_sec: float = 20.0) -> bool:
	var t := 0.0
	while t < timeout_sec:
		if cond.call():
			check(true, name)
			return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	check(false, name + " (timeout)")
	return false


## Deterministic pseudo-audio: 30 KB like 10s at 24 kbps.
func fake_clip(seed_byte: int, size: int) -> String:
	var bytes := PackedByteArray()
	bytes.resize(size)
	for i in size:
		bytes[i] = (i * 31 + seed_byte * 17) % 251
	return Marshalls.raw_to_base64(bytes)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "host"
	if args.size() > 1:
		relay_url = args[1]
	if args.size() > 2:
		room = args[2]
	walkie = WalkieTalkie.new()
	add_child(walkie)
	walkie.message_assembled.connect(func(from_id: int, mime: String, dur_ms: int, b64: String) -> void:
		assembled.append({"from": from_id, "mime": mime, "dur_ms": dur_ms, "b64": b64}))
	unit_checks()
	assembled.clear()  # drop local unit-test clip before network checks
	if role == "host":
		await run_host()
	else:
		await run_guest()
	print("[%s] WALKIE_FAILS=%d" % [role, fails])
	get_tree().quit(1 if fails > 0 else 0)


func unit_checks() -> void:
	var clip := fake_clip(3, 30000)
	var payloads := WalkieTalkie.chunk_payloads(clip, "audio/webm;codecs=opus", 10000, "t1")
	check(payloads.size() == 3, "30KB clip -> 3 chunks (got %d)" % payloads.size())
	var max_chunk := 0
	for p in payloads:
		max_chunk = maxi(max_chunk, str(p["data"]).length())
	check(max_chunk <= WalkieTalkie.CHUNK_CHARS, "chunk <= 16K chars (max %d)" % max_chunk)
	check(WalkieTalkie.chunk_payloads("", "audio/webm", 1000, "x").is_empty(), "empty clip rejected")
	check(WalkieTalkie.chunk_payloads(clip, "audio/webm", 20000, "x").is_empty(), ">10s clip rejected")
	check(WalkieTalkie.chunk_payloads(clip, "text/html", 1000, "x").is_empty(), "non-audio mime rejected")
	var huge := "A".repeat(WalkieTalkie.MAX_BASE64_CHARS + 1)
	check(WalkieTalkie.chunk_payloads(huge, "audio/webm", 1000, "x").is_empty(), "oversize clip rejected")
	# Out-of-order + duplicate reassembly, local only.
	var before := assembled.size()
	var shuffled := [payloads[2], payloads[0], payloads[0], payloads[1]]
	for p in shuffled:
		walkie.handle_payload(99, p)
	check(assembled.size() == before + 1, "out-of-order+duplicate reassembled once")
	if assembled.size() == before + 1:
		check(str(assembled[-1]["b64"]) == clip, "reassembled bytes identical")
	# Hostile/invalid wire payloads are dropped, never assembled.
	var bad := [
		{"cmd": "voice_msg", "id": "b1", "seq": 0, "total": 999, "mime": "audio/webm", "dur_ms": 1000, "data": "AAAA"},
		{"cmd": "voice_msg", "id": "b2", "seq": 0, "total": 1, "mime": "audio/webm", "dur_ms": 99999, "data": "AAAA"},
		{"cmd": "voice_msg", "id": "b3", "seq": 0, "total": 1, "mime": "text/html", "dur_ms": 1000, "data": "AAAA"},
		{"cmd": "voice_msg", "id": "b4", "seq": 5, "total": 2, "mime": "audio/webm", "dur_ms": 1000, "data": "AAAA"},
		{"cmd": "voice_msg", "id": "b5", "seq": 0, "total": 1, "mime": "audio/webm", "dur_ms": 1000, "data": "A".repeat(WalkieTalkie.CHUNK_CHARS + 1)},
	]
	for p in bad:
		walkie.handle_payload(98, p)
	check(assembled.size() == before + 1, "invalid payloads dropped")


func run_host() -> void:
	NetworkManager.connect_room(relay_url, room)
	await wait_until(func() -> bool: return NetworkManager.is_online() and NetworkManager.connected_peers.size() == 1, "host in room alone")
	await wait_until(func() -> bool: return NetworkManager.connected_peers.size() == 2, "guest joined")
	await get_tree().create_timer(0.5).timeout
	var clip := fake_clip(7, 30000)
	check(walkie.send_voice_message(clip, "audio/webm;codecs=opus", 9800), "host sent 9.8s fake clip")
	# Guest replies with an mp4 clip (Safari mime path).
	await wait_until(func() -> bool:
		for a in assembled:
			if str(a["mime"]) == "audio/mp4":
				return true
		return false, "guest mp4 clip assembled on host")
	for a in assembled:
		if str(a["mime"]) == "audio/mp4":
			check(str(a["b64"]) == fake_clip(9, 12000), "guest clip bytes identical")
			check(int(a["dur_ms"]) == 4200, "guest clip duration preserved")
	await get_tree().create_timer(0.5).timeout
	NetworkManager.disconnect_room()


func run_guest() -> void:
	await get_tree().create_timer(1.5).timeout
	NetworkManager.connect_room(relay_url, room)
	await wait_until(func() -> bool: return NetworkManager.is_online() and NetworkManager.connected_peers.size() == 2, "guest joined, 2 peers")
	await wait_until(func() -> bool:
		for a in assembled:
			if str(a["mime"]).begins_with("audio/webm"):
				return true
		return false, "host webm clip assembled on guest")
	for a in assembled:
		if str(a["mime"]).begins_with("audio/webm"):
			check(str(a["b64"]) == fake_clip(7, 30000), "host clip bytes identical (30KB over relay)")
			check(int(a["dur_ms"]) == 9800, "host clip duration preserved")
	check(walkie.send_voice_message(fake_clip(9, 12000), "audio/mp4", 4200), "guest sent 4.2s mp4 fake clip")
	await get_tree().create_timer(1.0).timeout
	NetworkManager.disconnect_room()

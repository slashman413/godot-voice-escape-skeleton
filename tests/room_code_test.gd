extends Node
## Room-code UX unit checks (no relay needed):
##   godot --headless --path . tests/room_code_test.tscn
## Covers 6-digit generation, grouped display, paste/link cleaning,
## old alphanumeric compatibility, and invite text shape.

var fails := 0


func check(cond: bool, name: String) -> void:
	print("[room-code] %s %s" % ["PASS" if cond else "FAIL", name])
	if not cond:
		fails += 1


func _ready() -> void:
	var nm = load("res://autoload/NetworkManager.gd")
	for i in 200:
		var code: String = nm.generate_room_code()
		if not (code.length() == 6 and code.is_valid_int()):
			check(false, "generated code is 6 digits: " + code)
			break
		if i == 199:
			check(true, "200 generated codes all 6 digits")
	check(nm.format_room_code("012345") == "012 345", "format 3+3 keeps leading zero")
	check(nm.format_room_code("ABC123") == "ABC123", "format old code unchanged")
	check(nm.clean_room_code("123456") == "123456", "bare digits")
	check(nm.clean_room_code("123 456") == "123456", "grouped digits")
	check(nm.clean_room_code("123-456") == "123456", "dashed digits")
	check(nm.clean_room_code(" 012345 ") == "012345", "leading zero + spaces")
	check(nm.clean_room_code("abc123") == "ABC123", "old alphanumeric -> uppercase")
	check(nm.clean_room_code("https://slashman413.itch.io/voice-escape-v2?room=654321") == "654321", "share link ?room=")
	check(nm.clean_room_code("https://slashman413.itch.io/voice-escape-v2#room=654321") == "654321", "share link #room=")
	check(nm.clean_room_code("wss://relay.example.com/room/ABC123") == "ABC123", "relay /room/ link")
	check(nm.clean_room_code("Voice Escape 雙人連線邀請\n房號：123 456\n點連結開啟遊戲：\nhttps://slashman413.itch.io/voice-escape-v2?room=123456\n（若沒自動填，輸入 6 位數字房號 123456 即可）") == "123456", "pasted new invite")
	check(nm.clean_room_code("Voice Escape 雙人連線：選單→雙人連線→加入房間，房號 ABC123（中繼 wss://voice-escape-relay.slashman413.workers.dev）") == "ABC123", "pasted old invite")
	check(nm.clean_room_code("房號是 987654 快加入") == "987654", "prose standalone code")
	check(nm.clean_room_code("") == "", "empty")
	check(nm.clean_room_code("房號") == "", "marker without code")
	check(nm.clean_room_code("12") == "12", "partial typing kept (join validates length)")
	var invite: String = nm.build_invite("123456", nm.DEFAULT_RELAY_URL)
	check(invite.contains("?room=123456"), "invite carries ?room= link")
	check(invite.contains("123 456"), "invite shows grouped code")
	check(not invite.contains("workers.dev"), "invite omits default relay")
	check(nm.build_invite("123456", "wss://relay.example.com").contains("relay.example.com"), "invite keeps custom relay")
	check(nm.clean_room_code(invite) == "123456", "invite round-trips through clean")
	print("[room-code] FAILS=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

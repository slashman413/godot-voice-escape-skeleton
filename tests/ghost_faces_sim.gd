extends Node
## Ghost-face key-moment sim (Chang 2026-12-31: no random faces).
## Verifies: 6 packs x 3 dedicated faces load; face choice is
## deterministic by face_index; every pack defines exactly three
## key moments per side (enter room 3 / enter room 6 / final key
## item) showing faces 1/2/3 in order, once each; the jump-scare
## toggle suppresses presentation; legacy "face_random" is refused;
## ghost-approach timeout is no longer a face.
## Run: godot --headless --path <project> res://tests/ghost_faces_sim.tscn
var fails := 0
var events: Array = []  # [kind, face_index] routed to this client


func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fails += 1


func moment_effects(pack: Dictionary, role: String) -> Array:
	var out: Array = []
	for vid in pack["views"].keys():
		for h in pack["views"][vid]["hotspots"]:
			for eff in h.get("effects", []):
				if str(eff.get("action", "")) == "jump_scare" \
						and str(eff.get("role", "")) == role:
					out.append(eff)
	return out


func _ready() -> void:
	var overlay := ScareOverlay.new()
	add_child(overlay)
	await get_tree().process_frame
	EventBus.jump_scare_requested.connect(
			func(kind: String, _msg: String, face_index: int) -> void:
				events.append([kind, face_index]))

	var pools: Dictionary = ScareOverlay.PACK_FACES
	check(pools.size() == 6, "6 packs in PACK_FACES, got %d" % pools.size())
	var all_paths: Array = []
	for pid in pools:
		var pool: Array = pools[pid]
		check(pool.size() == 3, pid + " pool has 3 faces, got %d" % pool.size())
		for path in pool:
			all_paths.append(path)
			check(ResourceLoader.exists(path), path + " exists")
			var tex := load(path) as Texture2D
			check(tex != null and tex.get_width() == 768,
					path + " loads at width 768")
	check(all_paths.size() == 18, "18 faces total, got %d" % all_paths.size())
	var uniq := {}
	for p in all_paths: uniq[p] = true
	check(uniq.size() == 18, "18 unique face paths, got %d" % uniq.size())

	# Deterministic selection: index 1/2/3 -> pool order, every time.
	for pid in pools:
		GameState.current_pack_id = pid
		var pool: Array = pools[pid]
		var ok := true
		for rep in range(20):
			for idx in [1, 2, 3]:
				if overlay.face_path(idx) != str(pool[idx - 1]):
					ok = false
		check(ok, pid + " face_path deterministic 1/2/3 in order")
	check(overlay.face_path(0) == str(pools[GameState.current_pack_id][0]),
			"face_index 0 clamps to face 1")
	check(overlay.face_path(99) == str(pools[GameState.current_pack_id][2]),
			"face_index 99 clamps to face 3")
	GameState.current_pack_id = "some_external_pack"
	check(overlay.face_path(2) == str(pools["taiwan_old_house"][1]),
			"unknown pack falls back to taiwan pool face 2")

	# Pack data: exactly 3 key moments per side, faces 1/2/3, once each.
	var pack_ids := ["taiwan_old_house", "abandoned_hospital", "occult_manor",
			"abandoned_school", "midnight_metro", "onsen_ryokan"]
	for pid in pack_ids:
		var pack := PackLoader.load_builtin_pack(pid)
		check(not pack.is_empty(), pid + " loads for moment check")
		var total := 0
		for vid in pack["views"].keys():
			for h in pack["views"][vid]["hotspots"]:
				for eff in h.get("effects", []):
					if str(eff.get("action", "")) == "jump_scare":
						total += 1
						check(str(eff.get("kind", "")) == "face",
								pid + " " + vid + " jump_scare is a face, not random/other")
		check(total == 6, pid + " exactly 6 face moments, got %d" % total)
		for role in ["seer", "chanter"]:
			var effs := moment_effects(pack, role)
			check(effs.size() == 3,
					pid + " " + role + " exactly 3 moments, got %d" % effs.size())
			var idxs: Array = []
			var moments: Array = []
			var onces := {}
			for eff in effs:
				idxs.append(int(eff.get("face_index", 0)))
				moments.append(str(eff.get("moment", "")))
				onces[str(eff.get("once_flag", ""))] = true
			check(idxs == [1, 2, 3],
					pid + " " + role + " faces in order 1/2/3: " + str(idxs))
			check(moments == ["enter_room_3", "enter_room_6", "final_key_item"],
					pid + " " + role + " moments: " + str(moments))
			check(onces.size() == 3 and not onces.has(""),
					pid + " " + role + " unique once_flags")

	# Toggle off: presentation suppressed (routing/sanity unaffected).
	GameState.current_pack_id = "abandoned_school"
	overlay.enabled = false
	overlay._last_face_path = ""
	EventBus.jump_scare_requested.emit("face", "", 2)
	await get_tree().create_timer(0.3).timeout
	check(not overlay.visible and not overlay._busy,
			"toggle off: face not presented")
	check(overlay._last_face_path == "",
			"toggle off: no face selected")

	# Legacy random face is refused even with the toggle on.
	overlay.enabled = true
	EventBus.jump_scare_requested.emit("face_random", "", 0)
	await get_tree().create_timer(0.3).timeout
	check(not overlay.visible and not overlay._busy,
			"legacy face_random refused")

	# Integration (solo): both sides' three moments route faces
	# 1/2/3 exactly once; re-firing the same effects does nothing.
	var pack := PackLoader.load_builtin_pack("taiwan_old_house")
	GameState.apply_loaded_pack(pack, false)
	await get_tree().process_frame
	overlay.enabled = false  # routing check only; presentation below
	events.clear()
	for role in ["seer", "chanter"]:
		for eff in moment_effects(GameState.active_pack, role):
			NetworkManager.send_intent_to_host(
					{"cmd": "intent_effects", "effects": [eff]})
	check(events == [["face", 1], ["face", 2], ["face", 3],
			["face", 1], ["face", 2], ["face", 3]],
			"solo both sides route 1/2/3 each: " + str(events))
	var sanity_after := GameState.sanity
	events.clear()
	for role in ["seer", "chanter"]:
		for eff in moment_effects(GameState.active_pack, role):
			NetworkManager.send_intent_to_host(
					{"cmd": "intent_effects", "effects": [eff]})
	check(events.is_empty(), "moments fire once only (once_flag)")
	check(GameState.sanity == sanity_after,
			"re-fire costs no sanity")

	# Ghost-approach timeout: corpse, never a fourth face.
	events.clear()
	GameState.flags["ghost_approaching"] = true
	GameState.ghost_penalty = 8.0
	var san0 := GameState.sanity
	GameState.ghost_deadline_ms = Time.get_ticks_msec() - 1
	await get_tree().process_frame
	await get_tree().process_frame
	check(events == [["corpse", 0]],
			"ghost timeout is corpse, not face: " + str(events))
	check(GameState.sanity == san0 - 8.0, "ghost timeout sanity -8")

	# Presentation: enabled overlay shows exactly the indexed face.
	GameState.current_pack_id = "abandoned_school"
	overlay.enabled = true
	EventBus.jump_scare_requested.emit("face", "", 3)
	var saw_visible := false
	var waited := 0.0
	while waited < 8.0 and not saw_visible:
		await get_tree().process_frame
		waited += get_process_delta_time()
		saw_visible = overlay.visible and overlay._ghost.texture != null
	check(saw_visible, "face scare overlay visible after trigger")
	check(overlay._last_face_path == str(pools["abandoned_school"][2]),
			"presented face is school face 3: " + overlay._last_face_path)
	waited = 0.0
	while waited < 8.0 and overlay._busy:
		await get_tree().process_frame
		waited += get_process_delta_time()
	check(not overlay.visible and not overlay._busy,
			"face scare finishes and hides")

	# Queued face: an ambient scare playing must not swallow a
	# key-moment face (its once_flag is already consumed).
	GameState.current_pack_id = "abandoned_school"
	overlay._last_face_path = ""
	EventBus.jump_scare_requested.emit("walk", "", 0)
	await get_tree().create_timer(0.2).timeout
	check(overlay._busy, "ambient walk playing")
	EventBus.jump_scare_requested.emit("face", "", 2)
	waited = 0.0
	var saw_queued := false
	while waited < 12.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
		if overlay._last_face_path == str(pools["abandoned_school"][1]) \
				and overlay.visible:
			saw_queued = true
			break
	check(saw_queued, "queued key-moment face 2 presented after walk")
	waited = 0.0
	while waited < 8.0 and overlay._busy:
		await get_tree().process_frame
		waited += get_process_delta_time()
	check(not overlay.visible and not overlay._busy,
			"queued face finishes and hides")

	overlay.queue_free()
	await get_tree().process_frame
	print("GHOST FACES SIM fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)

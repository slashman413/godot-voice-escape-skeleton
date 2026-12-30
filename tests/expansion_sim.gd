extends Node
## Expansion walkthrough sim: all 6 packs, solo, hidden ending each.
## Run: godot --headless --path <project> res://tests/expansion_sim.tscn
var fails := 0
var main: Node

func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fails += 1

func hs(view: String, id: String) -> Dictionary:
	for h in GameState.active_pack["views"][view]["hotspots"]:
		if h["id"] == id: return h
	return {}

func exec_hs(view: String, id: String, sel: String = "") -> void:
	InteractionRegistry.execute_hotspot(hs(view, id), GameState.active_pack, sel)

func say(text: String) -> void:
	main._spell_matcher.process_transcript(text, true)

func spell_text(sid: String) -> String:
	for s in GameState.active_pack["spells"]:
		if str(s["id"]).ends_with(sid): return str(s["display_text"])
	return ""

func item_of(hotspot_id: String, view: String) -> String:
	return str(hs(view, hotspot_id).get("item_id", ""))

func solve_side(pre: String, rooms: Array) -> void:
	# rooms: seer 8 / chanter 7 keys in order
	var tool := item_of("p_%s_1" % pre, rooms[0])
	exec_hs(rooms[0], "p_%s_1" % pre)
	exec_hs(rooms[0], "p_%s_2" % pre, tool)
	check(GameState.has_flag(pre + "_lit"), pre + " lit")
	exec_hs(rooms[1], "p_%s_3" % pre)
	# keypad: simulate modal success effects
	NetworkManager.send_intent_to_host({"cmd": "intent_effects",
		"effects": hs(rooms[1], "p_%s_4" % pre)["on_success"]})
	var key_item := ""
	for it in GameState.inventory:
		if it != tool: key_item = it
	check(not key_item.is_empty(), pre + " key item " + key_item)
	exec_hs(rooms[2], "p_%s_5" % pre, key_item)
	check(GameState.has_flag(pre + "_ch1_ready"), pre + " ch1 ready")
	check(GameState.has_flag("ghost_approaching"), pre + " ghost approaches")
	GameState.sanity = 50.0
	var san0 := GameState.sanity
	say(spell_text(pre + "_ward"))
	await get_tree().process_frame
	check(not GameState.has_flag("ghost_approaching"), pre + " ward dispels")
	check(GameState.sanity > san0, pre + " ward sanity up")
	# ch2 door locked before unlock spell
	GameState.switch_local_view(rooms[3])
	exec_hs(rooms[3], "nav_%s_to_%s" % [rooms[3].to_lower(), rooms[4].to_lower()])
	check(GameState.current_view_id == rooms[3], pre + " ch2 door gated")
	say(spell_text(pre + "_unlock"))
	await get_tree().process_frame
	check(GameState.has_flag(pre + "_gate_open"), pre + " gate open")
	say(spell_text(pre + "_unlock"))  # one-shot: already_cast, no crash
	await get_tree().process_frame
	exec_hs(rooms[3], "nav_%s_to_%s" % [rooms[3].to_lower(), rooms[4].to_lower()])
	check(GameState.current_view_id == rooms[4], pre + " entered ch2")
	var ritual := item_of("p_%s_7" % pre, rooms[4])
	exec_hs(rooms[4], "p_%s_7" % pre)
	check(GameState.has_flag("ghost_approaching"), pre + " ghost approaches 2")
	say(spell_text(pre + "_ward"))
	await get_tree().process_frame
	check(not GameState.has_flag("ghost_approaching"), pre + " ward dispels 2 (cooldown ok after time?)")
	# sequence: wrong order resets, right order completes
	exec_hs(rooms[5], "p_%s_9" % pre)
	check(int(GameState.flags.get("seq_%s_%s_progress" % [GameState.current_pack_id, pre], -1)) == 0,
		pre + " sequence wrong resets")
	exec_hs(rooms[4], "p_%s_8" % pre)
	exec_hs(rooms[5], "p_%s_9" % pre)
	exec_hs(rooms[4], "p_%s_10" % pre)
	check(GameState.has_flag(pre + "_seq_done"), pre + " sequence done")
	exec_hs(rooms[5], "p_%s_11" % pre, ritual)
	check(GameState.has_flag(pre + "_ch2_done"), pre + " ch2 done")
	NetworkManager.send_intent_to_host({"cmd": "intent_effects",
		"effects": hs(rooms[5], "p_%s_12" % pre)["on_success"]})
	check(GameState.has_flag(pre + "_silence_done"), pre + " silence done")
	var final_item := item_of("p_%s_13" % pre, rooms[6])
	exec_hs(rooms[6], "p_%s_13" % pre)
	var last: String = rooms[rooms.size() - 1]
	exec_hs(last, "p_%s_14" % pre, final_item)
	check(GameState.has_flag(pre + "_final_ready"), pre + " final ready")

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var pack_ids := ["taiwan_old_house", "abandoned_hospital", "occult_manor",
		"abandoned_school", "midnight_metro", "onsen_ryokan"]
	check(PackLoader.list_builtin_packs().size() == 6, "menu lists 6 packs")
	for pid in pack_ids:
		var pack := PackLoader.load_builtin_pack(pid)
		check(not pack.is_empty(), pid + " loads")
		GameState.apply_loaded_pack(pack, false)
		await get_tree().process_frame
		check(GameState.active_pack["views"].size() == 16, pid + " 16 rooms")
		check(GameState.active_pack["spells"].size() == 6, pid + " 6 spells")
		# collect all docs except hidden room first (15), then H (16th)
		for vid in GameState.active_pack["views"].keys():
			if vid == "H": continue
			exec_hs(vid, "doc_" + str(vid).to_lower())
		check(GameState.doc_count() == 15, pid + " 15 docs, got %d" % GameState.doc_count())
		GameState.switch_local_view("S8")
		exec_hs("S8", "nav_s8_to_h")
		check(GameState.current_view_id == "H", pid + " hidden room entered")
		exec_hs("H", "doc_h")
		check(GameState.doc_count() == 16, pid + " 16 docs")
		# role view memory
		GameState.set_local_role("seer")
		GameState.switch_local_view("S3")
		GameState.set_local_role("chanter")
		GameState.set_local_role("seer")
		check(GameState.current_view_id == "S3", pid + " role view remembered")
		await solve_side("seer", ["S1","S2","S3","S4","S5","S6","S7","S8"])
		await solve_side("chanter", ["C1","C2","C3","C4","C5","C6","C7"])
		# final: chanter final spell alone wins (independence), hidden ending
		say(spell_text("chanter_final"))
		await get_tree().process_frame
		check(GameState.outcome == "won_hidden", pid + " HIDDEN ending, got " + GameState.outcome)
	# ---- normal ending + ghost timeout + idle ward cooldown ----
	var pack2 := PackLoader.load_builtin_pack("abandoned_school")
	GameState.apply_loaded_pack(pack2, false)
	await get_tree().process_frame
	await solve_side("seer", ["S1","S2","S3","S4","S5","S6","S7","S8"])
	await solve_side("chanter", ["C1","C2","C3","C4","C5","C6","C7"])
	say(spell_text("seer_final"))
	await get_tree().process_frame
	check(GameState.outcome == "won", "normal ending without docs, got " + GameState.outcome)
	GameState.apply_loaded_pack(PackLoader.load_builtin_pack("midnight_metro"), false)
	await get_tree().process_frame
	GameState.sanity = 80.0
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [
		{"action": "ghost_approach", "window_sec": 25, "penalty": 8}]})
	check(GameState.has_flag("ghost_approaching"), "ghost approach set")
	GameState.ghost_deadline_ms = Time.get_ticks_msec() - 1
	await get_tree().process_frame
	await get_tree().process_frame
	check(not GameState.has_flag("ghost_approaching"), "ghost timeout clears")
	check(GameState.sanity == 72.0, "ghost timeout sanity -8, got %s" % GameState.sanity)
	say(spell_text("seer_ward"))  # idle ward: no sanity farm
	await get_tree().process_frame
	check(GameState.sanity == 72.0, "idle ward no sanity farm")
	print("EXPANSION SIM fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)

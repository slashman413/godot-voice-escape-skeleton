extends Node
## Host-authoritative state store + RuleEngine executor.

const RitualSyncScript = preload("res://core/puzzle/RitualSync.gd")
const RuleEngineScript = preload("res://core/interaction/RuleEngine.gd")

var active_pack: Dictionary = {}
var current_pack_id: String = ""
var local_role: String = "seer"
var current_view_id: String = ""

var flags: Dictionary = {}
var inventory: Array[String] = []
var sanity: float = 100.0
var outcome: String = "playing"

var ghost_deadline_ms: int = 0
var ghost_penalty: float = 8.0
var _role_views: Dictionary = {}  # solo role-switch returns to your room

var ritual_sync: Node = null
var rule_engine: Node = null


func _ready() -> void:
	ritual_sync = RitualSyncScript.new()
	add_child(ritual_sync)
	rule_engine = RuleEngineScript.new()
	add_child(rule_engine)


func apply_loaded_pack(pack_data: Dictionary, broadcast_to_peers: bool = false) -> void:
	active_pack = pack_data
	current_pack_id = str(pack_data.get("id", ""))
	flags.clear()
	inventory.clear()
	sanity = float(pack_data.get("initial_sanity", 100.0))
	outcome = "playing"

	ritual_sync.load_spells_from_pack(pack_data.get("spells", []))
	AudioManager.load_pack_audio(pack_data.get("_audio", {}))
	AudioManager.set_ambience(str(pack_data.get("ambience", "")))

	var roles: Array = pack_data.get("roles", ["seer", "chanter"])
	if not roles.has(local_role) and not roles.is_empty():
		local_role = str(roles[0])

	_role_views.clear()
	ghost_deadline_ms = 0
	current_view_id = _default_view_for_role(local_role)

	EventBus.pack_loaded.emit(pack_data)
	EventBus.sanity_changed.emit(sanity)
	EventBus.inventory_changed.emit(inventory)
	EventBus.room_view_changed.emit(current_view_id)
	EventBus.game_log_appended.emit("[PACK] Loaded '%s'" % str(pack_data.get("title", "")))

	if broadcast_to_peers and NetworkManager.is_host() and NetworkManager.is_online():
		NetworkManager.broadcast_from_host({"cmd": "load_builtin_pack", "pack_id": current_pack_id})


func set_local_role(role_id: String) -> void:
	if role_id != local_role and not current_view_id.is_empty():
		_role_views[local_role] = current_view_id
	local_role = role_id
	EventBus.role_changed.emit(role_id)
	if not active_pack.is_empty():
		var remembered := str(_role_views.get(role_id, ""))
		var views: Dictionary = active_pack.get("views", {})
		current_view_id = remembered if views.has(remembered) else _default_view_for_role(role_id)
		EventBus.room_view_changed.emit(current_view_id)


func _process(_delta: float) -> void:
	# Host-authoritative ghost-approach deadline (solo = local host).
	if outcome != "playing" or not NetworkManager.is_host():
		return
	if has_flag("ghost_approaching") and ghost_deadline_ms > 0 and Time.get_ticks_msec() >= ghost_deadline_ms:
		ghost_deadline_ms = 0
		NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": "ghost_approaching", "value": false})
		NetworkManager.broadcast_from_host({"cmd": "state_sanity", "value": clampf(sanity - ghost_penalty, 0.0, 100.0)})
		NetworkManager.broadcast_from_host({"cmd": "state_jump_scare", "kind": "corpse", "message": "來不及唸咒——它已經站在你面前！（理智 -%d）" % int(ghost_penalty)})


func switch_local_view(view_id: String) -> void:
	var views: Dictionary = active_pack.get("views", {})
	if views.has(view_id):
		current_view_id = view_id
		EventBus.room_view_changed.emit(view_id)


func _default_view_for_role(role_id: String) -> String:
	var role_views: Dictionary = active_pack.get("role_start_views", {})
	if role_views.has(role_id):
		return str(role_views[role_id])
	var views: Dictionary = active_pack.get("views", {})
	return str(views.keys()[0]) if not views.is_empty() else ""


func has_flag(key: String) -> bool:
	return bool(flags.get(key, false))


func has_item(item_id: String) -> bool:
	return inventory.has(item_id)


func doc_count() -> int:
	var n := 0
	for k in flags.keys():
		if str(k).begins_with("doc_") and bool(flags[k]):
			n += 1
	return n


func docs_total() -> int:
	return int(active_pack.get("documents_total", 0))


func sync_full_state_to_peer(peer_id: int) -> void:
	if not NetworkManager.is_host():
		return
	NetworkManager.send_from_host_to_peer(peer_id, {
		"cmd": "state_snapshot",
		"pack_id": current_pack_id,
		"flags": flags,
		"inventory": inventory,
		"sanity": sanity,
		"outcome": outcome,
		"ritual": ritual_sync.export_state(),
		"ghost_remaining_ms": maxi(0, ghost_deadline_ms - Time.get_ticks_msec()) if has_flag("ghost_approaching") else 0,
		"ghost_penalty": ghost_penalty,
	})


func handle_network_message(from_peer_id: int, payload: Dictionary) -> void:
	var cmd := str(payload.get("cmd", ""))
	match cmd:
		"load_builtin_pack":
			# Host switched packs: peers load the same builtin pack locally.
			# (broadcast_from_host also delivers to the host itself; skip there.)
			if not NetworkManager.is_host():
				var pid := str(payload.get("pack_id", ""))
				var pack := PackLoader.load_builtin_pack(pid)
				if not pack.is_empty():
					apply_loaded_pack(pack, false)
		"intent_effects":
			if NetworkManager.is_host() and outcome == "playing":
				rule_engine.execute_effects_on_host(from_peer_id, payload.get("effects", []))
		"intent_spell":
			if NetworkManager.is_host() and outcome == "playing":
				_host_evaluate_spell(from_peer_id, str(payload.get("spell_id", "")), float(payload.get("confidence", 0.0)))
		"intent_taboo":
			if NetworkManager.is_host() and outcome == "playing":
				_host_apply_taboo(from_peer_id, str(payload.get("taboo_id", "")), str(payload.get("matched_word", "")), float(payload.get("penalty", 15.0)))
		"state_snapshot":
			var snap_pack_id := str(payload.get("pack_id", ""))
			if not snap_pack_id.is_empty() and snap_pack_id != current_pack_id:
				var snap_pack := PackLoader.load_builtin_pack(snap_pack_id)
				if not snap_pack.is_empty():
					apply_loaded_pack(snap_pack, false)
			var snap_flags: Variant = payload.get("flags", {})
			if typeof(snap_flags) == TYPE_DICTIONARY:
				flags = snap_flags.duplicate(true)
			inventory.clear()
			for item in payload.get("inventory", []):
				inventory.append(str(item))
			sanity = float(payload.get("sanity", 100.0))
			outcome = str(payload.get("outcome", "playing"))
			var ritual_state: Variant = payload.get("ritual", {})
			if typeof(ritual_state) == TYPE_DICTIONARY:
				ritual_sync.import_state(ritual_state)
			ghost_penalty = float(payload.get("ghost_penalty", ghost_penalty))
			var ghost_left := int(payload.get("ghost_remaining_ms", 0))
			ghost_deadline_ms = Time.get_ticks_msec() + ghost_left if ghost_left > 0 else 0
			EventBus.sanity_changed.emit(sanity)
			EventBus.inventory_changed.emit(inventory)
			for k in flags.keys():
				EventBus.state_flag_changed.emit(StringName(str(k)), flags[k])
		"state_flag":
			var key := str(payload.get("key", ""))
			var val: Variant = payload.get("value", false)
			flags[key] = val
			if key == "ghost_approaching" and not bool(val):
				ghost_deadline_ms = 0
			EventBus.state_flag_changed.emit(StringName(key), val)
			EventBus.game_log_appended.emit("[STATE] %s = %s" % [key, str(val)])
		"state_inventory":
			inventory.clear()
			for item in payload.get("items", []):
				inventory.append(str(item))
			EventBus.inventory_changed.emit(inventory)
		"state_sanity":
			sanity = float(payload.get("value", sanity))
			EventBus.sanity_changed.emit(sanity)
			if sanity <= 0.0 and outcome == "playing":
				outcome = "lost"
				EventBus.game_outcome_reached.emit("lost", "理智徹底崩潰，黑暗吞沒了整個空間...")
		"state_toast":
			EventBus.toast_requested.emit(str(payload.get("message", "")), Color.html(str(payload.get("color", "#f2e8cf"))))
		"state_sfx":
			AudioManager.play_sfx(str(payload.get("sfx", "click")))
		"state_scare":
			AudioManager.play_sfx("scare")
			EventBus.scare_triggered.emit(float(payload.get("intensity", 0.8)))
		"state_jump_scare":
			EventBus.jump_scare_requested.emit(str(payload.get("kind", "shadow")), str(payload.get("message", "")), int(payload.get("face_index", 0)))
		"state_outcome":
			outcome = str(payload.get("outcome", "won"))
			EventBus.game_outcome_reached.emit(outcome, str(payload.get("message", "")))
		"ritual_event":
			var spell_id := StringName(str(payload.get("spell_id", "")))
			var status := str(payload.get("status", ""))
			var actor := int(payload.get("actor_peer_id", 0))
			EventBus.ritual_progress_updated.emit(spell_id, status, actor)
			EventBus.game_log_appended.emit("[RITUAL] P%d -> %s (%s)" % [actor, String(spell_id), status])
		"state_log":
			EventBus.game_log_appended.emit(str(payload.get("message", "")))


func _host_evaluate_spell(actor_peer_id: int, spell_id: String, confidence: float) -> void:
	var result: Dictionary = ritual_sync.evaluate_spell(actor_peer_id, spell_id, confidence)
	var status := str(result.get("status", "ignored"))
	NetworkManager.broadcast_from_host({
		"cmd": "ritual_event",
		"spell_id": spell_id,
		"status": status,
		"actor_peer_id": actor_peer_id,
	})
	if status == "already_cast":
		NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": "這句咒語已經生效過了，不必再唸。", "color": "#a7c4bc"})
	elif status == "spell_cooldown":
		NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": "退散咒還在回氣，稍等幾秒再唸。", "color": "#ffd166"})
	elif status == "step_primed":
		var solo := NetworkManager.get_peer_count() <= 1
		NetworkManager.broadcast_from_host({
			"cmd": "state_toast",
			"message": "前半段咒語已共鳴！請在 30 秒內接唸後半段！" if solo else "前半段咒語已共鳴！請隊友接唸後半段！",
			"color": "#ffd166",
		})
		NetworkManager.broadcast_from_host({"cmd": "state_sfx", "sfx": "unlock"})
	elif status == "ritual_completed":
		rule_engine.execute_effects_on_host(actor_peer_id, result.get("on_complete", []))
	elif status in ["missing_prerequisite", "relay_window_expired", "requires_partner_peer", "unknown_spell"]:
		var reason := "儀式尚未對齊"
		match status:
			"missing_prerequisite":
				reason = "後半段沒有反應：要先唸完前半段咒語，才能接唸這一句"
			"relay_window_expired":
				reason = "接唸太慢，咒語共鳴已消散：請從前半段重新唸起"
			"requires_partner_peer":
				reason = "這一句必須由另一位隊友接唸（多人模式）"
			"unknown_spell":
				reason = "這不是本場景的咒語"
		NetworkManager.broadcast_from_host({
			"cmd": "state_toast",
			"message": reason,
			"color": "#ef476f",
		})


func _host_apply_taboo(actor_peer_id: int, taboo_id: String, matched_word: String, penalty: float) -> void:
	var next_sanity := clampf(sanity - penalty, 0.0, 100.0)
	NetworkManager.broadcast_from_host({"cmd": "state_sanity", "value": next_sanity})
	NetworkManager.broadcast_from_host({"cmd": "state_scare", "intensity": 0.9})
	NetworkManager.broadcast_from_host({
		"cmd": "state_toast",
		"message": "禁忌觸發！有人說出了「%s」（理智 -%.0f）" % [matched_word, penalty],
		"color": "#ff4d6d",
	})
	NetworkManager.broadcast_from_host({
		"cmd": "state_log",
		"message": "[TABOO] P%d spoke '%s' (%s). Sanity -> %.0f" % [actor_peer_id, matched_word, taboo_id, next_sanity],
	})


func on_became_host() -> void:
	# Host migration mid-ghost-approach: the deadline lived on the old
	# host, so grant a fresh grace window instead of a stuck flag.
	if outcome == "playing" and has_flag("ghost_approaching") and ghost_deadline_ms <= 0:
		ghost_deadline_ms = Time.get_ticks_msec() + 15000

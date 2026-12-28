extends Node
## Host-authoritative state store + RuleEngine executor for any loaded Scenario Pack.

const RitualSyncScript = preload("res://core/puzzle/RitualSync.gd")
const RuleEngineScript = preload("res://core/interaction/RuleEngine.gd")

var active_pack: Dictionary = {}
var current_pack_id: String = ""
var local_role: String = "seer"
var current_view_id: String = ""

var flags: Dictionary = {} # String -> Variant
var inventory: Array[String] = []
var sanity: float = 100.0
var outcome: String = "playing" # "playing" | "won" | "lost"

var ritual_sync: Node = null
var rule_engine: Node = null


func _ready() -> void:
	ritual_sync = RitualSyncScript.new()
	ritual_sync.name = "RitualSync"
	add_child(ritual_sync)

	rule_engine = RuleEngineScript.new()
	rule_engine.name = "RuleEngine"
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

	var roles: Array = pack_data.get("roles", ["seer", "chanter"])
	if not roles.has(local_role) and not roles.is_empty():
		local_role = str(roles[0])

	current_view_id = _default_view_for_role(local_role)

	EventBus.pack_loaded.emit(pack_data)
	EventBus.sanity_changed.emit(sanity)
	EventBus.inventory_changed.emit(inventory)
	EventBus.room_view_changed.emit(current_view_id)
	EventBus.game_log_appended.emit("[PACK] Loaded '%s' (%s)" % [str(pack_data.get("title", "")), current_pack_id])

	if broadcast_to_peers and NetworkManager.is_host() and NetworkManager.is_online():
		NetworkManager.broadcast_from_host({
			"cmd": "load_builtin_pack",
			"pack_id": current_pack_id,
		})


func set_local_role(role_id: String) -> void:
	local_role = role_id
	EventBus.role_changed.emit(role_id)
	if not active_pack.is_empty():
		current_view_id = _default_view_for_role(role_id)
		EventBus.room_view_changed.emit(current_view_id)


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
	if not views.is_empty():
		return str(views.keys()[0])
	return ""


func has_flag(key: String) -> bool:
	return bool(flags.get(key, false))


func has_item(item_id: String) -> bool:
	return inventory.has(item_id)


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
	})


# --- Network message dispatcher ---

func handle_network_message(from_peer_id: int, payload: Dictionary) -> void:
	var cmd := str(payload.get("cmd", ""))
	match cmd:
		"intent_effects":
			if NetworkManager.is_host() and outcome == "playing":
				var effects: Array = payload.get("effects", [])
				rule_engine.execute_effects_on_host(from_peer_id, effects)

		"intent_spell":
			if NetworkManager.is_host() and outcome == "playing":
				_host_evaluate_spell(
					from_peer_id,
					str(payload.get("spell_id", "")),
					float(payload.get("confidence", 0.0))
				)

		"intent_taboo":
			if NetworkManager.is_host() and outcome == "playing":
				_host_apply_taboo(
					from_peer_id,
					str(payload.get("taboo_id", "")),
					str(payload.get("matched_word", "")),
					float(payload.get("penalty", 15.0))
				)

		"state_snapshot":
			var remote_pack := str(payload.get("pack_id", ""))
			if not remote_pack.is_empty() and remote_pack != current_pack_id:
				EventBus.game_log_appended.emit("[PACK] Host is running pack '%s' (select it to sync visuals)" % remote_pack)
			var snap_flags: Variant = payload.get("flags", {})
			if typeof(snap_flags) == TYPE_DICTIONARY:
				flags = snap_flags.duplicate(true)
			inventory.clear()
			for item in payload.get("inventory", []):
				inventory.append(str(item))
			sanity = float(payload.get("sanity", 100.0))
			outcome = str(payload.get("outcome", "playing"))
			EventBus.sanity_changed.emit(sanity)
			EventBus.inventory_changed.emit(inventory)
			for k in flags.keys():
				EventBus.state_flag_changed.emit(StringName(str(k)), flags[k])

		"state_flag":
			var key := str(payload.get("key", ""))
			var val: Variant = payload.get("value", false)
			flags[key] = val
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
			var color_hex := str(payload.get("color", "#f2e8cf"))
			EventBus.toast_requested.emit(str(payload.get("message", "")), Color.html(color_hex))

		"state_sfx":
			AudioManager.play_sfx(str(payload.get("sfx", "click")))

		"state_scare":
			AudioManager.play_sfx("scare")
			EventBus.scare_triggered.emit(float(payload.get("intensity", 0.8)))

		"state_outcome":
			outcome = str(payload.get("outcome", "won"))
			EventBus.game_outcome_reached.emit(outcome, str(payload.get("message", "")))

		"ritual_event":
			var spell_id := StringName(str(payload.get("spell_id", "")))
			var status := str(payload.get("status", ""))
			var actor := int(payload.get("actor_peer_id", 0))
			EventBus.ritual_progress_updated.emit(spell_id, status, actor)
			EventBus.game_log_appended.emit("[RITUAL] Peer %d -> %s (%s)" % [actor, String(spell_id), status])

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

	if status == "step_primed":
		NetworkManager.broadcast_from_host({
			"cmd": "state_toast",
			"message": "前半段咒語已共鳴！請隊友在限時內接唸後半段！",
			"color": "#ffd166",
		})
		NetworkManager.broadcast_from_host({"cmd": "state_sfx", "sfx": "unlock"})
	elif status == "ritual_completed":
		var effects: Array = result.get("on_complete", [])
		rule_engine.execute_effects_on_host(actor_peer_id, effects)
	elif status in ["missing_prerequisite", "relay_window_expired", "requires_partner_peer"]:
		NetworkManager.broadcast_from_host({
			"cmd": "state_toast",
			"message": "儀式尚未對齊 (%s)" % status,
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
		"message": "[TABOO] Peer %d spoke '%s' (%s). Sanity -> %.0f" % [actor_peer_id, matched_word, taboo_id, next_sanity],
	})

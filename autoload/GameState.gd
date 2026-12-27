extends Node
## Host-authoritative state store.
## All puzzle flags, sanity, and ritual progress are mutated ONLY on the Host
## and broadcast to every peer via reliable RPCs.

const RitualSyncScript = preload("res://core/puzzle/RitualSync.gd")

var flags: Dictionary = {} # StringName -> Variant
var sanity: float = 100.0
var ritual_sync: Node = null


func _ready() -> void:
	ritual_sync = RitualSyncScript.new()
	ritual_sync.name = "RitualSync"
	add_child(ritual_sync)


func register_chapter_spells(spells: Array[SpellData]) -> void:
	ritual_sync.load_spells(spells)


func get_flag(key: StringName, default_value: Variant = false) -> Variant:
	return flags.get(key, default_value)


# --- Host-only mutation handlers ---

func host_handle_spell_intent(actor_peer_id: int, spell_id: StringName, confidence: float) -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		return

	var result: Dictionary = ritual_sync.evaluate_spell(actor_peer_id, spell_id, confidence)
	var status: String = result.get("status", "ignored")
	var unlocked_flag: StringName = result.get("unlocked_flag", &"")

	_broadcast_ritual_event(spell_id, status, actor_peer_id)

	if unlocked_flag != &"":
		host_set_flag(unlocked_flag, true)


func host_handle_taboo_intent(actor_peer_id: int, taboo_id: StringName, matched_word: String) -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		return

	var next_sanity := clampf(sanity - 15.0, 0.0, 100.0)
	_broadcast_sanity(next_sanity)
	_broadcast_log(
		"[TABOO] Peer %d spoke forbidden word '%s' (%s)! Sanity -> %.0f"
		% [actor_peer_id, matched_word, String(taboo_id), next_sanity]
	)


func host_set_flag(key: StringName, value: Variant) -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		return
	if multiplayer.multiplayer_peer == null:
		_rpc_apply_flag(key, value)
		return
	_rpc_apply_flag.rpc(key, value)


func sync_full_state_to_peer(peer_id: int) -> void:
	if not NetworkManager.is_host():
		return
	_rpc_apply_full_snapshot.rpc_id(peer_id, flags, sanity)


# --- Broadcast helpers ---

func _broadcast_sanity(new_sanity: float) -> void:
	if multiplayer.multiplayer_peer == null:
		_rpc_apply_sanity(new_sanity)
		return
	_rpc_apply_sanity.rpc(new_sanity)


func _broadcast_ritual_event(spell_id: StringName, status: String, actor_peer_id: int) -> void:
	if multiplayer.multiplayer_peer == null:
		_rpc_apply_ritual_event(spell_id, status, actor_peer_id)
		return
	_rpc_apply_ritual_event.rpc(spell_id, status, actor_peer_id)


func _broadcast_log(message: String) -> void:
	if multiplayer.multiplayer_peer == null:
		_rpc_apply_log(message)
		return
	_rpc_apply_log.rpc(message)


# --- Authority -> All Peers RPCs ---

@rpc("authority", "call_local", "reliable")
func _rpc_apply_full_snapshot(snapshot_flags: Dictionary, snapshot_sanity: float) -> void:
	flags = snapshot_flags.duplicate(true)
	sanity = snapshot_sanity
	EventBus.sanity_changed.emit(sanity)
	for k in flags.keys():
		EventBus.state_flag_changed.emit(k, flags[k])


@rpc("authority", "call_local", "reliable")
func _rpc_apply_flag(key: StringName, value: Variant) -> void:
	flags[key] = value
	EventBus.state_flag_changed.emit(key, value)
	EventBus.game_log_appended.emit("[STATE] Flag '%s' = %s" % [String(key), str(value)])


@rpc("authority", "call_local", "reliable")
func _rpc_apply_sanity(new_sanity: float) -> void:
	sanity = new_sanity
	EventBus.sanity_changed.emit(sanity)


@rpc("authority", "call_local", "reliable")
func _rpc_apply_ritual_event(spell_id: StringName, status: String, actor_peer_id: int) -> void:
	EventBus.ritual_progress_updated.emit(spell_id, status, actor_peer_id)
	EventBus.game_log_appended.emit(
		"[RITUAL] Peer %d -> %s (%s)" % [actor_peer_id, String(spell_id), status]
	)


@rpc("authority", "call_local", "reliable")
func _rpc_apply_log(message: String) -> void:
	EventBus.game_log_appended.emit(message)

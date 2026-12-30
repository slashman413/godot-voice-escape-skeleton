class_name RitualSync
extends Node

var _spells_by_id: Dictionary = {}
var _last_cast_time_ms: Dictionary = {}
var _last_cast_peer: Dictionary = {}
var _cast_done: Dictionary = {}  # one-shot spells already completed


func load_spells_from_pack(spells: Array) -> void:
	_spells_by_id.clear()
	_last_cast_time_ms.clear()
	_last_cast_peer.clear()
	_cast_done.clear()
	for spell_var in spells:
		if typeof(spell_var) == TYPE_DICTIONARY:
			var sid := str(spell_var.get("id", ""))
			if not sid.is_empty():
				_spells_by_id[sid] = spell_var


func evaluate_spell(actor_peer_id: int, spell_id: String, _confidence: float) -> Dictionary:
	if not _spells_by_id.has(spell_id):
		return {"status": "unknown_spell", "on_complete": []}

	var spell: Dictionary = _spells_by_id[spell_id]
	var now_ms := Time.get_ticks_msec()
	# One-shot spells (unlock / final) cannot be farmed by re-chanting;
	# ward spells set repeatable=true and are bounded by cooldown_sec.
	if _cast_done.has(spell_id) and not bool(spell.get("repeatable", false)):
		return {"status": "already_cast", "on_complete": []}
	# Ward spells always work while a ghost is actually approaching;
	# cooldown only stops idle spam-farming.
	var cooldown_sec := float(spell.get("cooldown_sec", 0.0))
	if str(spell.get("kind", "")) == "ward" and GameState.has_flag("ghost_approaching"):
		cooldown_sec = 0.0
	if cooldown_sec > 0.0 and _last_cast_time_ms.has(spell_id):
		if float(now_ms - int(_last_cast_time_ms[spell_id])) / 1000.0 < cooldown_sec:
			return {"status": "spell_cooldown", "on_complete": []}
	var prev_spell := str(spell.get("required_prev_spell", ""))

	if not prev_spell.is_empty():
		if not _last_cast_time_ms.has(prev_spell):
			return {"status": "missing_prerequisite", "on_complete": []}
		var elapsed_sec := float(now_ms - int(_last_cast_time_ms[prev_spell])) / 1000.0
		var window_sec := float(spell.get("relay_window_sec", 6.0))
		if NetworkManager.get_peer_count() <= 1:
			# Solo: the same player must switch view / re-open input and
			# chant the second half themselves; 6s was not enough.
			window_sec = maxf(window_sec, 30.0)
		if elapsed_sec > window_sec:
			return {"status": "relay_window_expired", "on_complete": []}
		var prev_peer := int(_last_cast_peer.get(prev_spell, -1))
		if bool(spell.get("require_different_peer", true)) and NetworkManager.get_peer_count() > 1:
			if prev_peer == actor_peer_id:
				return {"status": "requires_partner_peer", "on_complete": []}

	_last_cast_time_ms[spell_id] = now_ms
	_last_cast_peer[spell_id] = actor_peer_id
	_cast_done[spell_id] = true

	var on_complete: Array = spell.get("on_complete", [])
	var status := "ritual_completed" if not on_complete.is_empty() else "step_primed"
	return {"status": status, "on_complete": on_complete}

func export_state() -> Dictionary:
	return {"cast_done": _cast_done.keys()}


func import_state(state: Dictionary) -> void:
	_cast_done.clear()
	for sid in state.get("cast_done", []):
		_cast_done[str(sid)] = true

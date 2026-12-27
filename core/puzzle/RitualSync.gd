class_name RitualSync
extends Node
## Host-side evaluator for solo spells and 2-player relay rituals.

var _spells_by_id: Dictionary = {} # StringName -> SpellData
var _last_cast_time_ms: Dictionary = {} # StringName -> int
var _last_cast_peer: Dictionary = {} # StringName -> int


func load_spells(spells: Array[SpellData]) -> void:
	_spells_by_id.clear()
	for spell in spells:
		if spell != null and spell.spell_id != &"":
			_spells_by_id[spell.spell_id] = spell


func evaluate_spell(actor_peer_id: int, spell_id: StringName, _confidence: float) -> Dictionary:
	if not _spells_by_id.has(spell_id):
		return {"status": "unknown_spell", "unlocked_flag": &""}

	var spell: SpellData = _spells_by_id[spell_id]
	var now_ms := Time.get_ticks_msec()

	if spell.required_prev_spell != &"":
		if not _last_cast_time_ms.has(spell.required_prev_spell):
			return {"status": "missing_prerequisite", "unlocked_flag": &""}

		var elapsed_sec := float(now_ms - int(_last_cast_time_ms[spell.required_prev_spell])) / 1000.0
		if elapsed_sec > spell.relay_window_sec:
			return {"status": "relay_window_expired", "unlocked_flag": &""}

		var prev_peer := int(_last_cast_peer.get(spell.required_prev_spell, -1))
		if spell.require_different_peer and multiplayer.multiplayer_peer != null:
			if multiplayer.get_peers().size() > 0 and prev_peer == actor_peer_id:
				return {"status": "requires_partner_peer", "unlocked_flag": &""}

	_last_cast_time_ms[spell_id] = now_ms
	_last_cast_peer[spell_id] = actor_peer_id

	var status := "ritual_completed" if spell.unlocks_flag != &"" else "step_primed"
	return {"status": status, "unlocked_flag": spell.unlocks_flag}

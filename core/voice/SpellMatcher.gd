class_name SpellMatcher
extends Node
## Matches local STT transcripts against the active Scenario Pack's spells & taboo words.

@export var trigger_cooldown_ms: int = 1500

var active_spells: Array = []
var active_taboos: Array = []
var _last_trigger_ms: Dictionary = {}


func configure_from_pack(pack: Dictionary) -> void:
	active_spells = pack.get("spells", [])
	active_taboos = pack.get("taboos", [])
	_last_trigger_ms.clear()


func process_transcript(raw_text: String, is_final: bool = true) -> void:
	var normalized := _normalize(raw_text)
	if normalized.is_empty():
		return

	EventBus.local_transcript_received.emit(raw_text, is_final)
	var now_ms := Time.get_ticks_msec()

	# 1. Check taboo words immediately (even on interim transcripts)
	for taboo_var in active_taboos:
		var taboo: Dictionary = taboo_var
		for word_var in taboo.get("words", []):
			var word := str(word_var)
			var norm_word := _normalize(word)
			if not norm_word.is_empty() and normalized.contains(norm_word):
				var key := "taboo:" + str(taboo.get("id", word))
				if _can_trigger(key, now_ms):
					NetworkManager.send_intent_to_host({
						"cmd": "intent_taboo",
						"taboo_id": str(taboo.get("id", "taboo")),
						"matched_word": word,
						"penalty": float(taboo.get("sanity_penalty", 15.0)),
					})
				break

	if not is_final:
		return

	# 2. Match best qualifying spell
	var best_spell: Dictionary = {}
	var best_score: float = 0.0
	for spell_var in active_spells:
		var spell: Dictionary = spell_var
		var conds: Array = spell.get("when", [])
		if not conds.is_empty() and not GameState.rule_engine.check_conditions(conds):
			continue
		var score := _score_spell(normalized, spell)
		var min_ratio := float(spell.get("min_match_ratio", 0.5))
		if score >= min_ratio and score > best_score:
			best_score = score
			best_spell = spell

	if not best_spell.is_empty():
		var spell_id := str(best_spell.get("id", ""))
		if _can_trigger("spell:" + spell_id, now_ms):
			NetworkManager.send_intent_to_host({
				"cmd": "intent_spell",
				"spell_id": spell_id,
				"confidence": best_score,
			})


func _can_trigger(key: String, now_ms: int) -> bool:
	var prev := int(_last_trigger_ms.get(key, -999999))
	if now_ms - prev < trigger_cooldown_ms:
		return false
	_last_trigger_ms[key] = now_ms
	return true


func _score_spell(normalized_text: String, spell: Dictionary) -> float:
	var keywords: Array = spell.get("keywords", [])
	if keywords.is_empty():
		return 0.0
	var hits := 0
	for kw_var in keywords:
		var norm_kw := _normalize(str(kw_var))
		if not norm_kw.is_empty() and normalized_text.contains(norm_kw):
			hits += 1
	return float(hits) / float(keywords.size())


func _normalize(text: String) -> String:
	var out := text.to_lower().strip_edges()
	for ch in [" ", ",", ".", "!", "?", "，", "。", "！", "？", "、", "『", "』", "「", "」"]:
		out = out.replace(ch, "")
	return out

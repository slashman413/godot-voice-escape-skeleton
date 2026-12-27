class_name SpellMatcher
extends Node
## Matches local STT transcripts against active SpellData and TabooData resources.
## Uses keyword coverage so noisy horror environments don't frustrate players.

var active_spells: Array[SpellData] = []
var active_taboos: Array[TabooData] = []


func configure(spells: Array[SpellData], taboos: Array[TabooData]) -> void:
	active_spells = spells
	active_taboos = taboos


func process_transcript(raw_text: String) -> void:
	var normalized := _normalize(raw_text)
	if normalized.is_empty():
		return

	EventBus.local_transcript_received.emit(raw_text)

	# 1. Always check taboo words first (high priority curse)
	for taboo in active_taboos:
		for word in taboo.forbidden_words:
			var norm_word := _normalize(word)
			if not norm_word.is_empty() and normalized.contains(norm_word):
				EventBus.local_taboo_triggered.emit(taboo.taboo_id, word)
				NetworkManager.send_taboo_intent(taboo.taboo_id, word)
				break

	# 2. Match best qualifying spell
	var best_spell: SpellData = null
	var best_score: float = 0.0

	for spell in active_spells:
		var score := _score_spell(normalized, spell)
		if score >= spell.min_match_ratio and score > best_score:
			best_score = score
			best_spell = spell

	if best_spell != null:
		EventBus.local_spell_matched.emit(best_spell.spell_id, best_score, raw_text)
		NetworkManager.send_voice_spell_intent(best_spell.spell_id, best_score)


func _score_spell(normalized_text: String, spell: SpellData) -> float:
	if spell.keywords.is_empty():
		return 0.0
	var hits: int = 0
	for kw in spell.keywords:
		var norm_kw := _normalize(kw)
		if not norm_kw.is_empty() and normalized_text.contains(norm_kw):
			hits += 1
	return float(hits) / float(spell.keywords.size())


func _normalize(text: String) -> String:
	var out := text.to_lower().strip_edges()
	for ch in [" ", ",", ".", "!", "?", "，", "。", "！", "？", "、"]:
		out = out.replace(ch, "")
	return out

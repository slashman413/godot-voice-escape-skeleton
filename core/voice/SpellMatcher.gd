class_name SpellMatcher
extends Node
## Simple spell/taboo matcher.
## - Strips punctuation/spaces and normalizes digits/simplified chars.
## - Combines consecutive final ASR chunks within an 8s window so pausing at
##   commas (e.g. first 4 chars + pause + next 4 chars) still matches the full spell.

@export var trigger_cooldown_ms: int = 1500
@export var taboo_cooldown_ms: int = 5000
@export var rolling_window_ms: int = 8000

var active_spells: Array = []
var active_taboos: Array = []
var _last_trigger_ms: Dictionary = {}
var _recent_chunks: Array[Dictionary] = []


func configure_from_pack(pack: Dictionary) -> void:
	active_spells = pack.get("spells", [])
	active_taboos = pack.get("taboos", [])
	_last_trigger_ms.clear()
	_recent_chunks.clear()


func process_transcript(raw_text: String, is_final: bool = true, source: String = "voice") -> void:
	var normalized := _normalize(raw_text)
	if normalized.is_empty():
		return
	EventBus.local_transcript_received.emit(raw_text, is_final)
	if not is_final:
		return
	var now_ms := Time.get_ticks_msec()
	_prune_chunks(now_ms)

	if _recent_chunks.is_empty() or str(_recent_chunks[-1].get("text", "")) != normalized:
		_recent_chunks.append({"text": normalized, "ms": now_ms})
		while _recent_chunks.size() > 6:
			_recent_chunks.pop_front()
	var combined := _build_combined_text()

	for taboo_var in active_taboos:
		var taboo: Dictionary = taboo_var
		for word_var in taboo.get("words", []):
			var word := str(word_var)
			var norm_word := _normalize(word)
			if not norm_word.is_empty() and normalized.contains(norm_word):
				if _can_trigger("taboo:" + str(taboo.get("id", word)), now_ms, taboo_cooldown_ms):
					NetworkManager.send_intent_to_host({
						"cmd": "intent_taboo",
						"taboo_id": str(taboo.get("id", "taboo")),
						"matched_word": word,
						"penalty": float(taboo.get("sanity_penalty", 15.0)),
					})
				break

	var best_spell: Dictionary = {}
	var best_score: float = 0.0
	var blocked_by_prereq := false
	var partial_match := false
	for spell_var in active_spells:
		var spell: Dictionary = spell_var
		var score := maxf(_score_spell(normalized, spell), _score_spell(combined, spell))
		var required := maxf(float(spell.get("min_match_ratio", 0.5)), 0.51)
		if score > 0.0 and score < required:
			partial_match = true
		var conds: Array = spell.get("when", [])
		if not conds.is_empty() and not GameState.rule_engine.check_conditions(conds):
			if score >= required:
				blocked_by_prereq = true
			continue
		if score >= required and score > best_score:
			best_score = score
			best_spell = spell

	if best_spell.is_empty():
		if blocked_by_prereq:
			EventBus.toast_requested.emit("咒語唸對了，但還沒有反應：先完成場景機關、集齊條件再唸。", Color.html("#ffd166"))
		elif partial_match:
			if source == "voice":
				EventBus.toast_requested.emit("已辨識「%s」，請繼續唸完後半句…" % raw_text.strip_edges(), Color.html("#ffd166"))
			else:
				EventBus.toast_requested.emit("只唸對一部分咒語，沒有反應：請完整唸出整句。", Color.html("#ffd166"))
		elif source == "manual":
			EventBus.toast_requested.emit("「%s」沒有反應：不是這裡的咒語，或時機未到。" % raw_text.strip_edges(), Color.html("#adb5bd"))

	if not best_spell.is_empty():
		var spell_id := str(best_spell.get("id", ""))
		var cd := 0 if str(best_spell.get("kind", "")) == "ward" else trigger_cooldown_ms
		if _can_trigger("spell:" + spell_id, now_ms, cd):
			_recent_chunks.clear()
			NetworkManager.send_intent_to_host({
				"cmd": "intent_spell",
				"spell_id": spell_id,
				"confidence": best_score,
			})


func _prune_chunks(now_ms: int) -> void:
	while not _recent_chunks.is_empty():
		if now_ms - int(_recent_chunks[0].get("ms", 0)) > rolling_window_ms:
			_recent_chunks.pop_front()
		else:
			break


func _build_combined_text() -> String:
	var parts: PackedStringArray = []
	for c in _recent_chunks:
		parts.append(str(c.get("text", "")))
	return "".join(parts)


func _can_trigger(key: String, now_ms: int, cooldown_ms: int) -> bool:
	var prev := int(_last_trigger_ms.get(key, -999999))
	if now_ms - prev < cooldown_ms:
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
	var strip_chars := [
		" ", "\t", "\n", "\r", "　",
		",", ".", "!", "?", ":", ";", "'", "\"", "-", "_", "/", "\\",
		"(", ")", "[", "]", "{", "}", "~", "|",
		"，", "。", "！", "？", "、", "：", "；", "『", "』", "「", "」",
		"（", "）", "【", "】", "《", "》", "—", "…", "·", "‧", "“", "”", "‘", "’"
	]
	for ch in strip_chars:
		out = out.replace(ch, "")
	var digit_map := {"0": "零", "1": "一", "2": "二", "3": "三", "4": "四", "5": "五", "6": "六", "7": "七", "8": "八", "9": "九"}
	for d in digit_map:
		out = out.replace(d, digit_map[d])
	var simp_map := {"号": "號", "缝": "縫", "门": "門", "闭": "閉", "驱": "驅", "转": "轉", "唤": "喚", "镜": "鏡", "钥": "鑰", "医": "醫"}
	for s in simp_map:
		out = out.replace(s, simp_map[s])
	return out

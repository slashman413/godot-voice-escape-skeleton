class_name RuleEngine
extends Node
## Declarative 'when' condition checker and Host-side 'effects' executor.


func check_conditions(conditions: Array) -> bool:
	for cond_var in conditions:
		if typeof(cond_var) != TYPE_DICTIONARY:
			continue
		var cond: Dictionary = cond_var
		if cond.has("has_flag") and not GameState.has_flag(str(cond["has_flag"])):
			return false
		if cond.has("not_flag") and GameState.has_flag(str(cond["not_flag"])):
			return false
		if cond.has("has_item") and not GameState.has_item(str(cond["has_item"])):
			return false
		if cond.has("not_item") and GameState.has_item(str(cond["not_item"])):
			return false
		if cond.has("role_is") and GameState.local_role != str(cond["role_is"]):
			return false
		if cond.has("sanity_below") and GameState.sanity >= float(cond["sanity_below"]):
			return false
		if cond.has("sanity_at_least") and GameState.sanity < float(cond["sanity_at_least"]):
			return false
		if cond.has("docs_at_least") and GameState.doc_count() < int(cond["docs_at_least"]):
			return false
	return true


func execute_effects_on_host(actor_peer_id: int, effects: Array) -> void:
	for eff_var in effects:
		if typeof(eff_var) != TYPE_DICTIONARY:
			continue
		var eff: Dictionary = eff_var
		match str(eff.get("action", "")):
			"set_flag":
				NetworkManager.broadcast_from_host({
					"cmd": "state_flag",
					"key": str(eff.get("key", "")),
					"value": eff.get("value", true),
				})
			"toggle_flag":
				var key := str(eff.get("key", ""))
				NetworkManager.broadcast_from_host({
					"cmd": "state_flag",
					"key": key,
					"value": not GameState.has_flag(key),
				})
			"give_item":
				var item_id := str(eff.get("item", ""))
				if not item_id.is_empty() and not GameState.inventory.has(item_id):
					var next_inv := GameState.inventory.duplicate()
					next_inv.append(item_id)
					NetworkManager.broadcast_from_host({"cmd": "state_inventory", "items": next_inv})
			"consume_item":
				var item_id := str(eff.get("item", ""))
				if GameState.inventory.has(item_id):
					var next_inv := GameState.inventory.duplicate()
					next_inv.erase(item_id)
					NetworkManager.broadcast_from_host({"cmd": "state_inventory", "items": next_inv})
			"modify_sanity":
				var next_sanity := clampf(GameState.sanity + float(eff.get("delta", 0.0)), 0.0, 100.0)
				NetworkManager.broadcast_from_host({"cmd": "state_sanity", "value": next_sanity})
			"play_sfx":
				NetworkManager.broadcast_from_host({"cmd": "state_sfx", "sfx": str(eff.get("sfx", "click"))})
			"trigger_scare":
				NetworkManager.broadcast_from_host({"cmd": "state_scare", "intensity": float(eff.get("intensity", 0.8))})
			"show_toast":
				NetworkManager.broadcast_from_host({
					"cmd": "state_toast",
					"message": str(eff.get("message", "")),
					"color": str(eff.get("color", "#f2e8cf")),
				})
			"collect_doc":
				var key := str(eff.get("key", ""))
				if not key.is_empty() and not GameState.has_flag(key):
					NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": key, "value": true})
					var delta := float(eff.get("sanity", 4.0))
					if delta != 0.0:
						NetworkManager.broadcast_from_host({"cmd": "state_sanity", "value": clampf(GameState.sanity + delta, 0.0, 100.0)})
					NetworkManager.broadcast_from_host({"cmd": "state_sfx", "sfx": "whisper"})
					var total := GameState.docs_total()
					if total > 0:
						NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": "收集文件 %d / %d（理智 +%d）" % [GameState.doc_count() + 1, total, int(delta)], "color": "#a7c4bc"})
			"jump_scare":
				var once_key := str(eff.get("once_flag", ""))
				if once_key.is_empty() or not GameState.has_flag(once_key):
					if not once_key.is_empty():
						NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": once_key, "value": true})
					var sdelta := float(eff.get("sanity", -5.0))
					if sdelta != 0.0:
						NetworkManager.broadcast_from_host({"cmd": "state_sanity", "value": clampf(GameState.sanity + sdelta, 0.0, 100.0)})
					NetworkManager.broadcast_from_host({"cmd": "state_jump_scare", "kind": str(eff.get("kind", "shadow")), "message": str(eff.get("message", ""))})
			"win_game":
				var hidden_when: Array = eff.get("hidden_when", [])
				var is_hidden := not hidden_when.is_empty() and check_conditions(hidden_when)
				var msg := str(eff.get("hidden_message", "")) if is_hidden else str(eff.get("message", "你們成功逃出了這場夢魘！"))
				var total_docs := GameState.docs_total()
				if total_docs > 0:
					msg += "\n\n（文件收集 %d / %d）" % [GameState.doc_count(), total_docs]
				NetworkManager.broadcast_from_host({
					"cmd": "state_outcome",
					"outcome": "won_hidden" if is_hidden else "won",
					"message": msg,
				})
			"log":
				NetworkManager.broadcast_from_host({
					"cmd": "state_log",
					"message": "[EVENT] (P%d) %s" % [actor_peer_id, str(eff.get("message", ""))],
				})

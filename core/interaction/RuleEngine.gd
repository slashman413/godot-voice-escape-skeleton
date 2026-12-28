class_name RuleEngine
extends Node
## Evaluates declarative 'when' conditions and executes 'effects' actions on the Host.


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
	return true


func execute_effects_on_host(actor_peer_id: int, effects: Array) -> void:
	for eff_var in effects:
		if typeof(eff_var) != TYPE_DICTIONARY:
			continue
		var eff: Dictionary = eff_var
		var action := str(eff.get("action", ""))
		match action:
			"set_flag":
				NetworkManager.broadcast_from_host({
					"cmd": "state_flag",
					"key": str(eff.get("key", "")),
					"value": eff.get("value", true),
				})
			"toggle_flag":
				var key := str(eff.get("key", ""))
				var next_val := not GameState.has_flag(key)
				NetworkManager.broadcast_from_host({
					"cmd": "state_flag",
					"key": key,
					"value": next_val,
				})
			"give_item":
				var item_id := str(eff.get("item", ""))
				if not item_id.is_empty() and not GameState.inventory.has(item_id):
					var next_inv := GameState.inventory.duplicate()
					next_inv.append(item_id)
					NetworkManager.broadcast_from_host({
						"cmd": "state_inventory",
						"items": next_inv,
					})
			"consume_item":
				var item_id := str(eff.get("item", ""))
				if GameState.inventory.has(item_id):
					var next_inv := GameState.inventory.duplicate()
					next_inv.erase(item_id)
					NetworkManager.broadcast_from_host({
						"cmd": "state_inventory",
						"items": next_inv,
					})
			"modify_sanity":
				var delta := float(eff.get("delta", 0.0))
				var next_sanity := clampf(GameState.sanity + delta, 0.0, 100.0)
				NetworkManager.broadcast_from_host({
					"cmd": "state_sanity",
					"value": next_sanity,
				})
			"play_sfx":
				NetworkManager.broadcast_from_host({
					"cmd": "state_sfx",
					"sfx": str(eff.get("sfx", "click")),
				})
			"trigger_scare":
				NetworkManager.broadcast_from_host({
					"cmd": "state_scare",
					"intensity": float(eff.get("intensity", 0.8)),
				})
			"show_toast":
				NetworkManager.broadcast_from_host({
					"cmd": "state_toast",
					"message": str(eff.get("message", "")),
					"color": str(eff.get("color", "#f2e8cf")),
				})
			"win_game":
				NetworkManager.broadcast_from_host({
					"cmd": "state_outcome",
					"outcome": "won",
					"message": str(eff.get("message", "你們成功逃出了這場夢魘！")),
				})
			"log":
				NetworkManager.broadcast_from_host({
					"cmd": "state_log",
					"message": "[EVENT] (Peer %d) %s" % [actor_peer_id, str(eff.get("message", ""))],
				})

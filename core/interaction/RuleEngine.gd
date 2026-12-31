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
		if cond.has("any_flag"):
			var any_ok := false
			for k in cond["any_flag"]:
				if GameState.has_flag(str(k)):
					any_ok = true
			if not any_ok:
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
					# Targeted at the actor only: a key-moment ghost face
					# belongs to that side's player; broadcasting would
					# show both players all six moments.
					NetworkManager.send_from_host_to_actor(actor_peer_id, {"cmd": "state_jump_scare", "kind": str(eff.get("kind", "shadow")), "message": str(eff.get("message", "")), "face_index": int(eff.get("face_index", 0))})
			"ghost_approach":
				# Ghost closes in: player has window_sec to chant a ward
				# spell (either role, solo included) or lose sanity.
				if not GameState.has_flag("ghost_approaching"):
					GameState.ghost_deadline_ms = Time.get_ticks_msec() + int(float(eff.get("window_sec", 25.0)) * 1000.0)
					GameState.ghost_penalty = float(eff.get("penalty", 8.0))
					NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": "ghost_approaching", "value": true})
					NetworkManager.broadcast_from_host({"cmd": "state_jump_scare", "kind": str(eff.get("kind", "walk")), "message": str(eff.get("message", "鬼魂正在逼近！唸退散咒自救！"))})
			"dispel_ghost":
				if GameState.has_flag("ghost_approaching"):
					NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": "ghost_approaching", "value": false})
					NetworkManager.broadcast_from_host({"cmd": "state_sanity", "value": clampf(GameState.sanity + float(eff.get("sanity", 6.0)), 0.0, 100.0)})
					NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": str(eff.get("message", "退散咒生效，逼近的氣息散去了。")), "color": "#80ed99"})
				else:
					NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": str(eff.get("idle_message", "退散咒在空氣中散開——現在沒有東西逼近。")), "color": "#a7c4bc"})
			"sequence_step":
				var group := str(eff.get("group", "seq"))
				var prog_key := "seq_" + group + "_progress"
				var prog := int(GameState.flags.get(prog_key, 0))
				var step := int(eff.get("step", 0))
				var total := int(eff.get("total", 3))
				if step == prog + 1:
					prog += 1
					NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": prog_key, "value": prog})
					if prog >= total:
						NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": str(eff.get("flag", group + "_done")), "value": true})
						NetworkManager.broadcast_from_host({"cmd": "state_sfx", "sfx": "unlock"})
						NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": str(eff.get("done_message", "順序對了，機關鬆動了。")), "color": "#80ed99"})
					else:
						var step_msg := str(eff.get("step_message", ""))
						if step_msg.is_empty():
							step_msg = "有反應……（%d/%d）" % [prog, total]
						elif step_msg.contains("%"):
							step_msg = step_msg % [prog, total]
						NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": step_msg, "color": "#ffd166"})
				else:
					NetworkManager.broadcast_from_host({"cmd": "state_flag", "key": prog_key, "value": 0})
					NetworkManager.broadcast_from_host({"cmd": "state_sfx", "sfx": "fail"})
					NetworkManager.broadcast_from_host({"cmd": "state_toast", "message": str(eff.get("reset_message", "順序錯了，機關重新鎖死。想想文件裡的順序。")), "color": "#ef476f"})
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

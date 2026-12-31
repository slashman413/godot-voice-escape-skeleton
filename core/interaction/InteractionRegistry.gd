class_name InteractionRegistry
extends RefCounted
## Maps hotspot 'type' strings to modular handlers + custom plugin registry.

static var _custom_handlers: Dictionary = {}


static func register_custom(type_name: String, handler: BaseInteraction) -> void:
	_custom_handlers[type_name] = handler


static func execute_hotspot(hotspot: Dictionary, pack: Dictionary, selected_item: String) -> void:
	var hs_type := str(hotspot.get("type", "inspect"))
	var conditions: Array = hotspot.get("when", [])

	if not conditions.is_empty() and not GameState.rule_engine.check_conditions(conditions):
		AudioManager.play_sfx("click")
		EventBus.toast_requested.emit(str(hotspot.get("locked_message", "目前還無法對這個物件進行操作。")), Color.html("#e9c46a"))
		return

	if _custom_handlers.has(hs_type):
		_custom_handlers[hs_type].execute(hotspot, pack, selected_item)
		return

	match hs_type:
		"inspect":
			AudioManager.play_sfx("click")
			var textures: Dictionary = pack.get("_textures", {})
			var tex: Texture2D = textures.get(str(hotspot.get("closeup_image", "")), null)
			EventBus.inspect_requested.emit(str(hotspot.get("inspect_title", hotspot.get("label", "線索"))), str(hotspot.get("clue_text", "")), tex)
			_dispatch_effects_if_any(hotspot.get("effects", []))

		"pickup":
			var item_id := str(hotspot.get("item_id", ""))
			if GameState.has_item(item_id):
				EventBus.toast_requested.emit("你已經拿過這件物品了。", Color.html("#adb5bd"))
				return
			var effects: Array = hotspot.get("effects", []).duplicate(true)
			effects.append({"action": "give_item", "item": item_id})
			effects.append({"action": "play_sfx", "sfx": "pickup"})
			effects.append({"action": "show_toast", "message": "獲得道具：%s" % str(hotspot.get("item_label", item_id)), "color": "#80ed99"})
			_dispatch_effects_if_any(effects)

		"use_item":
			var required_item := str(hotspot.get("required_item", ""))
			if not GameState.has_item(required_item):
				AudioManager.play_sfx("click")
				EventBus.toast_requested.emit(str(hotspot.get("missing_item_message", "需要特定道具才能使用這裡。")), Color.html("#f4a261"))
				return
			if selected_item.is_empty():
				AudioManager.play_sfx("click")
				EventBus.toast_requested.emit("先點下方道具欄，選中要用的道具再操作這裡。", Color.html("#e9c46a"))
				return
			if selected_item != required_item:
				EventBus.toast_requested.emit("這件道具在這裡沒有作用，換一件試試。", Color.html("#f4a261"))
				return
			var effects: Array = hotspot.get("effects", []).duplicate(true)
			if bool(hotspot.get("consume_item", true)):
				effects.push_front({"action": "consume_item", "item": required_item})
				EventBus.item_selection_cleared.emit()
			_dispatch_effects_if_any(effects)

		"toggle":
			AudioManager.play_sfx("click")
			_dispatch_effects_if_any(hotspot.get("effects", []))

		"keypad":
			AudioManager.play_sfx("click")
			EventBus.keypad_requested.emit(str(hotspot.get("id", "keypad")), hotspot)

		"view_switch":
			AudioManager.play_sfx("click")
			var target_view := str(hotspot.get("target_view", ""))
			if not target_view.is_empty():
				GameState.switch_local_view(target_view)
				_dispatch_effects_if_any(hotspot.get("effects", []))

		"sequence":
			AudioManager.play_sfx("click")
			_dispatch_effects_if_any([{
				"action": "sequence_step",
				"group": str(hotspot.get("sequence_group", "seq")),
				"step": int(hotspot.get("sequence_step", 0)),
				"total": int(hotspot.get("sequence_total", 3)),
				"flag": str(hotspot.get("sequence_flag", "")),
				"done_message": str(hotspot.get("done_message", "")),
				"reset_message": str(hotspot.get("reset_message", "")),
			}])

		"spell_gate":
			# A barrier only a spell opens: clicking explains (layered hint),
			# chanting the right spell sets its flag via on_complete.
			AudioManager.play_sfx("click")
			var gate_flag := str(hotspot.get("gate_flag", ""))
			if not gate_flag.is_empty() and GameState.has_flag(gate_flag):
				EventBus.toast_requested.emit(str(hotspot.get("open_message", "封印已開。")), Color.html("#80ed99"))
			else:
				EventBus.inspect_requested.emit(str(hotspot.get("inspect_title", hotspot.get("label", "封印"))), str(hotspot.get("clue_text", "")), null)
				_dispatch_effects_if_any(hotspot.get("effects", []))

		"silence_trigger":
			# Do not blast scare SFX right as mic opens (speaker bleed trips mic).
			EventBus.silence_challenge_started.emit(
				float(hotspot.get("duration_sec", 5.0)),
				float(hotspot.get("max_db", -28.0)),
				hotspot.get("on_success", []),
				hotspot.get("on_fail", [])
			)


static func _dispatch_effects_if_any(effects: Array) -> void:
	if not effects.is_empty():
		NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": effects})

class_name KeypadModal
extends PanelContainer

var _config: Dictionary = {}
var _title_label: Label
var _hint_label: Label
var _input_edit: LineEdit


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(400, 220)
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.modulate = Color.html("#f4d58d")
	vbox.add_child(_title_label)

	_hint_label = Label.new()
	vbox.add_child(_hint_label)

	_input_edit = LineEdit.new()
	_input_edit.placeholder_text = "輸入密碼..."
	_input_edit.text_submitted.connect(func(_t: String) -> void: _submit())
	vbox.add_child(_input_edit)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	var ok_btn := Button.new()
	ok_btn.text = "確認解鎖"
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(_submit)
	row.add_child(ok_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.pressed.connect(func() -> void: visible = false)
	row.add_child(cancel_btn)

	EventBus.keypad_requested.connect(_on_keypad_requested)


func _on_keypad_requested(_hotspot_id: String, config: Dictionary) -> void:
	_config = config
	_title_label.text = str(config.get("label", "密碼鎖"))
	_hint_label.text = str(config.get("hint", "請輸入隊友找到的密碼"))
	_input_edit.text = ""
	visible = true
	_input_edit.grab_focus()


func _submit() -> void:
	var entered := _input_edit.text.strip_edges()
	var expected := str(_config.get("code", ""))
	visible = false
	if entered == expected:
		NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": _config.get("on_success", [])})
	else:
		var fail_effects: Array = _config.get("on_fail", [
			{"action": "play_sfx", "sfx": "fail"},
			{"action": "show_toast", "message": "密碼錯誤！", "color": "#ff4d6d"},
		])
		NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": fail_effects})

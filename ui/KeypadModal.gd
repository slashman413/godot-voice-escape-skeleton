class_name KeypadModal
extends Control
## Full-rect dim + CenterContainer wrapper (fix: panel used to center on (0,0)).

var _config: Dictionary = {}
var _title_label: Label
var _hint_label: Label
var _input_edit: LineEdit
var _web_input: WebTextInput


func _ready() -> void:
	visible = false
	var vbox := _build_centered_panel(Vector2(400, 220))

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.modulate = Color.html("#f4d58d")
	vbox.add_child(_title_label)

	_hint_label = Label.new()
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_hint_label)

	_input_edit = LineEdit.new()
	_input_edit.placeholder_text = "輸入密碼..."
	_input_edit.custom_minimum_size.y = 54
	_input_edit.text_submitted.connect(func(_t: String) -> void: _submit())
	vbox.add_child(_input_edit)
	_web_input = WebTextInput.attach(_input_edit, "輸入密碼", true)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	var ok_btn := Button.new()
	ok_btn.text = "確認解鎖"
	ok_btn.custom_minimum_size.y = 52
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(_submit)
	row.add_child(ok_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.custom_minimum_size = Vector2(96, 52)
	cancel_btn.pressed.connect(func() -> void: visible = false)
	row.add_child(cancel_btn)

	add_to_group("font_scalable")
	get_tree().root.size_changed.connect(_fit_panel)
	_fit_panel()
	EventBus.keypad_requested.connect(_on_keypad_requested)


func _full_rect(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _build_centered_panel(min_size: Vector2) -> VBoxContainer:
	_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	_full_rect(dim)
	add_child(dim)
	var center := CenterContainer.new()
	_full_rect(center)
	add_child(center)
	var panel := PanelContainer.new()
	_panel = panel
	panel.custom_minimum_size = min_size
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	return vbox


func _on_keypad_requested(_hotspot_id: String, config: Dictionary) -> void:
	_config = config
	_title_label.text = str(config.get("label", "密碼鎖"))
	_hint_label.text = str(config.get("hint", "請輸入隊友找到的密碼"))
	_input_edit.text = ""
	visible = true
	if WebTextInput.is_touch_web():
		_web_input.open_overlay()
	else:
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

var _panel: PanelContainer
func _fit_panel() -> void:
	var vp := get_viewport().get_visible_rect().size
	if _panel != null:
		_panel.custom_minimum_size = Vector2(minf(440.0, vp.x - 24.0), 240)

func set_font_scale(s: float) -> void:
	_title_label.add_theme_font_size_override("font_size", int(round(24.0 * s)))

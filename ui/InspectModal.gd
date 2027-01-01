class_name InspectModal
extends Control
## Full-rect dim + CenterContainer wrapper with aged-parchment document styling,
## smooth pop-in tween (godot-animation), ESC close, and CC0 UI SFX.

var _title_label: Label
var _image_rect: TextureRect
const TouchScrollScript = preload("res://ui/TouchScrollContainer.gd")
var _body_scroll: TouchScrollContainer
var _body_label: RichTextLabel
var _close_btn: Button
var _panel: PanelContainer
var _pop_tween: Tween


func _ready() -> void:
	visible = false
	var vbox := _build_centered_panel(Vector2(600, 470))

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.modulate = Color.html("#f4d58d")
	vbox.add_child(_title_label)

	var sep := HSeparator.new()
	sep.modulate = Color(0.75, 0.60, 0.36, 0.55)
	vbox.add_child(sep)

	_image_rect = TextureRect.new()
	_image_rect.custom_minimum_size = Vector2(560, 270)
	_image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vbox.add_child(_image_rect)

	_body_scroll = TouchScrollScript.new()
	_body_scroll.custom_minimum_size = Vector2(560, 105)
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_body_scroll)

	_body_label = RichTextLabel.new()
	_body_label.fit_content = true
	_body_label.scroll_active = false
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_body_label.add_theme_font_size_override("normal_font_size", 20)
	_body_label.add_theme_constant_override("line_separation", 7)
	_body_label.add_theme_color_override("default_color", Color.html("#ede3ce"))
	_body_scroll.add_child(_body_label)

	_close_btn = Button.new()
	_close_btn.text = "關閉特寫（Esc）"
	_close_btn.custom_minimum_size.y = 52
	_close_btn.pressed.connect(_close)
	vbox.add_child(_close_btn)

	add_to_group("font_scalable")
	get_tree().root.size_changed.connect(_fit_panel)
	_fit_panel()
	EventBus.inspect_requested.connect(_on_inspect_requested)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	if not visible:
		return
	visible = false
	AudioManager.play_ui_sfx("ui_close", -15.0)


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
	dim.color = Color(0, 0, 0, 0.68)
	_full_rect(dim)
	add_child(dim)
	var center := CenterContainer.new()
	_full_rect(center)
	add_child(center)
	var panel := PanelContainer.new()
	_panel = panel
	panel.custom_minimum_size = min_size
	# Aged dark-sepia parchment card distinct from system HUD panels
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.105, 0.090, 0.074, 0.96)
	sb.border_color = Color(0.68, 0.54, 0.32, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(20)
	sb.shadow_color = Color(0, 0, 0, 0.65)
	sb.shadow_size = 14
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	return vbox


func _on_inspect_requested(title: String, clue_text: String, tex: Texture2D) -> void:
	_title_label.text = title
	_body_label.text = clue_text
	if _body_scroll != null:
		_body_scroll.scroll_vertical = 0
	_image_rect.texture = tex
	_image_rect.visible = tex != null
	visible = true
	AudioManager.play_ui_sfx("ui_open", -14.0)
	_play_pop_in()
	if _close_btn != null:
		_close_btn.grab_focus()


func _play_pop_in() -> void:
	if _panel == null:
		return
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = Vector2(0.93, 0.93)
	_panel.modulate.a = 0.0
	_pop_tween = create_tween().set_parallel(true)
	_pop_tween.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_panel, "modulate:a", 1.0, 0.16)


func _fit_panel() -> void:
	var vp := get_viewport().get_visible_rect().size
	if _panel != null:
		_panel.custom_minimum_size = Vector2(minf(640.0, vp.x - 24.0), minf(520.0, vp.y - 24.0))
	if _image_rect != null:
		_image_rect.custom_minimum_size = Vector2(minf(600.0, vp.x - 64.0), clampf(vp.y * 0.34, 150.0, 290.0))
	if _body_scroll != null:
		_body_scroll.custom_minimum_size = Vector2(minf(600.0, vp.x - 64.0), clampf(vp.y * 0.26, 110.0, 220.0))


func set_font_scale(s: float) -> void:
	_title_label.add_theme_font_size_override("font_size", int(round(26.0 * s)))
	_body_label.add_theme_font_size_override("normal_font_size", int(round(20.0 * s)))

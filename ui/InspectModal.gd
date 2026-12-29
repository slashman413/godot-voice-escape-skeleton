class_name InspectModal
extends Control
## Full-rect dim + CenterContainer wrapper (fix: panel used to center on (0,0)).

var _title_label: Label
var _image_rect: TextureRect
var _body_label: RichTextLabel


func _ready() -> void:
	visible = false
	var vbox := _build_centered_panel(Vector2(600, 470))

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.modulate = Color.html("#f4d58d")
	vbox.add_child(_title_label)

	_image_rect = TextureRect.new()
	_image_rect.custom_minimum_size = Vector2(560, 270)
	_image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vbox.add_child(_image_rect)

	_body_label = RichTextLabel.new()
	_body_label.custom_minimum_size = Vector2(560, 105)
	_body_label.add_theme_font_size_override("normal_font_size", 20)
	_body_label.add_theme_constant_override("line_separation", 7)
	_body_label.scroll_active = true
	vbox.add_child(_body_label)

	var close_btn := Button.new()
	close_btn.text = "關閉特寫"
	close_btn.custom_minimum_size.y = 52
	close_btn.pressed.connect(func() -> void: visible = false)
	vbox.add_child(close_btn)

	add_to_group("font_scalable")
	get_tree().root.size_changed.connect(_fit_panel)
	_fit_panel()
	EventBus.inspect_requested.connect(_on_inspect_requested)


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


func _on_inspect_requested(title: String, clue_text: String, tex: Texture2D) -> void:
	_title_label.text = title
	_body_label.text = clue_text
	_image_rect.texture = tex
	_image_rect.visible = tex != null
	visible = true

var _panel: PanelContainer
func _fit_panel() -> void:
	var vp := get_viewport().get_visible_rect().size
	if _panel != null:
		_panel.custom_minimum_size = Vector2(minf(640.0, vp.x - 24.0), minf(520.0, vp.y - 24.0))
	if _image_rect != null:
		_image_rect.custom_minimum_size = Vector2(minf(600.0, vp.x - 64.0), clampf(vp.y * 0.34, 150.0, 290.0))
	if _body_label != null:
		_body_label.custom_minimum_size = Vector2(minf(600.0, vp.x - 64.0), clampf(vp.y * 0.26, 110.0, 220.0))

func set_font_scale(s: float) -> void:
	_title_label.add_theme_font_size_override("font_size", int(round(26.0 * s)))
	_body_label.add_theme_font_size_override("normal_font_size", int(round(20.0 * s)))

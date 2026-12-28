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
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.modulate = Color.html("#f4d58d")
	vbox.add_child(_title_label)

	_image_rect = TextureRect.new()
	_image_rect.custom_minimum_size = Vector2(560, 270)
	_image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vbox.add_child(_image_rect)

	_body_label = RichTextLabel.new()
	_body_label.custom_minimum_size = Vector2(560, 105)
	_body_label.add_theme_font_size_override("normal_font_size", 17)
	vbox.add_child(_body_label)

	var close_btn := Button.new()
	close_btn.text = "關閉特寫"
	close_btn.pressed.connect(func() -> void: visible = false)
	vbox.add_child(close_btn)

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

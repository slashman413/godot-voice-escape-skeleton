class_name InspectModal
extends PanelContainer

var _title_label: Label
var _image_rect: TextureRect
var _body_label: RichTextLabel


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(600, 470)
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	add_child(vbox)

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


func _on_inspect_requested(title: String, clue_text: String, tex: Texture2D) -> void:
	_title_label.text = title
	_body_label.text = clue_text
	_image_rect.texture = tex
	_image_rect.visible = tex != null
	visible = true

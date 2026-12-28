class_name RoomView
extends Control
## Renders the active 2D photo room, flashlight dark-vignette shader, and normalized hotspots.

const FLASHLIGHT_SHADER: Shader = preload("res://shaders/flashlight_vignette.gdshader")

var selected_item: String = ""

var _photo_rect: TextureRect
var _hotspot_layer: Control
var _flashlight_rect: ColorRect
var _flashlight_mat: ShaderMaterial
var _scare_rect: ColorRect
var _room_title_label: Label


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS

	_photo_rect = TextureRect.new()
	_photo_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_photo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_photo_rect)

	_hotspot_layer = Control.new()
	_hotspot_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hotspot_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_hotspot_layer)

	_flashlight_rect = ColorRect.new()
	_flashlight_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flashlight_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flashlight_mat = ShaderMaterial.new()
	_flashlight_mat.shader = FLASHLIGHT_SHADER
	_flashlight_rect.material = _flashlight_mat
	add_child(_flashlight_rect)

	_scare_rect = ColorRect.new()
	_scare_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scare_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scare_rect.color = Color(0.85, 0.05, 0.08, 0.0)
	add_child(_scare_rect)

	_room_title_label = Label.new()
	_room_title_label.position = Vector2(16, 12)
	_room_title_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 0.92))
	add_child(_room_title_label)

	EventBus.pack_loaded.connect(func(_p: Dictionary) -> void: refresh_view())
	EventBus.room_view_changed.connect(func(_v: String) -> void: refresh_view())
	EventBus.state_flag_changed.connect(func(_k: StringName, _val: Variant) -> void: refresh_view())
	EventBus.sanity_changed.connect(_on_sanity_changed)
	EventBus.scare_triggered.connect(_on_scare_triggered)


func _process(_delta: float) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var local_mouse := get_local_mouse_position()
	var uv := Vector2(
		clampf(local_mouse.x / size.x, 0.0, 1.0),
		clampf(local_mouse.y / size.y, 0.0, 1.0)
	)
	_flashlight_mat.set_shader_parameter("light_pos", uv)
	_flashlight_mat.set_shader_parameter("aspect_ratio", size.x / size.y)


func refresh_view() -> void:
	for child in _hotspot_layer.get_children():
		child.queue_free()

	var pack := GameState.active_pack
	if pack.is_empty():
		return

	var views: Dictionary = pack.get("views", {})
	var view_id := GameState.current_view_id
	if not views.has(view_id):
		return

	var view: Dictionary = views[view_id]
	_room_title_label.text = "%s — %s" % [str(pack.get("title", "")), str(view.get("title", view_id))]

	# Choose base_image vs alt_image based on alt_flag
	var textures: Dictionary = pack.get("_textures", {})
	var img_key := str(view.get("base_image", ""))
	var alt_flag := str(view.get("alt_flag", ""))
	if not alt_flag.is_empty() and GameState.has_flag(alt_flag):
		var alt_img := str(view.get("alt_image", ""))
		if not alt_img.is_empty():
			img_key = alt_img

	_photo_rect.texture = textures.get(img_key, null)

	# Spawn normalized hotspots
	for hs_var in view.get("hotspots", []):
		if typeof(hs_var) != TYPE_DICTIONARY:
			continue
		var hs: Dictionary = hs_var
		var visible_if: Array = hs.get("visible_if", [])
		if not visible_if.is_empty() and not GameState.rule_engine.check_conditions(visible_if):
			continue
		_spawn_hotspot_button(hs, pack)


func _spawn_hotspot_button(hs: Dictionary, pack: Dictionary) -> void:
	var rect_arr: Array = hs.get("rect", [0.4, 0.4, 0.15, 0.15])
	if rect_arr.size() < 4:
		return

	var btn := Button.new()
	btn.text = str(hs.get("label", "調查"))
	btn.anchor_left = float(rect_arr[0])
	btn.anchor_top = float(rect_arr[1])
	btn.anchor_right = float(rect_arr[0]) + float(rect_arr[2])
	btn.anchor_bottom = float(rect_arr[1]) + float(rect_arr[3])
	btn.offset_left = 0
	btn.offset_top = 0
	btn.offset_right = 0
	btn.offset_bottom = 0
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color(0.08, 0.08, 0.10, 0.42)
	normal_style.border_color = Color(0.90, 0.80, 0.55, 0.65)
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(6)

	var hover_style := StyleBoxFlat.new()
	hover_style.bg_color = Color(0.22, 0.18, 0.12, 0.65)
	hover_style.border_color = Color(1.0, 0.88, 0.55, 0.95)
	hover_style.set_border_width_all(2)
	hover_style.set_corner_radius_all(6)

	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", hover_style)

	btn.pressed.connect(func() -> void:
		InteractionRegistry.execute_hotspot(hs, pack, selected_item)
	)
	_hotspot_layer.add_child(btn)


func _on_sanity_changed(new_sanity: float) -> void:
	var stress := clampf(1.0 - (new_sanity / 100.0), 0.0, 1.0)
	_flashlight_mat.set_shader_parameter("flicker_strength", 0.03 + stress * 0.25)
	_flashlight_mat.set_shader_parameter("darkness", 0.74 + stress * 0.18)


func _on_scare_triggered(intensity: float) -> void:
	_scare_rect.color = Color(0.85, 0.05, 0.08, clampf(intensity * 0.55, 0.15, 0.65))
	var tw := create_tween()
	tw.tween_property(_scare_rect, "color:a", 0.0, 0.65)

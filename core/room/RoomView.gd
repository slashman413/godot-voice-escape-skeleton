class_name RoomView
extends Control
## Full-screen 2D photorealistic room renderer with dynamic flashlight shader & diegetic hotspots.

const FLASHLIGHT_SHADER: Shader = preload("res://shaders/flashlight_vignette.gdshader")

var selected_item: String = ""

var _photo_rect: TextureRect
var _hotspot_layer: Control
var _flashlight_rect: ColorRect
var _flashlight_mat: ShaderMaterial
var _scare_rect: ColorRect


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
	var textures: Dictionary = pack.get("_textures", {})
	var img_key := str(view.get("base_image", ""))

	# Support single alt_flag or alt_conditions array
	var use_alt := false
	var alt_flag := str(view.get("alt_flag", ""))
	if not alt_flag.is_empty() and GameState.has_flag(alt_flag):
		use_alt = true
	var alt_conds: Array = view.get("alt_when", [])
	if not alt_conds.is_empty() and GameState.rule_engine.check_conditions(alt_conds):
		use_alt = true

	if use_alt:
		var alt_img := str(view.get("alt_image", ""))
		if not alt_img.is_empty():
			img_key = alt_img

	_photo_rect.texture = textures.get(img_key, null)

	for hs_var in view.get("hotspots", []):
		if typeof(hs_var) != TYPE_DICTIONARY:
			continue
		var hs: Dictionary = hs_var
		var visible_if: Array = hs.get("visible_if", [])
		if not visible_if.is_empty() and not GameState.rule_engine.check_conditions(visible_if):
			continue
		_spawn_diegetic_hotspot(hs, pack)


func _spawn_diegetic_hotspot(hs: Dictionary, pack: Dictionary) -> void:
	var rect_arr: Array = hs.get("rect", [0.4, 0.4, 0.15, 0.15])
	if rect_arr.size() < 4:
		return

	var btn := Button.new()
	btn.text = ""
	btn.tooltip_text = str(hs.get("label", "調查"))
	btn.anchor_left = float(rect_arr[0])
	btn.anchor_top = float(rect_arr[1])
	btn.anchor_right = float(rect_arr[0]) + float(rect_arr[2])
	btn.anchor_bottom = float(rect_arr[1]) + float(rect_arr[3])
	btn.offset_left = 0
	btn.offset_top = 0
	btn.offset_right = 0
	btn.offset_bottom = 0
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	# Subtle glowing outline at rest; crisp antique-gold label appears on hover
	var idle_style := StyleBoxFlat.new()
	idle_style.bg_color = Color(0.0, 0.0, 0.0, 0.03)
	idle_style.border_color = Color(0.95, 0.84, 0.58, 0.22)
	idle_style.set_border_width_all(1)
	idle_style.set_corner_radius_all(8)

	var hover_style := StyleBoxFlat.new()
	hover_style.bg_color = Color(0.08, 0.06, 0.04, 0.36)
	hover_style.border_color = Color(1.0, 0.86, 0.50, 0.92)
	hover_style.set_border_width_all(2)
	hover_style.set_corner_radius_all(8)

	btn.add_theme_stylebox_override("normal", idle_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", hover_style)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	# Floating centered label pill (faint at rest, bright on hover)
	var lbl := Label.new()
	lbl.text = str(hs.get("label", "調查"))
	lbl.set_anchors_preset(Control.PRESET_CENTER)
	lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lbl.grow_vertical = Control.GROW_DIRECTION_BOTH
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.modulate = Color(0.96, 0.90, 0.74, 0.62)

	var lbl_bg := StyleBoxFlat.new()
	lbl_bg.bg_color = Color(0.05, 0.04, 0.04, 0.72)
	lbl_bg.set_content_margin_all(6)
	lbl_bg.set_corner_radius_all(4)
	lbl.add_theme_stylebox_override("normal", lbl_bg)
	btn.add_child(lbl)

	btn.mouse_entered.connect(func() -> void: lbl.modulate = Color(1.0, 0.95, 0.78, 1.0))
	btn.mouse_exited.connect(func() -> void: lbl.modulate = Color(0.96, 0.90, 0.74, 0.62))
	btn.pressed.connect(func() -> void: InteractionRegistry.execute_hotspot(hs, pack, selected_item))

	_hotspot_layer.add_child(btn)


func _on_sanity_changed(new_sanity: float) -> void:
	var stress := clampf(1.0 - (new_sanity / 100.0), 0.0, 1.0)
	_flashlight_mat.set_shader_parameter("flicker_strength", 0.025 + stress * 0.26)
	_flashlight_mat.set_shader_parameter("darkness", 0.70 + stress * 0.22)


func _on_scare_triggered(intensity: float) -> void:
	_scare_rect.color = Color(0.85, 0.04, 0.08, clampf(intensity * 0.58, 0.18, 0.68))
	var tw := create_tween()
	tw.tween_property(_scare_rect, "color:a", 0.0, 0.7)

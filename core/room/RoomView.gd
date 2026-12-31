class_name RoomView
extends Control
## Full-screen 2D photorealistic room renderer with dynamic flashlight shader & diegetic hotspots.

const FLASHLIGHT_SHADER: Shader = preload("res://shaders/flashlight_vignette.gdshader")
const GLINT_SHADER: Shader = preload("res://shaders/hotspot_glint.gdshader")
## UV radius (in displayed-image space) where stealth hotspots catch flashlight glint.
@export var flashlight_reveal_radius: float = 0.28

var selected_item: String = ""
## Horror FX (lamp dips, image jitter) share the jump-scare menu toggle.
var horror_fx_enabled: bool = true

var _photo_rect: TextureRect
var _hotspot_layer: Control
var _flashlight_rect: ColorRect
var _flashlight_mat: ShaderMaterial
var _scare_rect: ColorRect
var _base_darkness: float = 0.80
var _stress: float = 0.0
var _next_dip_ms: int = 0
var _dip_until_ms: int = 0
var _next_jitter_ms: int = 0
var _jitter_until_ms: int = 0
var _pointer_pos: Vector2 = Vector2(0.5, 0.5)
var _pointer_last_msec: int = -100000
var _whisper_panel: PanelContainer
var _whisper_label: Label
var _whisper_tween: Tween
var _tracked_hotspots: Array[Dictionary] = []
var _zoom_layer: Control
var zoom_level: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _touches: Dictionary = {}
var _pinch_dist: float = 0.0
var _pinch_mid: Vector2 = Vector2.ZERO
var _drag_moved: float = 0.0
var _suppress_click_until: int = 0
var _font_scale: float = 1.0
var _shake_trauma: float = 0.0
var _last_hover_sfx_ms: int = -1000


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS

	# Letterbox: whole photo visible, black bars; hotspots map onto the
	# displayed image rect so they stay aligned at any aspect ratio.
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.01, 0.01, 0.015)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	_photo_rect = TextureRect.new()
	_photo_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_photo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Cold, dimmed grade so rooms never look like bright stock photos.
	_photo_rect.modulate = Color(0.80, 0.84, 0.94)
	_zoom_layer = Control.new()
	_zoom_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_zoom_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zoom_layer)
	_zoom_layer.add_child(_photo_rect)

	_hotspot_layer = Control.new()
	_hotspot_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	_zoom_layer.add_child(_hotspot_layer)
	resized.connect(_update_hotspot_layer_rect)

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

	_build_whisper_cue()
	_build_zoom_controls()
	add_to_group("font_scalable")

	EventBus.pack_loaded.connect(func(_p: Dictionary) -> void: refresh_view())
	EventBus.room_view_changed.connect(func(_v: String) -> void: refresh_view())
	EventBus.state_flag_changed.connect(func(_k: StringName, _val: Variant) -> void: refresh_view())
	EventBus.sanity_changed.connect(_on_sanity_changed)
	EventBus.scare_triggered.connect(_on_scare_triggered)


func _input(event: InputEvent) -> void:
	# Flashlight follows touch as well as mouse.
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			_drag_moved = 0.0
			if _touches.size() >= 2:
				var pts0: Array = _touches.values()
				_pinch_dist = (pts0[0] as Vector2).distance_to(pts0[1])
				_pinch_mid = ((pts0[0] as Vector2) + (pts0[1] as Vector2)) * 0.5
			_note_pointer(event.position)
		else:
			_touches.erase(event.index)
			_pinch_dist = 0.0
			if _drag_moved > 14.0:
				_suppress_click_until = Time.get_ticks_msec() + 350
	elif event is InputEventScreenDrag:
		_note_pointer(event.position)
		var prev: Vector2 = _touches.get(event.index, event.position)
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var dist: float = (pts[0] as Vector2).distance_to(pts[1])
			var mid: Vector2 = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
			if _pinch_dist > 0.0:
				set_zoom(zoom_level * dist / _pinch_dist, mid - global_position)
				_pan += mid - _pinch_mid
				_apply_zoom_transform()
			_pinch_dist = dist
			_pinch_mid = mid
			_drag_moved = 99.0
		elif zoom_level > 1.01:
			var delta_pos: Vector2 = event.position - prev
			_drag_moved += delta_pos.length()
			if _drag_moved > 10.0:
				_pan += delta_pos
				_apply_zoom_transform()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(zoom_level * 1.12, event.position - global_position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(zoom_level / 1.12, event.position - global_position)
	elif event is InputEventMouseMotion:
		_note_pointer(event.position)
		if zoom_level > 1.01 and (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
			_pan += event.relative
			_apply_zoom_transform()


## Scene zoom 1x-2.5x around a focal point (local coords); hotspots live
## inside the zoom layer so their rects/clicks follow the transform.
func set_zoom(z: float, focal: Vector2) -> void:
	var new_z := clampf(z, 1.0, 2.5)
	if is_equal_approx(new_z, zoom_level):
		return
	var center := size * 0.5
	var local := (focal - center - _pan) / zoom_level + center
	zoom_level = new_z
	_pan = focal - center - (local - center) * zoom_level
	if zoom_level <= 1.01:
		zoom_level = 1.0
		_pan = Vector2.ZERO
	_apply_zoom_transform()


func reset_zoom() -> void:
	zoom_level = 1.0
	_pan = Vector2.ZERO
	_apply_zoom_transform()


func _apply_zoom_transform() -> void:
	if _zoom_layer == null:
		return
	var max_pan := size * (zoom_level - 1.0) * 0.5
	_pan.x = clampf(_pan.x, -max_pan.x, max_pan.x)
	_pan.y = clampf(_pan.y, -max_pan.y, max_pan.y)
	_zoom_layer.pivot_offset = size * 0.5
	_zoom_layer.scale = Vector2(zoom_level, zoom_level)
	_zoom_layer.position = _pan


func _build_zoom_controls() -> void:
	var box := VBoxContainer.new()
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -64
	box.offset_right = -12
	box.offset_top = -84
	box.offset_bottom = 84
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	for spec in [["＋", 1.25], ["－", 0.8], ["1x", 0.0]]:
		var b := Button.new()
		b.text = str(spec[0])
		b.custom_minimum_size = Vector2(52, 52)
		var factor := float(spec[1])
		b.pressed.connect(func() -> void:
			if factor == 0.0:
				reset_zoom()
			else:
				set_zoom(zoom_level * factor, size * 0.5))
		box.add_child(b)


func set_font_scale(s: float) -> void:
	_font_scale = s
	if _whisper_label != null:
		_whisper_label.add_theme_font_size_override("font_size", int(round(19.0 * s)))


func _note_pointer(global_pos: Vector2) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var local := global_pos - global_position
	_pointer_pos = Vector2(clampf(local.x / size.x, 0.0, 1.0), clampf(local.y / size.y, 0.0, 1.0))
	_pointer_last_msec = Time.get_ticks_msec()


func _process(_delta: float) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var now := Time.get_ticks_msec()
	var pointer_fresh := now - _pointer_last_msec < 3000
	var uv := _pointer_pos if pointer_fresh else Vector2(0.5, 0.5)
	_flashlight_mat.set_shader_parameter("light_pos", uv)
	_flashlight_mat.set_shader_parameter("aspect_ratio", size.x / size.y)
	# Narrower cone that shrinks further as sanity falls.
	_flashlight_mat.set_shader_parameter("light_radius", 0.24 - _stress * 0.05)
	# No recent pointer (touch device / idle): lift the darkness so the
	# room is readable instead of near-black (hotspot glints stay visible).
	_flashlight_mat.set_shader_parameter("darkness", _base_darkness if pointer_fresh else _base_darkness * 0.55)
	_update_horror_fx(now)
	_update_glints(uv, pointer_fresh, _delta)


## Random lamp sputter (light cone collapses briefly) and rare image
## micro-jitter, both sparse so they unsettle instead of annoying.
func _update_horror_fx(now: int) -> void:
	if not horror_fx_enabled:
		_flashlight_mat.set_shader_parameter("dip_strength", 0.0)
		_photo_rect.position = Vector2.ZERO
		return
	if _next_dip_ms == 0:
		_next_dip_ms = now + int(randf_range(9000.0, 20000.0))
		_next_jitter_ms = now + int(randf_range(18000.0, 40000.0))
	if now >= _next_dip_ms:
		_dip_until_ms = now + int(randf_range(90.0, 220.0))
		_next_dip_ms = now + int(randf_range(9000.0, 22000.0) * (1.0 - _stress * 0.4))
	_flashlight_mat.set_shader_parameter("dip_strength",
		randf_range(0.55, 1.0) if now < _dip_until_ms else 0.0)
	if now >= _next_jitter_ms:
		_jitter_until_ms = now + 160
		_next_jitter_ms = now + int(randf_range(18000.0, 40000.0))
	var offset := Vector2(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5)) if now < _jitter_until_ms else Vector2.ZERO
	if _shake_trauma > 0.001:
		var s := _shake_trauma * _shake_trauma * 10.0
		offset += Vector2(randf_range(-s, s), randf_range(-s * 0.7, s * 0.7))
		_shake_trauma = maxf(0.0, _shake_trauma - 0.03)
	_photo_rect.position = offset


func _build_whisper_cue() -> void:
	_whisper_panel = PanelContainer.new()
	_whisper_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_whisper_panel.anchor_left = 0.05
	_whisper_panel.anchor_right = 0.95
	_whisper_panel.anchor_top = 0.87
	_whisper_panel.anchor_bottom = 0.94
	_whisper_panel.modulate.a = 0.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.02, 0.03, 0.52)
	bg.set_corner_radius_all(18)
	bg.set_content_margin_all(8)
	bg.content_margin_left = 18
	bg.content_margin_right = 18
	_whisper_panel.add_theme_stylebox_override("panel", bg)
	_whisper_label = Label.new()
	_whisper_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_whisper_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_whisper_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_whisper_label.add_theme_color_override("font_color", Color(0.92, 0.87, 0.76, 0.92))
	_whisper_label.add_theme_font_size_override("font_size", 19)
	_whisper_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_whisper_label.custom_minimum_size.x = 280
	_whisper_panel.add_child(_whisper_label)
	add_child(_whisper_panel)


func _show_whisper(text: String) -> void:
	if _whisper_panel == null or text.is_empty():
		return
	_whisper_label.text = text
	if _whisper_tween and _whisper_tween.is_valid():
		_whisper_tween.kill()
	_whisper_tween = create_tween()
	_whisper_tween.tween_property(_whisper_panel, "modulate:a", 1.0, 0.18)


func _hide_whisper() -> void:
	if _whisper_panel == null:
		return
	if _whisper_tween and _whisper_tween.is_valid():
		_whisper_tween.kill()
	_whisper_tween = create_tween()
	_whisper_tween.tween_property(_whisper_panel, "modulate:a", 0.0, 0.25)


func _update_glints(pointer_uv: Vector2, pointer_fresh: bool, delta: float) -> void:
	var r := _displayed_image_rect()
	if r.size.x <= 1.0 or r.size.y <= 1.0:
		return
	# Pointer UV is in full-control space; hotspots live in displayed-image space.
	var local := Vector2(
		(pointer_uv.x * size.x - r.position.x) / r.size.x,
		(pointer_uv.y * size.y - r.position.y) / r.size.y)
	var aspect := r.size.x / r.size.y
	for entry in _tracked_hotspots:
		var mat: ShaderMaterial = entry["glint_mat"]
		if mat == null:
			continue
		var center: Vector2 = entry["center_uv"]
		var diff := Vector2((center.x - local.x) * aspect, center.y - local.y)
		var target := 1.0 - smoothstep(flashlight_reveal_radius * 0.35, flashlight_reveal_radius, diff.length())
		if not pointer_fresh:
			target = maxf(target, 0.30)  # touch/idle: faint glints so players are not stuck
		if bool(entry["is_nav"]):
			target = maxf(target, 0.18)
		var cur := float(mat.get_shader_parameter("reveal_alpha") if mat.get_shader_parameter("reveal_alpha") != null else 0.0)
		mat.set_shader_parameter("reveal_alpha", lerpf(cur, target, clampf(delta * 9.0, 0.0, 1.0)))
		var hover_target := 1.0 if bool(entry["hovered"]) else 0.0
		var cur_hover := float(mat.get_shader_parameter("hover_boost") if mat.get_shader_parameter("hover_boost") != null else 0.0)
		mat.set_shader_parameter("hover_boost", lerpf(cur_hover, hover_target, clampf(delta * 12.0, 0.0, 1.0)))


func _displayed_image_rect() -> Rect2:
	if _photo_rect.texture == null or size.x <= 1.0 or size.y <= 1.0:
		return Rect2(Vector2.ZERO, size)
	var tex_size := _photo_rect.texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var scale := minf(size.x / tex_size.x, size.y / tex_size.y)
	var disp := tex_size * scale
	return Rect2((size - disp) * 0.5, disp)


func _update_hotspot_layer_rect() -> void:
	var r := _displayed_image_rect()
	_hotspot_layer.position = r.position
	_hotspot_layer.size = r.size


func refresh_view() -> void:
	for child in _hotspot_layer.get_children():
		child.queue_free()
	_tracked_hotspots.clear()
	_hide_whisper()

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
	_update_hotspot_layer_rect()
	call_deferred("_update_hotspot_layer_rect")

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
	btn.tooltip_text = ""
	btn.flat = true
	btn.anchor_left = float(rect_arr[0])
	btn.anchor_top = float(rect_arr[1])
	btn.anchor_right = float(rect_arr[0]) + float(rect_arr[2])
	btn.anchor_bottom = float(rect_arr[1]) + float(rect_arr[3])
	btn.offset_left = 0
	btn.offset_top = 0
	btn.offset_right = 0
	btn.offset_bottom = 0
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_style := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty_style)
	btn.add_theme_stylebox_override("hover", empty_style)
	btn.add_theme_stylebox_override("pressed", empty_style)
	btn.add_theme_stylebox_override("focus", empty_style)

	# Stealth glint dot at hotspot center; no border box, no floating label.
	var is_exit := str(hs.get("type", "")) == "view_switch"
	var glint := ColorRect.new()
	glint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glint.anchor_left = 0.5
	glint.anchor_top = 0.5
	glint.anchor_right = 0.5
	glint.anchor_bottom = 0.5
	glint.offset_left = -26
	glint.offset_top = -26
	glint.offset_right = 26
	glint.offset_bottom = 26
	var glint_mat := ShaderMaterial.new()
	glint_mat.shader = GLINT_SHADER
	glint_mat.set_shader_parameter("reveal_alpha", 0.18 if is_exit else 0.0)
	glint_mat.set_shader_parameter("hover_boost", 0.0)
	glint_mat.set_shader_parameter("phase_offset", randf() * 6.283)
	glint.material = glint_mat
	btn.add_child(glint)

	var entry := {
		"center_uv": Vector2(float(rect_arr[0]) + float(rect_arr[2]) * 0.5, float(rect_arr[1]) + float(rect_arr[3]) * 0.5),
		"glint_mat": glint_mat,
		"hovered": false,
		"is_nav": is_exit,
	}
	_tracked_hotspots.append(entry)
	var whisper_text := str(hs.get("hover_hint", hs.get("label", "調查")))
	btn.mouse_entered.connect(func() -> void:
		entry["hovered"] = true
		_show_whisper(whisper_text)
		var now_h := Time.get_ticks_msec()
		if now_h - _last_hover_sfx_ms > 180:
			_last_hover_sfx_ms = now_h
			AudioManager.play_ui_sfx("ui_hover", -22.0))
	btn.mouse_exited.connect(func() -> void:
		entry["hovered"] = false
		_hide_whisper())
	btn.pressed.connect(func() -> void:
		if Time.get_ticks_msec() < _suppress_click_until:
			return
		InteractionRegistry.execute_hotspot(hs, pack, selected_item))

	_hotspot_layer.add_child(btn)


func _on_sanity_changed(new_sanity: float) -> void:
	_stress = clampf(1.0 - (new_sanity / 100.0), 0.0, 1.0)
	_flashlight_mat.set_shader_parameter("flicker_strength", 0.06 + _stress * 0.30)
	_flashlight_mat.set_shader_parameter("grain_strength", 0.06 + _stress * 0.08)
	# Below 35 the edges start breathing dark red.
	_flashlight_mat.set_shader_parameter("pulse_strength",
		clampf((35.0 - new_sanity) / 35.0, 0.0, 1.0) if new_sanity > 0.0 else 0.0)
	_base_darkness = 0.80 + _stress * 0.14


func _on_scare_triggered(intensity: float) -> void:
	if horror_fx_enabled:
		_shake_trauma = minf(1.0, _shake_trauma + clampf(intensity, 0.35, 1.0))
	_scare_rect.color = Color(0.85, 0.04, 0.08, clampf(intensity * 0.58, 0.18, 0.68))
	var tw := create_tween()
	tw.tween_property(_scare_rect, "color:a", 0.0, 0.7)

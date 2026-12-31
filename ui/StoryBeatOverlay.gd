class_name StoryBeatOverlay
extends Control
## Non-destructive narrative overlay driven by optional `story` data in pack.json.
## Handles:
## 1. Atmospheric typewriter Prologue (role-aware: seer / chanter)
## 2. First-entry Room Whispers (auto-fading inner monologue when entering each of the 6 rooms)
## 3. Mid-game Story Beats / Plot Twists triggered by GameState flags
## 4. Literary Normal / Hidden True / Bad Ending Epilogue screen

var _curtain: ColorRect
var _card: PanelContainer
var _chapter_label: Label
var _body_label: RichTextLabel
var _continue_btn: Button

var _monologue_panel: PanelContainer
var _monologue_label: Label
var _monologue_tween: Tween

var _visited_views: Dictionary = {}
var _triggered_beats: Dictionary = {}
var _active_pages: Array[String] = []
var _page_index: int = 0
var _type_tween: Tween


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	add_to_group("font_scalable")
	get_tree().root.size_changed.connect(_fit_card)
	_fit_card()

	EventBus.pack_loaded.connect(_on_pack_loaded)
	EventBus.room_view_changed.connect(_on_room_view_changed)
	EventBus.state_flag_changed.connect(_on_state_flag_changed)
	EventBus.game_outcome_reached.connect(_on_game_outcome_reached)


func _build_ui() -> void:
	# Full-screen story curtain (for Prologue, Major Twists, Endings)
	_curtain = ColorRect.new()
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.color = Color(0.02, 0.02, 0.03, 0.97)
	_curtain.visible = false
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_curtain)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(680, 320)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.06, 0.95)
	style.border_color = Color(0.76, 0.62, 0.38, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(20)
	_card.add_theme_stylebox_override("panel", style)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	_card.add_child(vbox)

	_chapter_label = Label.new()
	_chapter_label.add_theme_color_override("font_color", Color(0.88, 0.72, 0.45, 1.0))
	_chapter_label.add_theme_font_size_override("font_size", 24)
	_chapter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_chapter_label)

	_body_label = RichTextLabel.new()
	_body_label.custom_minimum_size = Vector2(620, 180)
	_body_label.bbcode_enabled = true
	_body_label.fit_content = false
	_body_label.scroll_active = true
	_body_label.add_theme_color_override("default_color", Color(0.92, 0.90, 0.86, 0.96))
	_body_label.add_theme_font_size_override("normal_font_size", 21)
	_body_label.add_theme_constant_override("line_separation", 8)
	vbox.add_child(_body_label)

	_continue_btn = Button.new()
	_continue_btn.text = "繼續 →"
	_continue_btn.custom_minimum_size = Vector2(160, 54)
	_continue_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_continue_btn.pressed.connect(_advance_page)
	vbox.add_child(_continue_btn)

	# Non-blocking top-center / upper-third atmospheric inner monologue bar
	_monologue_panel = PanelContainer.new()
	_monologue_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_monologue_panel.anchor_left = 0.04
	_monologue_panel.anchor_right = 0.96
	_monologue_panel.anchor_top = 0.09
	_monologue_panel.anchor_bottom = 0.17
	_monologue_panel.offset_left = 0
	_monologue_panel.offset_right = 0
	_monologue_panel.offset_top = 0
	_monologue_panel.offset_bottom = 0
	_monologue_panel.modulate.a = 0.0

	var m_style := StyleBoxFlat.new()
	m_style.bg_color = Color(0.03, 0.02, 0.03, 0.68)
	m_style.border_color = Color(0.75, 0.65, 0.48, 0.25)
	m_style.set_border_width_all(1)
	m_style.set_corner_radius_all(6)
	m_style.set_content_margin_all(10)
	_monologue_panel.add_theme_stylebox_override("panel", m_style)

	_monologue_label = Label.new()
	_monologue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_monologue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_monologue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_monologue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_monologue_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_monologue_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_monologue_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80, 0.95))
	_monologue_label.add_theme_font_size_override("font_size", 19)
	_monologue_panel.add_child(_monologue_label)
	add_child(_monologue_panel)


func _on_pack_loaded(pack_data: Dictionary) -> void:
	_visited_views.clear()
	_triggered_beats.clear()
	var story: Dictionary = pack_data.get("story", {})
	if story.is_empty():
		return

	var prologue: Dictionary = story.get("prologue", {})
	if prologue.is_empty():
		return

	var title := str(prologue.get("title", pack_data.get("title", "序章")))
	var pages: Array[String] = []
	for line in prologue.get("shared_lines", []):
		pages.append(str(line))

	var role_lines: Dictionary = prologue.get("role_intro", {})
	var role_specific := str(role_lines.get(GameState.local_role, ""))
	if not role_specific.is_empty():
		pages.append(role_specific)

	if not pages.is_empty():
		show_story_sequence(title, pages)


func _on_room_view_changed(view_id: String) -> void:
	if _visited_views.has(view_id):
		return
	_visited_views[view_id] = true

	var story: Dictionary = GameState.active_pack.get("story", {})
	var whispers: Dictionary = story.get("room_whispers", {})
	var text := str(whispers.get(view_id, ""))
	if not text.is_empty():
		show_monologue(text, 6.0)


func _on_state_flag_changed(flag_key: StringName, value: Variant) -> void:
	if not bool(value):
		return
	var key := str(flag_key)
	if _triggered_beats.has(key):
		return

	var story: Dictionary = GameState.active_pack.get("story", {})
	var beats: Dictionary = story.get("flag_beats", {})
	if not beats.has(key):
		return

	_triggered_beats[key] = true
	var beat: Variant = beats[key]
	if typeof(beat) == TYPE_STRING:
		show_monologue(str(beat), 7.0)
	elif typeof(beat) == TYPE_DICTIONARY:
		var b_dict: Dictionary = beat
		var mode := str(b_dict.get("mode", "monologue"))
		if mode == "curtain":
			var pages: Array[String] = []
			for p in b_dict.get("lines", []):
				pages.append(str(p))
			show_story_sequence(str(b_dict.get("title", "真相浮現")), pages)
		else:
			show_monologue(str(b_dict.get("text", "")), 7.5)


func _on_game_outcome_reached(outcome: String, fallback_message: String) -> void:
	var story: Dictionary = GameState.active_pack.get("story", {})
	var endings: Dictionary = story.get("endings", {})
	if endings.has(outcome):
		var ed: Dictionary = endings[outcome]
		var pages: Array[String] = []
		for line in ed.get("lines", []):
			pages.append(str(line))
		if not pages.is_empty():
			show_story_sequence(str(ed.get("title", "結局")), pages)
			return
	if not fallback_message.is_empty():
		show_story_sequence("終章", [fallback_message])


func show_story_sequence(title: String, pages: Array[String]) -> void:
	_active_pages = pages
	_page_index = 0
	_chapter_label.text = title
	_curtain.visible = true
	_monologue_panel.modulate.a = 0.0
	_curtain.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_curtain, "modulate:a", 1.0, 0.35)
	_render_current_page()


func _render_current_page() -> void:
	if _page_index >= _active_pages.size():
		_close_curtain()
		return
	var txt := _active_pages[_page_index]
	_body_label.text = txt
	_body_label.visible_ratio = 0.0
	_continue_btn.text = "進入現場 →" if _page_index == _active_pages.size() - 1 else "下一段 →"

	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()
	_type_tween = create_tween()
	var duration := clampf(float(txt.length()) * 0.032, 0.9, 3.2)
	_type_tween.tween_property(_body_label, "visible_ratio", 1.0, duration)


func _advance_page() -> void:
	if _body_label.visible_ratio < 0.99:
		if _type_tween and _type_tween.is_valid():
			_type_tween.kill()
		_body_label.visible_ratio = 1.0
		return
	_page_index += 1
	_render_current_page()


func _close_curtain() -> void:
	var tw := create_tween()
	tw.tween_property(_curtain, "modulate:a", 0.0, 0.28)
	tw.tween_callback(func() -> void: _curtain.visible = false)


func show_monologue(text: String, hold_sec: float = 6.0) -> void:
	if text.is_empty() or _curtain.visible:
		return
	_monologue_label.text = text
	if _monologue_tween and _monologue_tween.is_valid():
		_monologue_tween.kill()
	_monologue_tween = create_tween()
	_monologue_tween.tween_property(_monologue_panel, "modulate:a", 1.0, 0.35)
	_monologue_tween.tween_interval(hold_sec)
	_monologue_tween.tween_property(_monologue_panel, "modulate:a", 0.0, 0.65)

func _fit_card() -> void:
	var vp := get_viewport().get_visible_rect().size
	if _card != null:
		_card.custom_minimum_size = Vector2(minf(700.0, vp.x - 24.0), 0)
	if _monologue_panel != null:
		_monologue_panel.anchor_top = 0.0
		_monologue_panel.anchor_bottom = 0.0
		var top := 272.0 if vp.x < 700.0 else vp.y * 0.09
		_monologue_panel.offset_top = top
		_monologue_panel.offset_bottom = top + 96.0
	if _monologue_label != null:
		_monologue_label.custom_minimum_size.x = vp.x * 0.78
	if _body_label != null:
		_body_label.custom_minimum_size = Vector2(minf(640.0, vp.x - 76.0), clampf(vp.y * 0.34, 140.0, 280.0))

func set_font_scale(s: float) -> void:
	_chapter_label.add_theme_font_size_override("font_size", int(round(24.0 * s)))
	_body_label.add_theme_font_size_override("normal_font_size", int(round(21.0 * s)))
	_monologue_label.add_theme_font_size_override("font_size", int(round(19.0 * s)))

extends Control
## Full-screen immersive dark horror UI shell.
## - Bundled CJK font (DroidSansFallbackFull.ttf) eliminates all Web tofu boxes.
## - Clean floating glassmorphic HUD keeps 100% of the screen focused on photorealistic rooms.
## - Pack switcher, ZIP importer, WebSocket room connect, and MockSTT live inside a sleek Menu Drawer.

const CJK_FONT: FontFile = preload("res://assets/fonts/DroidSansFallbackFull.ttf")
# DroidSansFallbackFull has no Latin/digit glyphs; Liberation Sans covers them.
const LATIN_FONT: FontFile = preload("res://assets/fonts/LiberationSans-Regular.ttf")
const RoomViewScript = preload("res://core/room/RoomView.gd")
const InspectModalScript = preload("res://ui/InspectModal.gd")
const KeypadModalScript = preload("res://ui/KeypadModal.gd")
const SilenceOverlayScript = preload("res://ui/SilenceChallengeOverlay.gd")
const ScareOverlayScript = preload("res://ui/ScareOverlay.gd")
const StoryBeatOverlayScript = preload("res://ui/StoryBeatOverlay.gd")
const WebTextInputScript = preload("res://ui/WebTextInput.gd")
const WalkieIconScript = preload("res://ui/WalkieIcon.gd")
const BagIconScript = preload("res://ui/BagIcon.gd")
const TouchScrollScript = preload("res://ui/TouchScrollContainer.gd")

var _mic_capture: MicCapture
var _walkie: WalkieTalkie
var _walkie_btn: Button
var _walkie_icon: WalkieIcon
var _walkie_status_lbl: Label
# Spell STT paused while the walkie-talkie records/plays, resumed
# after (own voice / partner playback must not trigger spells).
var _stt_paused_by_walkie: bool = false
var _stt_resume_after_walkie: bool = false
var _web_stt: WebSpeechSTTProvider
var _mock_stt: MockSTTProvider
var _spell_matcher: SpellMatcher

var _room_view: RoomView
var _title_label: Label
var _sanity_bar: ProgressBar
var _taboo_pill: Label
var _toast_panel: PanelContainer
var _toast_label: Label
var _role_btn: Button
var _voice_btn: Button
var _voice_active: bool = false
var _voice_status_lbl: Label
var _conn_pill: Label
var _mp_create_btn: Button
var _mp_join_btn: Button
var _mp_leave_btn: Button
var _mp_copy_btn: Button
var _mp_copy_code_btn: Button
var _room_input_cleaning: bool = false

var _inventory_box: VBoxContainer
var _inv_popup: PanelContainer
var _inv_scroll: TouchScrollContainer
var _bag_btn: Button
var _bag_icon: BagIcon
var _bag_label: Label
var _hud_left: PanelContainer
var _hud_details: VBoxContainer
var _hud_toggle_btn: Button
var _hud_chip_label: Label
var _hud_expanded: bool = true
var _hud_auto_collapsed: bool = false
var _right_h: BoxContainer
var _menu_btn: Button
var _outcome_card: PanelContainer
var _selected_item_label: Label
var _held_pill: PanelContainer

# Collapsible Menu / Multiplayer / Debug Drawer
var _menu_drawer: PanelContainer
var _pack_option: OptionButton
var _builtin_packs: Array[Dictionary] = []
var _relay_input: LineEdit
var _room_input: LineEdit
var _conn_status_label: Label
var _mock_input: LineEdit
var _quick_spell_box: HFlowContainer
var _hint_btn: Button
var _ghost_warn_label: Label
var _hint_level: int = 0
var _log_box: RichTextLabel
var _zip_dialog: FileDialog

var _outcome_panel: Control
var _outcome_title: Label
var _outcome_scroll: TouchScrollContainer
var _outcome_label: Label
var _toast_timer: Timer
var _sanity_value_label: Label
var _debug_check: CheckBox
var _last_pack_data: Dictionary = {}
var _last_builtin_index: int = -1
var _tutorial_shown: bool = false
var _scare_overlay: ScareOverlay
var _docs_label: Label
var _last_random_scare_ms: int = -100000
var _last_glimpse_ms: int = -100000
# Ghost faces are NOT random (Chang 2026-12-31): each side meets
# exactly three, at fixed key moments in the pack data (enter room 3,
# enter room 6, pick up the final key item), faces 1/2/3 in order.
# See docs/ghost-face-moments.md. Ambient walk/shadow/glimpse below
# are figure scares, never faces.
var _font_scale: float = 1.0
var _drawer_title: Label
const FONT_SCALES := [0.9, 1.0, 1.2, 1.45]
const FONT_LABELS := ["小", "中", "大", "特大"]


func _ready() -> void:
	_apply_responsive_scale()
	get_tree().root.size_changed.connect(_apply_responsive_scale)
	theme = _create_horror_theme()
	_setup_voice_pipeline()
	_build_immersive_ui()
	_apply_responsive_scale()
	_load_font_setting()
	var story_overlay := StoryBeatOverlayScript.new()
	add_child(story_overlay)
	_connect_events()
	_apply_font_scale(_font_scale)

	_builtin_packs = PackLoader.list_builtin_packs()
	for p in _builtin_packs:
		_pack_option.add_item(str(p["title"]))

	if not _builtin_packs.is_empty():
		_load_builtin_by_index(0)
	if not _tutorial_shown:
		_tutorial_shown = true
		_show_toast("目標：16 間房、16 份文件。見咒/唸咒各有 3 句咒語（開封、退散自救、終局），不必前後配合；鬼魂逼近時自己唸退散咒。微光處可調查，右上切換視角，卡住按「提示」。別說禁忌詞。", Color.html("#f4d58d"), 10.0)
	_apply_url_room_code()



## Mobile readability: shrink the content scale size to the actual window
## (capped at 1280x720 desktop) so 18px UI text stays >=16 physical px on
## phones instead of 1280-wide viewport being scaled down to ~390px (~5px text).
func _apply_responsive_scale() -> void:
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		win = get_window().size
	if win.x <= 0 or win.y <= 0:
		return
	var target := Vector2i(mini(win.x, 1280), mini(win.y, 720))
	# Keep at least a usable layout area on very small embeds.
	target.x = maxi(target.x, 360)
	target.y = maxi(target.y, 320)
	if get_window().content_scale_size != target:
		get_window().content_scale_size = target
	var vp := Vector2(target)
	# Expand aspect may widen/heighten beyond target; use visible rect if sane.
	var vis := get_viewport().get_visible_rect().size
	if vis.x > 50.0 and vis.y > 50.0:
		vp = vis
	var narrow := vp.x < 700.0
	if _toast_label != null:
		_toast_label.custom_minimum_size.x = minf(760.0, vp.x - 56.0)
	if _outcome_card != null:
		var ow := minf(620.0, vp.x - 32.0)
		var oh := minf(480.0, vp.y - 32.0)
		_outcome_card.custom_minimum_size = Vector2(ow, oh)
		_outcome_card.size = Vector2(ow, oh)
	if _outcome_scroll != null:
		_outcome_scroll.custom_minimum_size = Vector2(minf(572.0, vp.x - 76.0), maxf(96.0, minf(300.0, vp.y - 180.0)))
	if _outcome_label != null:
		_outcome_label.custom_minimum_size.x = minf(556.0, vp.x - 92.0)
	if _menu_drawer != null:
		_menu_drawer.custom_minimum_size = Vector2(minf(680.0, vp.x - 24.0), minf(560.0, vp.y - 24.0))
	if _right_h != null:
		_right_h.vertical = narrow
	var compact := vp.x < 1100.0
	if _menu_btn != null:
		_menu_btn.text = "選單" if compact else "選單 / 連線 / 換場景"
	if _voice_btn != null and not _voice_active:
		_voice_btn.text = "語音唸咒" if compact else "開啟語音唸咒"
	if _role_btn != null:
		var rl := "見咒者" if GameState.local_role == "seer" else "唸咒者"
		_role_btn.text = rl if compact else "視角：%s" % rl
	if _hud_left != null:
		if narrow and not _hud_auto_collapsed:
			_hud_auto_collapsed = true
			_set_hud_expanded(false, false)
	if _inv_scroll != null:
		_inv_scroll.custom_minimum_size.x = minf(280.0, vp.x - 48.0)
		_update_inv_scroll_height()
	if _inv_popup != null:
		_inv_popup.custom_minimum_size.x = minf(300.0, vp.x - 36.0)

func _create_horror_theme() -> Theme:
	var t := Theme.new()
	var ui_font := CJK_FONT.duplicate() as FontFile
	ui_font.fallbacks = [LATIN_FONT]
	t.default_font = ui_font
	t.default_font_size = int(round(18.0 * _font_scale))

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.055, 0.050, 0.062, 0.90)
	panel_sb.border_color = Color(0.55, 0.44, 0.28, 0.55)
	panel_sb.set_border_width_all(1)
	panel_sb.set_corner_radius_all(10)
	panel_sb.set_content_margin_all(14)
	panel_sb.shadow_color = Color(0, 0, 0, 0.55)
	panel_sb.shadow_size = 10
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	var btn_norm := StyleBoxFlat.new()
	btn_norm.bg_color = Color(0.11, 0.10, 0.12, 0.86)
	btn_norm.border_color = Color(0.65, 0.54, 0.36, 0.50)
	btn_norm.set_border_width_all(1)
	btn_norm.set_corner_radius_all(7)
	btn_norm.content_margin_left = 16
	btn_norm.content_margin_right = 16
	btn_norm.content_margin_top = 13
	btn_norm.content_margin_bottom = 13

	var btn_hover := btn_norm.duplicate()
	btn_hover.bg_color = Color(0.20, 0.15, 0.13, 0.94)
	btn_hover.border_color = Color(0.96, 0.80, 0.48, 0.95)

	var btn_pressed := btn_norm.duplicate()
	btn_pressed.bg_color = Color(0.08, 0.06, 0.07, 0.96)
	btn_pressed.border_color = Color(0.96, 0.80, 0.48, 1.0)
	var btn_disabled := btn_norm.duplicate()
	btn_disabled.bg_color = Color(0.07, 0.07, 0.08, 0.55)
	btn_disabled.border_color = Color(0.40, 0.35, 0.28, 0.25)
	var btn_focus := btn_hover.duplicate()
	btn_focus.set_border_width_all(2)
	t.set_stylebox("normal", "Button", btn_norm)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", btn_focus)
	t.set_color("font_color", "Button", Color.html("#f2e8cf"))
	t.set_color("font_hover_color", "Button", Color.html("#fff8e8"))
	t.set_color("font_disabled_color", "Button", Color(0.65, 0.62, 0.58, 0.5))

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.08, 0.06, 0.07, 0.9)
	bar_bg.set_corner_radius_all(5)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.72, 0.16, 0.22, 0.95)
	bar_fill.set_corner_radius_all(5)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)

	var edit_sb := StyleBoxFlat.new()
	edit_sb.bg_color = Color(0.07, 0.07, 0.09, 0.92)
	edit_sb.border_color = Color(0.45, 0.38, 0.28, 0.6)
	edit_sb.set_border_width_all(1)
	edit_sb.set_corner_radius_all(6)
	edit_sb.set_content_margin_all(12)
	t.set_stylebox("normal", "LineEdit", edit_sb)

	return t


func _setup_voice_pipeline() -> void:
	_mic_capture = MicCapture.new()
	add_child(_mic_capture)
	_web_stt = WebSpeechSTTProvider.new()
	add_child(_web_stt)
	_mock_stt = MockSTTProvider.new()
	add_child(_mock_stt)
	_spell_matcher = SpellMatcher.new()
	add_child(_spell_matcher)
	_walkie = WalkieTalkie.new()
	add_child(_walkie)
	_walkie.busy_changed.connect(_on_walkie_busy_changed)
	_walkie.state_changed.connect(func(_st: String) -> void: _refresh_walkie_button())

	_web_stt.transcript_ready.connect(func(t: String, f: bool) -> void: _spell_matcher.process_transcript(t, f))
	_mock_stt.transcript_ready.connect(func(t: String, f: bool) -> void: _spell_matcher.process_transcript(t, f, "manual"))


func _connect_events() -> void:
	EventBus.connection_status_changed.connect(func(t: String) -> void:
		_conn_status_label.text = t
		if _conn_pill != null:
			_conn_pill.text = t
		_refresh_mp_buttons()
		_refresh_walkie_button())
	EventBus.peer_connected.connect(func(_id: int) -> void: _refresh_walkie_button())
	EventBus.peer_disconnected.connect(func(_id: int) -> void: _refresh_walkie_button())
	EventBus.voice_engine_status_changed.connect(func(t: String) -> void: _voice_status_lbl.text = t)
	EventBus.voice_engine_stopped.connect(func(_r: String) -> void: _reset_voice_button())
	EventBus.item_selection_cleared.connect(func() -> void:
		_room_view.selected_item = ""
		_selected_item_label.text = "手持：無"
	)
	EventBus.pack_loaded.connect(_on_pack_loaded)
	EventBus.room_view_changed.connect(func(_v: String) -> void:
		_update_room_header()
		_maybe_random_scare()
	)
	EventBus.role_changed.connect(_on_role_changed)
	EventBus.sanity_changed.connect(func(v: float) -> void:
		_sanity_bar.value = v
		var warn_pfx := "[!] " if v < 35.0 else ""
		_sanity_value_label.text = "%s%d / 100" % [warn_pfx, int(round(v))]
		_update_hud_chip()
		var fill_sb := StyleBoxFlat.new()
		fill_sb.set_corner_radius_all(5)
		if v >= 60.0:
			fill_sb.bg_color = Color.html("#4ea898")
		elif v >= 35.0:
			fill_sb.bg_color = Color.html("#e09f3e")
		else:
			fill_sb.bg_color = Color.html("#c1292e")
		_sanity_bar.add_theme_stylebox_override("fill", fill_sb)
	)
	EventBus.inventory_changed.connect(_rebuild_inventory)
	EventBus.state_flag_changed.connect(func(_k: StringName, _v: Variant) -> void:
		_update_docs_label()
		_update_hud_chip()
		if _ghost_warn_label != null:
			_ghost_warn_label.visible = GameState.has_flag("ghost_approaching"))
	EventBus.toast_requested.connect(_show_toast)
	EventBus.game_outcome_reached.connect(_show_outcome)
	EventBus.game_log_appended.connect(func(m: String) -> void: _log_box.append_text(m + "\n"))
	EventBus.local_transcript_received.connect(func(t: String, f: bool) -> void:
		if f:
			_log_box.append_text("[語音] %s\n" % t)
	)


func _maybe_random_scare() -> void:
	if GameState.outcome != "playing":
		return
	var now := Time.get_ticks_msec()
	# Ambient glimpse: below 70 sanity a faint figure may already be in
	# the room when you enter. Local visual only, no sanity cost.
	if GameState.sanity < 70.0 and now - _last_glimpse_ms >= 45000 and randf() < 0.16:
		_last_glimpse_ms = now
		EventBus.jump_scare_requested.emit("glimpse", "", 0)
	# Real scare below 55 sanity, 60s cooldown.
	if GameState.sanity >= 55.0:
		return
	if now - _last_random_scare_ms < 60000:
		return
	if randf() < 0.22:
		_last_random_scare_ms = now
		var kind := "walk" if randf() < 0.6 else "shadow"
		NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": [{"action": "jump_scare", "kind": kind, "sanity": -3, "message": "有什麼東西從你面前走過去了……"}]})


func _load_builtin_by_index(idx: int) -> void:
	if idx < 0 or idx >= _builtin_packs.size():
		return
	var pack := PackLoader.load_builtin_pack(str(_builtin_packs[idx]["id"]))
	if not pack.is_empty():
		_last_pack_data = pack
		_last_builtin_index = idx
		_outcome_panel.visible = false
		GameState.apply_loaded_pack(pack, true)


func _replay_current_pack() -> void:
	_outcome_panel.visible = false
	if _last_builtin_index >= 0:
		_load_builtin_by_index(_last_builtin_index)
	elif not _last_pack_data.is_empty():
		# External zip pack: reload the same pack, not a builtin one.
		GameState.apply_loaded_pack(_last_pack_data, false)


func _on_zip_selected(zip_path: String) -> void:
	var pack := PackLoader.load_pack_from_zip(zip_path)
	if pack.is_empty():
		_show_toast("匯入失敗：請確認 ZIP 內含有效的 pack.json", Color.html("#ff4d6d"))
		return
	_last_pack_data = pack
	_last_builtin_index = -1
	_outcome_panel.visible = false
	_menu_drawer.visible = false
	GameState.apply_loaded_pack(pack, false)
	_show_toast("已載入外部場景包：%s" % str(pack.get("title", "")), Color.html("#80ed99"))


func _on_pack_loaded(pack: Dictionary) -> void:
	_hint_level = 0
	if _ghost_warn_label != null:
		_ghost_warn_label.visible = false
	_spell_matcher.configure_from_pack(pack)
	_room_view.selected_item = ""
	_selected_item_label.text = "手持：無"
	_rebuild_inventory(GameState.inventory)
	# Clear any toast left over from the previous pack.
	if _toast_timer != null:
		_toast_timer.stop()
	_toast_panel.visible = false
	_show_toast("已載入場景包：%s" % str(pack.get("title", "")), Color.html("#80ed99"), 2.5)
	_update_room_header()
	_update_docs_label()
	var intro := str(pack.get("intro", ""))
	if not intro.is_empty() and pack.get("story", {}).is_empty():
		EventBus.inspect_requested.emit(str(pack.get("intro_title", pack.get("title", ""))), intro, null)

	var taboo_words: PackedStringArray = PackedStringArray()
	for t in pack.get("taboos", []):
		for w in t.get("words", []):
			taboo_words.append(str(w))
	_taboo_pill.text = "禁忌詞：%s" % ("、".join(taboo_words) if not taboo_words.is_empty() else "無")

	for c in _quick_spell_box.get_children():
		c.queue_free()
	_quick_spell_box.visible = _debug_check != null and _debug_check.button_pressed
	for sp_var in pack.get("spells", []):
		var sp: Dictionary = sp_var
		var btn := Button.new()
		btn.text = "模擬唸咒：%s" % str(sp.get("display_text", sp.get("id", "")))
		var phrase := str(sp.get("display_text", ""))
		btn.pressed.connect(func() -> void: _mock_stt.simulate_speech(phrase))
		_quick_spell_box.add_child(btn)


func _update_docs_label() -> void:
	if _docs_label == null:
		return
	var total := GameState.docs_total()
	_docs_label.text = "文件 %d/%d" % [GameState.doc_count(), total] if total > 0 else ""


func _update_room_header() -> void:
	var pack := GameState.active_pack
	if pack.is_empty():
		return
	var views: Dictionary = pack.get("views", {})
	var v_title := str(views.get(GameState.current_view_id, {}).get("title", ""))
	if _hud_expanded:
		_title_label.text = "%s  ｜  %s" % [str(pack.get("title", "")), v_title]
	else:
		_title_label.text = v_title if not v_title.is_empty() else str(pack.get("title", ""))


func _on_role_changed(role_id: String) -> void:
	var label_zh := "見咒者" if role_id == "seer" else "唸咒者"
	_role_btn.text = label_zh if get_viewport().get_visible_rect().size.x < 1100.0 else "視角：%s" % label_zh


func _set_hud_expanded(expanded: bool, with_sfx: bool = true) -> void:
	_hud_expanded = expanded
	if _hud_details != null:
		_hud_details.visible = expanded
	if _hud_chip_label != null:
		_hud_chip_label.visible = not expanded
	if _hud_toggle_btn != null:
		_hud_toggle_btn.text = "收起" if expanded else "展開"
	_update_room_header()
	if with_sfx:
		AudioManager.play_ui_sfx("ui_open" if expanded else "ui_close", -16.0)


func _update_hud_chip() -> void:
	if _hud_chip_label == null:
		return
	var san_i := int(round(GameState.sanity))
	var warn := "[!] " if san_i < 35 else ""
	var total := GameState.docs_total()
	if total > 0:
		_hud_chip_label.text = "%s理智 %d  ｜  文件 %d/%d" % [warn, san_i, GameState.doc_count(), total]
	else:
		_hud_chip_label.text = "%s理智 %d" % [warn, san_i]


func _update_inv_scroll_height() -> void:
	if _inv_scroll == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var max_h := maxf(112.0, vp.y * 0.40) if vp.y > 100.0 else 220.0
	var count := maxi(1, GameState.inventory.size())
	var desired := float(mini(count, 5)) * 56.0
	_inv_scroll.custom_minimum_size.y = minf(desired, max_h)


func _set_bag_open(open: bool, with_sfx: bool = true) -> void:
	if open:
		_update_inv_scroll_height()
	if _inv_popup != null:
		_inv_popup.visible = open
	if _bag_icon != null:
		_bag_icon.is_open = open
	if with_sfx:
		AudioManager.play_ui_sfx("ui_open" if open else "ui_close", -15.0)


func _rebuild_inventory(items: Array) -> void:
	if _bag_icon != null:
		_bag_icon.has_items = not items.is_empty()
	if _bag_label != null:
		_bag_label.text = "包包(%d)" % items.size() if not items.is_empty() else "包包"
	if _held_pill != null:
		_held_pill.visible = not _room_view.selected_item.is_empty() and items.has(_room_view.selected_item)
	for c in _inventory_box.get_children():
		_inventory_box.remove_child(c)
		c.free()
	_update_inv_scroll_height()
	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "尚未拾取道具"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.modulate = Color(0.75, 0.72, 0.68, 0.75)
		_inventory_box.add_child(empty_lbl)
		return
	for item_var in items:
		var item_id := str(item_var)
		var btn := Button.new()
		btn.custom_minimum_size.y = 48
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.text = "● %s" % item_id
		if item_id == _room_view.selected_item:
			btn.modulate = Color(1.0, 0.85, 0.45)
		btn.pressed.connect(func() -> void:
			if _inv_scroll != null and _inv_scroll.was_just_dragged():
				return
			_room_view.selected_item = item_id
			_selected_item_label.text = "手持：%s" % item_id
			if _held_pill != null:
				_held_pill.visible = true
			AudioManager.play_ui_sfx("ui_click", -14.0)
			_set_bag_open(false, false)
			_rebuild_inventory(GameState.inventory)
		)
		_inventory_box.add_child(btn)


func _show_toast(msg: String, color: Color, duration_sec: float = 4.5) -> void:
	_toast_label.text = msg
	_toast_label.modulate = color
	_toast_panel.visible = not msg.is_empty()
	if _toast_timer != null:
		_toast_timer.stop()
		if not msg.is_empty():
			_toast_timer.start(duration_sec)


func _show_outcome(outcome_type: String, msg: String) -> void:
	var head := "【脫逃成功】"
	var col := Color.html("#80ed99")
	if outcome_type == "won_hidden":
		head = "【隱藏結局】"
		col = Color.html("#f4d58d")
	elif outcome_type != "won":
		head = "【挑戰失敗】"
		col = Color.html("#ff4d6d")
	if _outcome_title != null:
		_outcome_title.text = head
		_outcome_title.modulate = col
	_outcome_label.text = msg
	if _outcome_scroll != null:
		_outcome_scroll.scroll_vertical = 0
	_apply_responsive_scale()
	_outcome_panel.visible = true


func _reset_voice_button() -> void:
	_voice_active = false
	_voice_btn.text = "開啟語音唸咒"
	_voice_btn.modulate = Color(1, 1, 1)


func _on_toggle_voice() -> void:
	if _walkie != null and _walkie.is_busy() and not _voice_active:
		_show_toast("對講機使用中，語音訊息結束後再開唸咒辨識", Color.html("#ffd166"))
		return
	if not _voice_active:
		var started := _web_stt.start_listening(str(GameState.active_pack.get("lang", "zh-TW")))
		if not started:
			_reset_voice_button()
			return
		_voice_active = true
		_voice_btn.text = "● 停止語音監聽"
		_voice_btn.modulate = Color(1.0, 0.55, 0.55)
	else:
		# Turning STT off while the walkie has it paused: cancel the
		# pending auto-resume too.
		_stt_resume_after_walkie = false
		_stt_paused_by_walkie = false
		_reset_voice_button()
		_web_stt.stop_listening()
		_voice_status_lbl.text = "語音狀態：已停止"


## Pause spell recognition while recording/playing a voice message;
## resume it afterwards if it was on. Without this, talking to your
## partner (or their voice from your speakers) could cast spells or
## hit taboo words.
func _on_walkie_busy_changed(busy: bool) -> void:
	if busy:
		if _voice_active and not _stt_paused_by_walkie:
			_stt_paused_by_walkie = true
			_stt_resume_after_walkie = true
			_web_stt.stop_listening()
			_voice_status_lbl.text = "語音狀態：對講機使用中，唸咒辨識暫停"
	elif _stt_paused_by_walkie:
		_stt_paused_by_walkie = false
		if _stt_resume_after_walkie and _voice_active:
			_stt_resume_after_walkie = false
			if not _web_stt.start_listening(str(GameState.active_pack.get("lang", "zh-TW"))):
				_reset_voice_button()
	_refresh_walkie_button()


func _refresh_walkie_button() -> void:
	if _walkie_btn == null or _walkie == null:
		return
	var in_room := NetworkManager.is_session_active()
	_walkie_btn.visible = in_room
	if not in_room:
		return
	var partner_here := NetworkManager.is_online() and NetworkManager.connected_peers.size() >= 2
	_walkie_btn.disabled = not partner_here and not _walkie.is_busy()
	# Big icon button; only a small status line under the icon.
	var icon_state := "idle"
	var status := "按住說話 ≤10秒"
	var border := Color.html("#f4d58d")
	match _walkie.state:
		"requesting":
			icon_state = "requesting"
			status = "開啟麥克風…"
			border = Color.html("#ffc857")
		"recording":
			icon_state = "recording"
			status = "● %.0f秒 放開送出" % ceilf(_walkie.record_elapsed_sec())
			border = Color.html("#ff4d5e")
		"sending":
			icon_state = "sending"
			status = "送出中…"
			border = Color.html("#ffc857")
		"playing":
			icon_state = "playing"
			status = ">> 隊友播放中"
			border = Color.html("#7be495")
		_:
			if not partner_here:
				icon_state = "waiting"
				status = "等隊友加入"
				border = Color(0.55, 0.55, 0.58, 0.7)
	if _walkie_icon != null:
		_walkie_icon.state = icon_state
	if _walkie_status_lbl != null:
		_walkie_status_lbl.text = status
		_walkie_status_lbl.modulate = border
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.82)
	if icon_state == "recording":
		sb.bg_color = Color(0.22, 0.05, 0.07, 0.88)
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(30)
	_walkie_btn.add_theme_stylebox_override("normal", sb)
	_walkie_btn.add_theme_stylebox_override("hover", sb)
	_walkie_btn.add_theme_stylebox_override("pressed", sb)
	_walkie_btn.add_theme_stylebox_override("disabled", sb)
	_walkie_btn.add_theme_stylebox_override("focus", sb)


func _process(_delta: float) -> void:
	# Recording countdown on the button (1s granularity is enough).
	if _walkie != null and _walkie.state == "recording":
		_refresh_walkie_button()


## Finger/mouse sliding off the button must still end the recording.
func _input(event: InputEvent) -> void:
	if _walkie == null or _walkie.state not in ["requesting", "recording"]:
		return
	var released := false
	if event is InputEventMouseButton:
		released = not event.pressed
	elif event is InputEventScreenTouch:
		released = not event.pressed
	if released:
		_walkie.stop_recording(true)


func _build_immersive_ui() -> void:
	# 1. Full-screen 2D Photorealistic Room Stage (100% viewport!)
	_room_view = RoomViewScript.new()
	_room_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_room_view)

	# 2. Floating Top HUD Strip (translucent, minimal)
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 18)
	top_margin.add_theme_constant_override("margin_right", 12)
	top_margin.add_theme_constant_override("margin_top", 10)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_margin)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 12)
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(top_hbox)

	# Top-Left: Collapsible Info Card (Title + Sanity + Status)
	var hud_left := PanelContainer.new()
	_hud_left = hud_left
	hud_left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_hbox.add_child(hud_left)
	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 6)
	hud_left.add_child(left_v)

	var header_h := HBoxContainer.new()
	header_h.add_theme_constant_override("separation", 10)
	left_v.add_child(header_h)

	var header_text_v := VBoxContainer.new()
	header_text_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_text_v.custom_minimum_size.x = 180
	header_text_v.add_theme_constant_override("separation", 2)
	header_h.add_child(header_text_v)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.modulate = Color.html("#f4d58d")
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_text_v.add_child(_title_label)

	_hud_chip_label = Label.new()
	_hud_chip_label.text = "理智 100"
	_hud_chip_label.add_theme_font_size_override("font_size", 15)
	_hud_chip_label.modulate = Color.html("#a7c4bc")
	_hud_chip_label.visible = false
	header_text_v.add_child(_hud_chip_label)

	_hud_toggle_btn = Button.new()
	_hud_toggle_btn.text = "收起"
	_hud_toggle_btn.custom_minimum_size = Vector2(64, 40)
	_hud_toggle_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_toggle_btn.pressed.connect(func() -> void: _set_hud_expanded(not _hud_expanded))
	header_h.add_child(_hud_toggle_btn)

	_hud_details = VBoxContainer.new()
	_hud_details.add_theme_constant_override("separation", 6)
	left_v.add_child(_hud_details)

	var stat_row := HFlowContainer.new()
	stat_row.add_theme_constant_override("separation", 12)
	_hud_details.add_child(stat_row)

	var san_lbl := Label.new()
	san_lbl.text = "理智"
	stat_row.add_child(san_lbl)

	_sanity_bar = ProgressBar.new()
	_sanity_bar.min_value = 0.0
	_sanity_bar.max_value = 100.0
	_sanity_bar.value = 100.0
	_sanity_bar.show_percentage = false
	_sanity_bar.custom_minimum_size = Vector2(140, 22)
	stat_row.add_child(_sanity_bar)

	_sanity_value_label = Label.new()
	_sanity_value_label.text = "100 / 100"
	stat_row.add_child(_sanity_value_label)

	_docs_label = Label.new()
	_docs_label.modulate = Color.html("#a7c4bc")
	stat_row.add_child(_docs_label)
	_taboo_pill = Label.new()
	_taboo_pill.modulate = Color.html("#ff758f")
	stat_row.add_child(_taboo_pill)

	_voice_status_lbl = Label.new()
	_voice_status_lbl.text = "語音狀態：待命（Chrome/Edge 點右上「開啟語音唸咒」）"
	_voice_status_lbl.add_theme_font_size_override("font_size", 16)
	_voice_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_voice_status_lbl.modulate = Color(0.82, 0.80, 0.74, 0.9)
	_hud_details.add_child(_voice_status_lbl)
	_conn_pill = Label.new()
	_conn_pill.text = "單機模式"
	_conn_pill.add_theme_font_size_override("font_size", 16)
	_conn_pill.modulate = Color.html("#a7c4bc")
	_conn_pill.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud_details.add_child(_conn_pill)
	_ghost_warn_label = Label.new()
	_ghost_warn_label.text = "[!] 鬼魂逼近中！唸退散咒自救（見咒/唸咒任一句）"
	_ghost_warn_label.modulate = Color.html("#ff4d6d")
	_ghost_warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ghost_warn_label.visible = false
	left_v.add_child(_ghost_warn_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_child(spacer)

	# Top-Right: Quick floating action buttons
	var right_h := BoxContainer.new()
	_right_h = right_h
	right_h.add_theme_constant_override("separation", 8)
	right_h.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_h.size_flags_horizontal = Control.SIZE_SHRINK_END
	top_hbox.add_child(right_h)

	_role_btn = Button.new()
	_role_btn.text = "視角：見咒者"
	_role_btn.pressed.connect(func() -> void:
		if NetworkManager.is_session_active():
			_show_toast("雙人連線中視角固定：房主見咒者、隊友唸咒者。離開房間後可單人切換。", Color.html("#ffd166"))
			return
		GameState.set_local_role("chanter" if GameState.local_role == "seer" else "seer")
	)
	_role_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_h.add_child(_role_btn)

	_voice_btn = Button.new()
	_voice_btn.text = "開啟語音唸咒"
	_voice_btn.pressed.connect(_on_toggle_voice)
	_voice_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_h.add_child(_voice_btn)

	_hint_btn = Button.new()
	_hint_btn.text = "提示"
	_hint_btn.pressed.connect(_show_layered_hint)
	_hint_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_h.add_child(_hint_btn)

	var menu_btn := Button.new()
	_menu_btn = menu_btn
	menu_btn.text = "選單 / 連線 / 換場景"
	menu_btn.pressed.connect(func() -> void:
		_menu_drawer.visible = not _menu_drawer.visible
		AudioManager.play_ui_sfx("ui_open" if _menu_drawer.visible else "ui_close", -15.0))
	menu_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_h.add_child(menu_btn)

	# 3. Floating Bottom HUD: Toast banner + Sleek Inventory Dock
	var bot_margin := MarginContainer.new()
	bot_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_margin.add_theme_constant_override("margin_left", 24)
	bot_margin.add_theme_constant_override("margin_right", 24)
	bot_margin.add_theme_constant_override("margin_bottom", 16)
	bot_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_margin)

	var bot_v := VBoxContainer.new()
	bot_v.add_theme_constant_override("separation", 8)
	bot_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_margin.add_child(bot_v)

	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bot_v.add_child(_toast_panel)
	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.custom_minimum_size = Vector2(760, 0)
	_toast_panel.add_child(_toast_label)
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(func() -> void: _toast_panel.visible = false)
	add_child(_toast_timer)

	_inv_popup = PanelContainer.new()
	_inv_popup.visible = false
	_inv_popup.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_inv_popup.custom_minimum_size = Vector2(260, 0)
	bot_v.add_child(_inv_popup)
	var pop_v := VBoxContainer.new()
	pop_v.add_theme_constant_override("separation", 8)
	_inv_popup.add_child(pop_v)
	var pop_head := HBoxContainer.new()
	pop_v.add_child(pop_head)
	var pop_title := Label.new()
	pop_title.text = "背包物品"
	pop_title.modulate = Color.html("#f4d58d")
	pop_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_head.add_child(pop_title)
	var pop_close := Button.new()
	pop_close.text = "×"
	pop_close.custom_minimum_size = Vector2(40, 36)
	pop_close.pressed.connect(func() -> void: _set_bag_open(false))
	pop_head.add_child(pop_close)
	_inv_scroll = TouchScrollScript.new()
	_inv_scroll.custom_minimum_size = Vector2(240, 48)
	pop_v.add_child(_inv_scroll)
	_inventory_box = VBoxContainer.new()
	_inventory_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inventory_box.add_theme_constant_override("separation", 6)
	_inv_scroll.add_child(_inventory_box)

	var inv_bar := HBoxContainer.new()
	inv_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	inv_bar.add_theme_constant_override("separation", 10)
	bot_v.add_child(inv_bar)

	_bag_btn = Button.new()
	_bag_btn.text = ""
	_bag_btn.tooltip_text = "開啟 / 收起背包物品"
	_bag_btn.custom_minimum_size = Vector2(82, 82)
	_bag_btn.pressed.connect(func() -> void: _set_bag_open(not _inv_popup.visible))
	inv_bar.add_child(_bag_btn)
	_bag_icon = BagIconScript.new()
	_bag_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bag_icon.offset_bottom = -20
	_bag_btn.add_child(_bag_icon)
	_bag_label = Label.new()
	_bag_label.text = "包包"
	_bag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bag_label.add_theme_font_size_override("font_size", 14)
	_bag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bag_label.offset_top = -22
	_bag_label.offset_bottom = -2
	_bag_btn.add_child(_bag_label)

	_held_pill = PanelContainer.new()
	_held_pill.visible = false
	_held_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inv_bar.add_child(_held_pill)
	_selected_item_label = Label.new()
	_selected_item_label.text = "手持：無"
	_selected_item_label.modulate = Color.html("#f4d58d")
	_held_pill.add_child(_selected_item_label)

	# Push-to-talk walkie-talkie: big icon thumb target (124x124, well
	# over the 96px minimum so it is easy to hit on phones), only in
	# a room. Icon + small status line, no big text block.
	_walkie_btn = Button.new()
	_walkie_btn.text = ""
	_walkie_btn.tooltip_text = "對講機：按住說話，放開送出（最多 10 秒）"
	_walkie_btn.custom_minimum_size = Vector2(124, 124)
	_walkie_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_walkie_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_walkie_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_walkie_btn.offset_left = -140
	_walkie_btn.offset_top = -224
	_walkie_btn.offset_right = -16
	_walkie_btn.offset_bottom = -100
	_walkie_btn.visible = false
	_walkie_btn.button_down.connect(func() -> void: _walkie.start_recording())
	_walkie_btn.button_up.connect(func() -> void: _walkie.stop_recording(true))
	add_child(_walkie_btn)
	_walkie_icon = WalkieIconScript.new()
	_walkie_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_walkie_icon.offset_bottom = -26
	_walkie_btn.add_child(_walkie_icon)
	_walkie_status_lbl = Label.new()
	_walkie_status_lbl.text = "按住說話 ≤10秒"
	_walkie_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_walkie_status_lbl.add_theme_font_size_override("font_size", 15)
	_walkie_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_walkie_status_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_walkie_status_lbl.offset_top = -28
	_walkie_status_lbl.offset_bottom = -4
	_walkie_btn.add_child(_walkie_status_lbl)

	# 4. Modals (Inspect, Keypad, Silence Challenge, Outcome)
	add_child(InspectModalScript.new())
	add_child(KeypadModalScript.new())
	add_child(SilenceOverlayScript.new())
	_scare_overlay = ScareOverlayScript.new()
	add_child(_scare_overlay)

	_outcome_panel = Control.new()
	_outcome_panel.visible = false
	_outcome_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outcome_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var outcome_dim := ColorRect.new()
	outcome_dim.color = Color(0, 0, 0, 0.66)
	outcome_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outcome_panel.add_child(outcome_dim)
	var outcome_center := CenterContainer.new()
	outcome_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outcome_panel.add_child(outcome_center)
	var outcome_card := PanelContainer.new()
	_outcome_card = outcome_card
	outcome_card.custom_minimum_size = Vector2(560, 320)
	outcome_center.add_child(outcome_card)
	var ov := VBoxContainer.new()
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ov.add_theme_constant_override("separation", 10)
	outcome_card.add_child(ov)
	_outcome_title = Label.new()
	_outcome_title.text = "【脫逃成功】"
	_outcome_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_title.add_theme_font_size_override("font_size", 24)
	ov.add_child(_outcome_title)
	_outcome_scroll = TouchScrollScript.new()
	_outcome_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outcome_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outcome_scroll.custom_minimum_size = Vector2(520, 160)
	ov.add_child(_outcome_scroll)
	_outcome_label = Label.new()
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_outcome_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_outcome_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outcome_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_outcome_label.custom_minimum_size = Vector2(500, 0)
	_outcome_label.add_theme_font_size_override("font_size", 20)
	_outcome_scroll.add_child(_outcome_label)
	var out_btns := HBoxContainer.new()
	out_btns.add_theme_constant_override("separation", 10)
	ov.add_child(out_btns)
	var replay_btn := Button.new()
	replay_btn.text = "重新遊玩本場景包"
	replay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	replay_btn.custom_minimum_size.y = 48
	replay_btn.pressed.connect(_replay_current_pack)
	out_btns.add_child(replay_btn)
	var switch_btn := Button.new()
	switch_btn.text = "切換劇本 / 選單"
	switch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	switch_btn.custom_minimum_size.y = 48
	switch_btn.pressed.connect(func() -> void:
		_outcome_panel.visible = false
		_menu_drawer.visible = true
	)
	out_btns.add_child(switch_btn)
	add_child(_outcome_panel)

	# 5. Collapsible Menu / Multiplayer / Voice Simulation Drawer (hidden by default!)
	_menu_drawer = PanelContainer.new()
	_menu_drawer.visible = false
	_menu_drawer.custom_minimum_size = Vector2(680, 460)
	_menu_drawer.set_anchors_preset(Control.PRESET_CENTER)
	_menu_drawer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu_drawer.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_menu_drawer)

	var drawer_scroll := TouchScrollScript.new()
	_menu_drawer.add_child(drawer_scroll)
	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 12)
	drawer_scroll.add_child(dv)

	var d_head := HBoxContainer.new()
	dv.add_child(d_head)
	var d_title := Label.new()
	_drawer_title = d_title
	d_title.text = "選單 ＆ 連線"
	d_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_title.custom_minimum_size.x = 10
	d_title.add_theme_font_size_override("font_size", 24)
	d_title.modulate = Color.html("#f4d58d")
	d_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_head.add_child(d_title)
	var d_close := Button.new()
	d_close.text = "× 回遊戲"
	d_close.pressed.connect(func() -> void: _menu_drawer.visible = false)
	d_head.add_child(d_close)

	# Pack selector row
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 8)
	dv.add_child(p_row)

	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 8)
	dv.add_child(f_row)
	var f_lbl := Label.new()
	f_lbl.text = "字體大小："
	f_row.add_child(f_lbl)
	var f_opt := OptionButton.new()
	f_opt.custom_minimum_size = Vector2(140, 52)
	for i in FONT_LABELS.size():
		f_opt.add_item(FONT_LABELS[i], i)
	f_opt.selected = FONT_SCALES.find(_font_scale) if FONT_SCALES.has(_font_scale) else 1
	f_opt.item_selected.connect(func(i: int) -> void:
		_apply_font_scale(FONT_SCALES[i])
		_save_font_setting())
	f_row.add_child(f_opt)
	var z_hint := Label.new()
	z_hint.text = "場景縮放：雙指 pinch／滾輪，放大後拖曳平移，右側 ＋／－／1x 按鈕也可"
	z_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(z_hint)
	var p_lbl := Label.new()
	p_lbl.text = "選擇場景包："
	p_row.add_child(p_lbl)
	_pack_option = OptionButton.new()
	_pack_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pack_option.custom_minimum_size.x = 10
	_pack_option.clip_text = true
	_pack_option.item_selected.connect(func(i: int) -> void:
		_load_builtin_by_index(i)
		_menu_drawer.visible = false
	)
	p_row.add_child(_pack_option)
	var imp_btn := Button.new()
	imp_btn.text = "匯入 .zip"
	imp_btn.pressed.connect(func() -> void:
		if OS.has_feature("web"):
			_show_toast("網頁版無法匯入外部 zip（itch.io 版含三個內建場景包）；自訂場景包請用桌面版匯入", Color.html("#ffd166"))
		else:
			_zip_dialog.popup_centered(Vector2i(720, 460))
	)
	p_row.add_child(imp_btn)

	# Multiplayer: one-tap create / join. Room codes are 6 digits so
	# phones pop a numeric keypad; the input is full-width and huge,
	# paste of a whole invite/link auto-extracts the code, and a
	# ?room= share link pre-fills it (see _apply_url_room_code).
	var mp_title := Label.new()
	mp_title.text = "雙人連線（房主＝見咒者，隊友＝唸咒者）"
	mp_title.add_theme_font_size_override("font_size", 20)
	mp_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mp_title.modulate = Color.html("#f4d58d")
	dv.add_child(mp_title)
	var mp_hint := Label.new()
	mp_hint.text = "房主按「建立房間」→ 分享邀請連結給隊友；隊友點連結房號自動填好，或輸入 6 位數字房號按「加入房間」。斷線會自動重連。雙人對話用右下對講機：按住說話、放開送出，最多 10 秒（需允許麥克風）。"
	mp_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(mp_hint)

	var room_lbl := Label.new()
	room_lbl.text = "房號（6 位數字）"
	room_lbl.modulate = Color.html("#a7c4bc")
	dv.add_child(room_lbl)
	_room_input = LineEdit.new()
	_room_input.placeholder_text = "123456"
	_room_input.text = NetworkManager.saved_room_code()
	_room_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_input.custom_minimum_size = Vector2(10, 78)
	_room_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# No max_length: pasting a whole invite must not truncate before
	# clean_room_code extracts the code from it.
	_room_input.max_length = 0
	_room_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_room_input.add_theme_font_size_override("font_size", 42)
	var room_sb := StyleBoxFlat.new()
	room_sb.bg_color = Color(0.02, 0.02, 0.03, 0.96)
	room_sb.border_color = Color.html("#b88b5a")
	room_sb.set_border_width_all(2)
	room_sb.set_corner_radius_all(10)
	room_sb.set_content_margin_all(10)
	_room_input.add_theme_stylebox_override("normal", room_sb)
	_room_input.add_theme_stylebox_override("focus", room_sb)
	_room_input.add_theme_color_override("font_placeholder_color", Color(0.55, 0.52, 0.46, 0.8))
	_room_input.text_changed.connect(_on_room_input_changed)
	_room_input.text_submitted.connect(func(_t: String) -> void: _connect_mp(false))
	dv.add_child(_room_input)
	WebTextInputScript.attach(_room_input, "輸入 6 位數字房號（貼上邀請也可以）", true, {
		"inputmode": "numeric",
		"pattern": "[0-9]*",
		"autocomplete": "one-time-code",
		"autocapitalize": "characters",
		"font_size": 38,
		"letter_spacing": 0.3,
		"align_center": true,
		"ok_label": "加入房間",
		"clean": "room_code",
	})

	var mp_row := HBoxContainer.new()
	mp_row.add_theme_constant_override("separation", 10)
	dv.add_child(mp_row)
	_mp_create_btn = Button.new()
	_mp_create_btn.text = "建立房間"
	_mp_create_btn.custom_minimum_size = Vector2(10, 66)
	_mp_create_btn.add_theme_font_size_override("font_size", 23)
	_mp_create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_create_btn.pressed.connect(func() -> void:
		_room_input.text = NetworkManager.generate_room_code()
		_connect_mp(true))
	mp_row.add_child(_mp_create_btn)
	_mp_join_btn = Button.new()
	_mp_join_btn.text = "加入房間"
	_mp_join_btn.custom_minimum_size = Vector2(10, 66)
	_mp_join_btn.add_theme_font_size_override("font_size", 23)
	_mp_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_join_btn.pressed.connect(func() -> void: _connect_mp(false))
	mp_row.add_child(_mp_join_btn)

	# Share gets its own full-width row: three buttons in one row
	# overflowed a 390px phone (drawer min width 470 > viewport).
	_mp_copy_btn = Button.new()
	_mp_copy_btn.text = "分享邀請（連結＋房號）"
	_mp_copy_btn.custom_minimum_size = Vector2(10, 58)
	_mp_copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_copy_btn.pressed.connect(_share_mp_invite)
	dv.add_child(_mp_copy_btn)
	var mp_row2 := HBoxContainer.new()
	mp_row2.add_theme_constant_override("separation", 10)
	dv.add_child(mp_row2)
	_mp_copy_code_btn = Button.new()
	_mp_copy_code_btn.text = "複製房號"
	_mp_copy_code_btn.custom_minimum_size = Vector2(10, 58)
	_mp_copy_code_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_copy_code_btn.pressed.connect(func() -> void:
		var code := _ensure_room_code()
		DisplayServer.clipboard_set(code)
		_show_toast("房號 %s 已複製" % NetworkManager.format_room_code(code), Color.html("#80ed99")))
	mp_row2.add_child(_mp_copy_code_btn)
	_mp_leave_btn = Button.new()
	_mp_leave_btn.text = "離開房間"
	_mp_leave_btn.custom_minimum_size = Vector2(10, 58)
	_mp_leave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_leave_btn.pressed.connect(func() -> void:
		_walkie.cancel_all()
		NetworkManager.disconnect_room()
		_show_toast("已離開房間，回到單機模式", Color.html("#ffd166")))
	mp_row2.add_child(_mp_leave_btn)

	var relay_row := HBoxContainer.new()
	relay_row.add_theme_constant_override("separation", 8)
	dv.add_child(relay_row)
	var relay_lbl := Label.new()
	relay_lbl.text = "中繼伺服器："
	relay_row.add_child(relay_lbl)
	_relay_input = LineEdit.new()
	_relay_input.text = NetworkManager.saved_relay_url()
	if _relay_input.text.is_empty() and not OS.has_feature("web"):
		_relay_input.text = "ws://127.0.0.1:8787"
	_relay_input.placeholder_text = "wss://你的中繼網址（填一次會記住）"
	_relay_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_relay_input.custom_minimum_size.x = 10
	relay_row.add_child(_relay_input)
	WebTextInputScript.attach(_relay_input, "中繼伺服器網址")

	_conn_status_label = Label.new()
	_conn_status_label.text = "單機模式"
	_conn_status_label.custom_minimum_size.x = 10
	_conn_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_conn_status_label)
	_refresh_mp_buttons()

	# Mock voice simulation row
	var m_row := HBoxContainer.new()
	m_row.add_theme_constant_override("separation", 8)
	dv.add_child(m_row)
	_mock_input = LineEdit.new()
	_mock_input.placeholder_text = "輸入咒語或禁忌詞按 Enter..."
	_mock_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mock_input.custom_minimum_size.x = 10
	_mock_input.text_submitted.connect(func(t: String) -> void:
		_mock_input.clear()
		_mock_stt.simulate_speech(t)
		_menu_drawer.visible = false
	)
	m_row.add_child(_mock_input)
	WebTextInputScript.attach(_mock_input, "輸入咒語或禁忌詞", true)
	var m_btn := Button.new()
	m_btn.text = "送出"
	m_btn.pressed.connect(func() -> void:
		var t := _mock_input.text
		_mock_input.clear()
		_mock_stt.simulate_speech(t)
		_menu_drawer.visible = false
	)
	m_row.add_child(m_btn)

	_debug_check = CheckBox.new()
	_debug_check.text = "開發者除錯（顯示咒語全文模擬鈕）"
	_debug_check.button_pressed = false
	_debug_check.toggled.connect(func(on: bool) -> void: _quick_spell_box.visible = on)
	_debug_check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	dv.add_child(_debug_check)

	var scare_check := CheckBox.new()
	scare_check.text = "Jump scare 驚嚇效果（光敏／心臟不適可關閉）"
	scare_check.button_pressed = true
	scare_check.toggled.connect(func(on: bool) -> void:
		_scare_overlay.enabled = on
		_room_view.horror_fx_enabled = on)
	scare_check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	dv.add_child(scare_check)
	var bgm_check := CheckBox.new()
	bgm_check.text = "恐怖背景音樂（分層 BGM）"
	bgm_check.button_pressed = true
	bgm_check.toggled.connect(func(on: bool) -> void: AudioManager.bgm_enabled = on)
	bgm_check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	dv.add_child(bgm_check)


	_quick_spell_box = HFlowContainer.new()
	_quick_spell_box.visible = false
	_quick_spell_box.add_theme_constant_override("separation", 6)
	dv.add_child(_quick_spell_box)

	_log_box = RichTextLabel.new()
	_log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_box.custom_minimum_size.y = 110
	_log_box.add_theme_font_size_override("normal_font_size", 16)
	_log_box.scroll_following = true
	dv.add_child(_log_box)

	_zip_dialog = FileDialog.new()
	_zip_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_zip_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_zip_dialog.filters = PackedStringArray(["*.zip ; Scenario Pack ZIP"])
	_zip_dialog.file_selected.connect(_on_zip_selected)
	add_child(_zip_dialog)


## Live-clean the room input: uppercase, code characters only, and a
## pasted invite/link collapses to just its code. Idempotent, so
## programmatic sets (create / URL fill) pass through unchanged.
func _on_room_input_changed(new_text: String) -> void:
	if _room_input_cleaning:
		return
	var clean := NetworkManager.clean_room_code(new_text)
	if clean != new_text:
		_room_input_cleaning = true
		_room_input.text = clean
		_room_input.caret_column = clean.length()
		_room_input_cleaning = false


func _ensure_room_code() -> String:
	var code := NetworkManager.clean_room_code(_room_input.text)
	if code.is_empty():
		code = NetworkManager.generate_room_code()
	_room_input.text = code
	return code


## Share-sheet on phones (LINE etc.) when available; clipboard copy
## of the same invite text everywhere else / on share failure.
func _share_mp_invite() -> void:
	var code := _ensure_room_code()
	var relay := NetworkManager.normalize_relay_url(_relay_input.text)
	var invite := NetworkManager.build_invite(code, relay)
	if OS.has_feature("web"):
		var shared := bool(JavaScriptBridge.eval("""
(function(){
  if(!navigator.share) return false;
  navigator.share({title:'Voice Escape 雙人連線', text:%s, url:%s}).catch(function(){});
  return true;
})()
""" % [JSON.stringify(invite), JSON.stringify(NetworkManager.invite_link(code))]))
		if shared:
			_show_toast("房號 %s，選隊友傳送邀請" % NetworkManager.format_room_code(code), Color.html("#80ed99"))
			return
	DisplayServer.clipboard_set(invite)
	_show_toast("邀請已複製，房號 %s，貼給隊友即可" % NetworkManager.format_room_code(code), Color.html("#80ed99"))


## ?room=123456 share link: pre-fill and open the drawer so joining
## is one tap. No-op on desktop / when the host forwards no code.
func _apply_url_room_code() -> void:
	var code := NetworkManager.url_room_code()
	if code.is_empty() or _room_input == null:
		return
	_room_input.text = code
	_menu_drawer.visible = true
	_show_toast("已從邀請連結填入房號 %s，按「加入房間」即可" % NetworkManager.format_room_code(code), Color.html("#80ed99"), 8.0)


func _connect_mp(is_create: bool) -> void:
	var url := NetworkManager.normalize_relay_url(_relay_input.text)
	_relay_input.text = url
	if url.is_empty():
		_conn_status_label.text = "還缺中繼伺服器網址：請填自架 relay 的 wss:// 網址（填一次會記住，之後只要交換房號）"
		_show_toast("請先填中繼伺服器網址", Color.html("#ff4d6d"))
		return
	var code := NetworkManager.clean_room_code(_room_input.text)
	if is_create and code.is_empty():
		code = NetworkManager.generate_room_code()
	if not is_create and (code.length() < 4 or (code.is_valid_int() and code.length() != NetworkManager.ROOM_CODE_LENGTH)):
		# Never silently invent a code on join: the guest would sit
		# alone in a fresh room thinking they had joined.
		_show_toast("請輸入隊友給的 6 位數字房號（貼上整段邀請也可以）", Color.html("#ff4d6d"))
		return
	_room_input.text = code
	NetworkManager.connect_room(url, code)
	if is_create:
		DisplayServer.clipboard_set(NetworkManager.invite_text())
		_show_toast("房號 %s 已建立，邀請已複製，傳給隊友加入" % NetworkManager.format_room_code(NetworkManager.room_code), Color.html("#80ed99"), 6.0)
	_menu_drawer.visible = false


func _refresh_mp_buttons() -> void:
	var active := NetworkManager.is_session_active()
	if _mp_create_btn != null:
		_mp_create_btn.disabled = active
	if _mp_join_btn != null:
		_mp_join_btn.disabled = active
	if _mp_leave_btn != null:
		_mp_leave_btn.disabled = not active
	if _mp_copy_btn != null:
		_mp_copy_btn.disabled = false
	if _mp_copy_code_btn != null:
		_mp_copy_code_btn.disabled = false


## Layered hints: pack["hints"] = [{when:[...], until_flag, levels:[l1,l2,l3]}]
## First matching unsolved entry wins; repeated presses go deeper.
func _show_layered_hint() -> void:
	var pack := GameState.active_pack
	for h_var in pack.get("hints", []):
		var h: Dictionary = h_var
		var until := str(h.get("until_flag", ""))
		if not until.is_empty() and GameState.has_flag(until):
			continue
		var conds: Array = h.get("when", [])
		if not conds.is_empty() and not GameState.rule_engine.check_conditions(conds):
			continue
		var levels: Array = h.get("levels", [])
		if levels.is_empty():
			continue
		var idx := mini(_hint_level, levels.size() - 1)
		_hint_level += 1
		EventBus.inspect_requested.emit("提示（第 %d 層）" % (idx + 1), str(levels[idx]) + ("\n\n再按一次「提示」看更具體的。" if idx < levels.size() - 1 else ""), null)
		return
	_hint_level = 0
	EventBus.inspect_requested.emit("提示", "目前沒有卡關點：把每個房間的微光處都調查一遍，文件裡藏著咒語與順序；鬼魂逼近時唸退散咒。", null)


func _load_font_setting() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		_font_scale = clampf(float(cfg.get_value("ui", "font_scale", 1.0)), 0.9, 1.45)


func _save_font_setting() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("ui", "font_scale", _font_scale)
	cfg.save("user://settings.cfg")


func _apply_font_scale(s: float) -> void:
	_font_scale = s
	if theme != null:
		theme.default_font_size = int(round(18.0 * s))
	if _title_label != null:
		_title_label.add_theme_font_size_override("font_size", int(round(22.0 * s)))
	if _voice_status_lbl != null:
		_voice_status_lbl.add_theme_font_size_override("font_size", int(round(16.0 * s)))
	if _outcome_label != null:
		_outcome_label.add_theme_font_size_override("font_size", int(round(24.0 * s)))
	if _drawer_title != null:
		_drawer_title.add_theme_font_size_override("font_size", int(round(24.0 * s)))
	if _log_box != null:
		_log_box.add_theme_font_size_override("normal_font_size", int(round(16.0 * s)))
	get_tree().call_group("font_scalable", "set_font_scale", s)

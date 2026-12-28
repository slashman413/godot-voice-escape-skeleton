extends Control
## Main shell combining Lobby/Pack Picker, ZIP Importer, RoomView, Inventory, and Voice Panel.

const RoomViewScript = preload("res://core/room/RoomView.gd")
const InspectModalScript = preload("res://ui/InspectModal.gd")
const KeypadModalScript = preload("res://ui/KeypadModal.gd")
const SilenceOverlayScript = preload("res://ui/SilenceChallengeOverlay.gd")

var _mic_capture: MicCapture
var _web_stt: WebSpeechSTTProvider
var _mock_stt: MockSTTProvider
var _spell_matcher: SpellMatcher

var _pack_option: OptionButton
var _builtin_packs: Array[Dictionary] = []
var _zip_dialog: FileDialog

var _relay_input: LineEdit
var _room_input: LineEdit
var _status_label: Label
var _role_btn: Button
var _sanity_bar: ProgressBar
var _taboo_label: Label

var _room_view: RoomView
var _inventory_box: HBoxContainer
var _selected_item_label: Label
var _toast_label: Label

var _voice_btn: Button
var _voice_active: bool = false
var _voice_status: Label
var _mock_input: LineEdit
var _quick_spell_box: HBoxContainer
var _log_box: RichTextLabel
var _outcome_panel: PanelContainer
var _outcome_label: Label


func _ready() -> void:
	_setup_voice_pipeline()
	_build_ui()
	_connect_events()

	_builtin_packs = PackLoader.list_builtin_packs()
	for p in _builtin_packs:
		_pack_option.add_item(str(p["title"]))

	if not _builtin_packs.is_empty():
		_load_builtin_by_index(0)


func _setup_voice_pipeline() -> void:
	_mic_capture = MicCapture.new()
	add_child(_mic_capture)

	_web_stt = WebSpeechSTTProvider.new()
	add_child(_web_stt)

	_mock_stt = MockSTTProvider.new()
	add_child(_mock_stt)

	_spell_matcher = SpellMatcher.new()
	add_child(_spell_matcher)

	_web_stt.transcript_ready.connect(func(t: String, f: bool) -> void: _spell_matcher.process_transcript(t, f))
	_mock_stt.transcript_ready.connect(func(t: String, f: bool) -> void: _spell_matcher.process_transcript(t, f))


func _connect_events() -> void:
	EventBus.connection_status_changed.connect(func(t: String) -> void: _status_label.text = t)
	EventBus.voice_engine_status_changed.connect(func(t: String) -> void: _voice_status.text = t)
	EventBus.pack_loaded.connect(_on_pack_loaded)
	EventBus.role_changed.connect(_on_role_changed)
	EventBus.sanity_changed.connect(func(v: float) -> void: _sanity_bar.value = v)
	EventBus.inventory_changed.connect(_rebuild_inventory)
	EventBus.toast_requested.connect(_show_toast)
	EventBus.game_outcome_reached.connect(_show_outcome)
	EventBus.game_log_appended.connect(func(m: String) -> void: _log_box.append_text(m + "\n"))
	EventBus.local_transcript_received.connect(func(t: String, f: bool) -> void:
		if f:
			_log_box.append_text("[STT] %s\n" % t)
	)


func _load_builtin_by_index(idx: int) -> void:
	if idx < 0 or idx >= _builtin_packs.size():
		return
	var pack_id := str(_builtin_packs[idx]["id"])
	var pack := PackLoader.load_builtin_pack(pack_id)
	if not pack.is_empty():
		_outcome_panel.visible = false
		GameState.apply_loaded_pack(pack, true)


func _on_zip_selected(zip_path: String) -> void:
	var pack := PackLoader.load_pack_from_zip(zip_path)
	if pack.is_empty():
		_show_toast("匯入失敗：請確認 ZIP 內含有效的 pack.json", Color.html("#ff4d6d"))
		return
	_outcome_panel.visible = false
	GameState.apply_loaded_pack(pack, false)
	_show_toast("已成功匯入外部場景包：%s" % str(pack.get("title", "")), Color.html("#80ed99"))


func _on_pack_loaded(pack: Dictionary) -> void:
	_spell_matcher.configure_from_pack(pack)
	_room_view.selected_item = ""
	_selected_item_label.text = "目前手持：無"

	# Show active taboo hint
	var taboo_words: PackedStringArray = PackedStringArray()
	for t in pack.get("taboos", []):
		for w in t.get("words", []):
			taboo_words.append(str(w))
	_taboo_label.text = "禁忌詞：%s" % (", ".join(taboo_words) if not taboo_words.is_empty() else "無")

	# Populate quick voice test buttons from pack spells
	for c in _quick_spell_box.get_children():
		c.queue_free()
	for sp_var in pack.get("spells", []):
		var sp: Dictionary = sp_var
		var btn := Button.new()
		btn.text = "模擬唸咒：%s" % str(sp.get("display_text", sp.get("id", "")))
		var phrase := str(sp.get("display_text", ""))
		btn.pressed.connect(func() -> void: _mock_stt.simulate_speech(phrase))
		_quick_spell_box.add_child(btn)


func _on_role_changed(role_id: String) -> void:
	_role_btn.text = "目前視角：%s（點此切換預覽）" % role_id.to_upper()


func _rebuild_inventory(items: Array) -> void:
	for c in _inventory_box.get_children():
		c.queue_free()
	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "（道具欄空白）"
		_inventory_box.add_child(empty_lbl)
		return
	for item_var in items:
		var item_id := str(item_var)
		var btn := Button.new()
		btn.text = "[道具] %s" % item_id
		btn.pressed.connect(func() -> void:
			_room_view.selected_item = item_id
			_selected_item_label.text = "目前手持：%s" % item_id
			AudioManager.play_sfx("click")
		)
		_inventory_box.add_child(btn)


func _show_toast(msg: String, color: Color) -> void:
	_toast_label.text = msg
	_toast_label.modulate = color


func _show_outcome(outcome_type: String, msg: String) -> void:
	_outcome_label.text = ("【脫逃成功】\n" if outcome_type == "won" else "【挑戰失敗】\n") + msg
	_outcome_panel.visible = true


func _on_toggle_voice() -> void:
	if not _voice_active:
		_voice_active = true
		_voice_btn.text = "停止瀏覽器語音"
		var lang := str(GameState.active_pack.get("lang", "zh-TW"))
		_web_stt.start_listening(lang)
	else:
		_voice_active = false
		_voice_btn.text = "開啟瀏覽器語音"
		_web_stt.stop_listening()


func _build_ui() -> void:
	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 6)
	add_child(root_vbox)

	# --- Top bar: Pack selector, ZIP import, Network ---
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	root_vbox.add_child(top_bar)

	_pack_option = OptionButton.new()
	_pack_option.item_selected.connect(_load_builtin_by_index)
	top_bar.add_child(_pack_option)

	var import_btn := Button.new()
	import_btn.text = "匯入外部 .zip 場景包"
	import_btn.pressed.connect(func() -> void:
		if OS.has_feature("web"):
			_show_toast("Web 版可將場景包放於 packs/ 或透過 JS FileReader 匯入", Color.html("#ffd166"))
		else:
			_zip_dialog.popup_centered(Vector2i(720, 460))
	)
	top_bar.add_child(import_btn)

	_role_btn = Button.new()
	_role_btn.text = "目前視角：SEER（點此切換預覽）"
	_role_btn.pressed.connect(func() -> void:
		var next_role := "chanter" if GameState.local_role == "seer" else "seer"
		GameState.set_local_role(next_role)
	)
	top_bar.add_child(_role_btn)

	_relay_input = LineEdit.new()
	_relay_input.text = "ws://127.0.0.1:8787"
	_relay_input.custom_minimum_size = Vector2(180, 0)
	top_bar.add_child(_relay_input)

	_room_input = LineEdit.new()
	_room_input.text = "DEMO"
	_room_input.custom_minimum_size = Vector2(72, 0)
	top_bar.add_child(_room_input)

	var conn_btn := Button.new()
	conn_btn.text = "連線開房"
	conn_btn.pressed.connect(func() -> void: NetworkManager.connect_room(_relay_input.text, _room_input.text))
	top_bar.add_child(conn_btn)

	_status_label = Label.new()
	_status_label.text = "Offline (Solo preview mode)"
	top_bar.add_child(_status_label)

	# --- HUD status strip ---
	var hud_bar := HBoxContainer.new()
	hud_bar.add_theme_constant_override("separation", 16)
	root_vbox.add_child(hud_bar)

	var sanity_lbl := Label.new()
	sanity_lbl.text = "理智值"
	hud_bar.add_child(sanity_lbl)

	_sanity_bar = ProgressBar.new()
	_sanity_bar.min_value = 0.0
	_sanity_bar.max_value = 100.0
	_sanity_bar.value = 100.0
	_sanity_bar.custom_minimum_size = Vector2(160, 20)
	hud_bar.add_child(_sanity_bar)

	_taboo_label = Label.new()
	_taboo_label.modulate = Color(1.0, 0.55, 0.55)
	hud_bar.add_child(_taboo_label)

	_toast_label = Label.new()
	_toast_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_bar.add_child(_toast_label)

	# --- Main stage (2D Photo RoomView + Modals) ---
	var stage_holder := Control.new()
	stage_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(stage_holder)

	_room_view = RoomViewScript.new()
	_room_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_holder.add_child(_room_view)

	stage_holder.add_child(InspectModalScript.new())
	stage_holder.add_child(KeypadModalScript.new())
	stage_holder.add_child(SilenceOverlayScript.new())

	_outcome_panel = PanelContainer.new()
	_outcome_panel.visible = false
	_outcome_panel.custom_minimum_size = Vector2(420, 180)
	_outcome_panel.set_anchors_preset(Control.PRESET_CENTER)
	_outcome_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_outcome_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var ovbox := VBoxContainer.new()
	_outcome_panel.add_child(ovbox)
	_outcome_label = Label.new()
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ovbox.add_child(_outcome_label)
	var replay_btn := Button.new()
	replay_btn.text = "重新開始本場景包"
	replay_btn.pressed.connect(func() -> void: _load_builtin_by_index(_pack_option.selected))
	ovbox.add_child(replay_btn)
	stage_holder.add_child(_outcome_panel)

	# --- Inventory & Voice bottom dock ---
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(inv_row)

	_selected_item_label = Label.new()
	_selected_item_label.text = "目前手持：無"
	inv_row.add_child(_selected_item_label)

	_inventory_box = HBoxContainer.new()
	_inventory_box.add_theme_constant_override("separation", 6)
	inv_row.add_child(_inventory_box)

	var voice_row := HBoxContainer.new()
	voice_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(voice_row)

	_voice_btn = Button.new()
	_voice_btn.text = "開啟瀏覽器語音"
	_voice_btn.pressed.connect(_on_toggle_voice)
	voice_row.add_child(_voice_btn)

	_voice_status = Label.new()
	_voice_status.text = "語音待命"
	voice_row.add_child(_voice_status)

	_mock_input = LineEdit.new()
	_mock_input.placeholder_text = "（本機模擬語音）輸入唸出的咒語或禁忌詞後按 Enter..."
	_mock_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mock_input.text_submitted.connect(func(t: String) -> void:
		_mock_input.clear()
		_mock_stt.simulate_speech(t)
	)
	voice_row.add_child(_mock_input)

	_quick_spell_box = HBoxContainer.new()
	_quick_spell_box.add_theme_constant_override("separation", 6)
	root_vbox.add_child(_quick_spell_box)

	_log_box = RichTextLabel.new()
	_log_box.custom_minimum_size = Vector2(0, 74)
	_log_box.scroll_following = true
	root_vbox.add_child(_log_box)

	# Desktop ZIP file picker
	_zip_dialog = FileDialog.new()
	_zip_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_zip_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_zip_dialog.filters = PackedStringArray(["*.zip ; Scenario Pack ZIP"])
	_zip_dialog.file_selected.connect(_on_zip_selected)
	add_child(_zip_dialog)

extends Control
## Minimal runnable test harness for dual-instance ENet + Voice/MockSTT verification.
## Run two Godot instances (Debug -> Customize Run Instances -> 2) to test relay rituals.

const SPELL_PART1: SpellData = preload("res://data/chapters/ch01_demo/spell_part1.tres")
const SPELL_PART2: SpellData = preload("res://data/chapters/ch01_demo/spell_part2.tres")
const TABOO_KEY: TabooData = preload("res://data/chapters/ch01_demo/taboo_key.tres")

var _mic_capture: MicCapture
var _stt_provider: MockSTTProvider
var _spell_matcher: SpellMatcher

var _status_label: Label
var _sanity_label: Label
var _door_label: Label
var _mic_bar: ProgressBar
var _speech_input: LineEdit
var _log_box: RichTextLabel


func _ready() -> void:
	_setup_voice_pipeline()
	_build_ui()
	_connect_events()

	var spells: Array[SpellData] = [SPELL_PART1, SPELL_PART2]
	var taboos: Array[TabooData] = [TABOO_KEY]
	_spell_matcher.configure(spells, taboos)
	GameState.register_chapter_spells(spells)

	_append_log("Ready. Click 'Host' in Window 1 and 'Join' in Window 2.")
	_append_log("Relay Spell 1: '%s' -> Relay Spell 2 (within 6s by partner): '%s'" % [
		SPELL_PART1.display_text, SPELL_PART2.display_text
	])
	_append_log("Taboo words: %s" % ", ".join(TABOO_KEY.forbidden_words))


func _setup_voice_pipeline() -> void:
	_mic_capture = MicCapture.new()
	_mic_capture.name = "MicCapture"
	add_child(_mic_capture)

	_stt_provider = MockSTTProvider.new()
	_stt_provider.name = "STTProvider"
	add_child(_stt_provider)

	_spell_matcher = SpellMatcher.new()
	_spell_matcher.name = "SpellMatcher"
	add_child(_spell_matcher)

	# Wire Mic -> STT -> Matcher cleanly
	_mic_capture.pcm_chunk_ready.connect(_stt_provider.feed_pcm_chunk)
	_mic_capture.utterance_finished.connect(_stt_provider.transcribe_utterance)
	_stt_provider.transcript_ready.connect(_on_transcript_ready)


func _connect_events() -> void:
	EventBus.connection_status_changed.connect(func(txt: String) -> void: _status_label.text = txt)
	EventBus.mic_level_updated.connect(_on_mic_level_updated)
	EventBus.sanity_changed.connect(func(val: float) -> void: _sanity_label.text = "Sanity: %.0f / 100" % val)
	EventBus.state_flag_changed.connect(_on_state_flag_changed)
	EventBus.game_log_appended.connect(_append_log)


func _on_transcript_ready(text: String, is_final: bool) -> void:
	if is_final:
		_spell_matcher.process_transcript(text)


func _on_mic_level_updated(db_level: float, _is_speaking: bool) -> void:
	_mic_bar.value = clampf(remap(db_level, -60.0, 0.0, 0.0, 100.0), 0.0, 100.0)


func _on_state_flag_changed(flag_key: StringName, value: Variant) -> void:
	if flag_key == &"ch01_door_unlocked" and bool(value):
		_door_label.text = "Door State: UNLOCKED"
		_door_label.modulate = Color(0.4, 1.0, 0.5)


func _on_submit_mock_speech(_text: String = "") -> void:
	var txt := _speech_input.text
	_speech_input.clear()
	_stt_provider.simulate_speech(txt)


func _append_log(msg: String) -> void:
	_log_box.append_text(msg + "\n")


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Voice Escape Skeleton - Multiplayer & Local STT Test Harness"
	vbox.add_child(title)

	# Network controls
	var net_row := HBoxContainer.new()
	net_row.add_theme_constant_override("separation", 8)
	vbox.add_child(net_row)

	var host_btn := Button.new()
	host_btn.text = "Host (127.0.0.1:7777)"
	host_btn.pressed.connect(func() -> void: NetworkManager.host_game())
	net_row.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Join Localhost"
	join_btn.pressed.connect(func() -> void: NetworkManager.join_game("127.0.0.1"))
	net_row.add_child(join_btn)

	_status_label = Label.new()
	_status_label.text = "Offline (Local single-window test active)"
	net_row.add_child(_status_label)

	# State row
	var state_row := HBoxContainer.new()
	state_row.add_theme_constant_override("separation", 24)
	vbox.add_child(state_row)

	_sanity_label = Label.new()
	_sanity_label.text = "Sanity: 100 / 100"
	state_row.add_child(_sanity_label)

	_door_label = Label.new()
	_door_label.text = "Door State: LOCKED"
	_door_label.modulate = Color(1.0, 0.45, 0.45)
	state_row.add_child(_door_label)

	# Live mic bar
	var mic_label := Label.new()
	mic_label.text = "Live Microphone Input Level (Record Bus):"
	vbox.add_child(mic_label)

	_mic_bar = ProgressBar.new()
	_mic_bar.min_value = 0.0
	_mic_bar.max_value = 100.0
	_mic_bar.custom_minimum_size = Vector2(0, 20)
	vbox.add_child(_mic_bar)

	# MockSTT input row
	var stt_row := HBoxContainer.new()
	stt_row.add_theme_constant_override("separation", 8)
	vbox.add_child(stt_row)

	_speech_input = LineEdit.new()
	_speech_input.placeholder_text = "Simulate STT transcript (e.g. 黑門已閉，以聲喚影 / 鑰匙)..."
	_speech_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speech_input.text_submitted.connect(_on_submit_mock_speech)
	stt_row.add_child(_speech_input)

	var send_btn := Button.new()
	send_btn.text = "Send Mock Voice"
	send_btn.pressed.connect(_on_submit_mock_speech)
	stt_row.add_child(send_btn)

	# Quick test buttons
	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 8)
	vbox.add_child(quick_row)

	var p1_btn := Button.new()
	p1_btn.text = "Cast Part 1 (黑門喚影)"
	p1_btn.pressed.connect(func() -> void: _stt_provider.simulate_speech(SPELL_PART1.display_text))
	quick_row.add_child(p1_btn)

	var p2_btn := Button.new()
	p2_btn.text = "Cast Part 2 (影退通行)"
	p2_btn.pressed.connect(func() -> void: _stt_provider.simulate_speech(SPELL_PART2.display_text))
	quick_row.add_child(p2_btn)

	var taboo_btn := Button.new()
	taboo_btn.text = "Say Taboo ('鑰匙')"
	taboo_btn.pressed.connect(func() -> void: _stt_provider.simulate_speech("你看到鑰匙了嗎"))
	quick_row.add_child(taboo_btn)

	# Log box
	_log_box = RichTextLabel.new()
	_log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_box.scroll_following = true
	vbox.add_child(_log_box)

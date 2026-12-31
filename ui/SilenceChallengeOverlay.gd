class_name SilenceChallengeOverlay
extends Control
## Full-rect dim + CenterContainer wrapper. Web mic level comes from
## MicCapture (JavaScriptBridge AnalyserNode). Calibrates ambient noise floor
## during a short warmup, requires sustained noise (not a single 100ms glitch)
## to fail, and always offers a press-and-hold fallback for noisy environments.

const CALIBRATION_SEC: float = 0.8
const HEADROOM_DB: float = 12.0
const FAIL_HOLD_SEC: float = 0.40

var _active: bool = false
var _remaining: float = 0.0
var _max_db: float = -28.0
var _effective_max_db: float = -28.0
var _on_success: Array = []
var _on_fail: Array = []
var _mic_seen: bool = false
var _calibrating: bool = false
var _calib_elapsed: float = 0.0
var _ambient_samples: Array[float] = []
var _ambient_db: float = -60.0
var _last_db: float = -60.0
var _loud_accum: float = 0.0
var _fallback_mode: bool = false
var _holding: bool = false
var _elapsed: float = 0.0

var _timer_label: Label
var _db_label: Label
var _meter_bar: ProgressBar
var _hold_btn: Button
var _manual_fallback_btn: Button
var _panel: PanelContainer
var _header: Label


func _ready() -> void:
	visible = false
	var vbox := _build_centered_panel(Vector2(460, 260))

	var header := Label.new()
	_header = header
	header.text = "腳步聲正在門外經過！保持絕對安靜！"
	header.add_theme_font_size_override("font_size", 24)
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.modulate = Color(1.0, 0.35, 0.4)
	vbox.add_child(header)

	_timer_label = Label.new()
	_timer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_timer_label)

	_meter_bar = ProgressBar.new()
	_meter_bar.min_value = 0.0
	_meter_bar.max_value = 100.0
	_meter_bar.value = 0.0
	_meter_bar.show_percentage = false
	_meter_bar.custom_minimum_size.y = 14
	vbox.add_child(_meter_bar)

	_db_label = Label.new()
	_db_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_db_label.text = "麥克風收音警戒中..."
	vbox.add_child(_db_label)

	_hold_btn = Button.new()
	_hold_btn.text = "按住此鈕保持安靜（放開會暫停計時）"
	_hold_btn.visible = false
	_hold_btn.custom_minimum_size.y = 60
	_hold_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hold_btn.button_down.connect(func() -> void: _holding = true)
	_hold_btn.button_up.connect(func() -> void: _holding = false)
	vbox.add_child(_hold_btn)

	_manual_fallback_btn = Button.new()
	_manual_fallback_btn.text = "環境太吵或收音異常？改用「按住保持安靜」模式"
	_manual_fallback_btn.custom_minimum_size.y = 42
	_manual_fallback_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_manual_fallback_btn.pressed.connect(func() -> void: _enter_fallback("已切換為手動模式"))
	vbox.add_child(_manual_fallback_btn)

	add_to_group("font_scalable")
	get_tree().root.size_changed.connect(_fit_panel)
	_fit_panel()
	EventBus.silence_challenge_started.connect(_start)
	EventBus.mic_level_updated.connect(_on_mic_db)
	EventBus.mic_unavailable.connect(_on_mic_unavailable)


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
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	return vbox


func _start(duration_sec: float, max_db: float, on_success: Array, on_fail: Array) -> void:
	_active = true
	_remaining = duration_sec
	_max_db = max_db
	_effective_max_db = max_db
	_on_success = on_success
	_on_fail = on_fail
	_mic_seen = false
	_calibrating = false
	_calib_elapsed = 0.0
	_ambient_samples.clear()
	_ambient_db = -60.0
	_last_db = -60.0
	_loud_accum = 0.0
	_fallback_mode = false
	_holding = false
	_elapsed = 0.0
	_hold_btn.visible = false
	_manual_fallback_btn.visible = true
	_meter_bar.visible = true
	_meter_bar.value = 0.0
	_meter_bar.modulate = Color(0.55, 0.85, 0.65)
	_db_label.text = "麥克風收音警戒中...（瀏覽器若詢問麥克風權限請允許）"
	visible = true


func _finish_calibration() -> void:
	_calibrating = false
	if not _ambient_samples.is_empty():
		_ambient_samples.sort()
		_ambient_db = _ambient_samples[_ambient_samples.size() / 2]
	_effective_max_db = clampf(maxf(_max_db, _ambient_db + HEADROOM_DB), -35.0, -8.0)


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	# No mic data at all after a grace period -> honest fallback, never auto-pass.
	if not _mic_seen and not _fallback_mode:
		if _elapsed > 2.5:
			_enter_fallback("未收到麥克風訊號")
		else:
			_timer_label.text = "正在連線麥克風…（剩餘 %.1f 秒）" % maxf(0.0, _remaining)
		return
	if _fallback_mode:
		if not _holding:
			_timer_label.text = "剩餘安靜時間：%.1f 秒（按住按鈕繼續）" % maxf(0.0, _remaining)
			return
		_remaining -= delta
		_timer_label.text = "剩餘安靜時間：%.1f 秒（保持按住…）" % maxf(0.0, _remaining)
		if _remaining <= 0.0:
			_finish(true)
		return

	# Short ambient noise calibration so room/fan floor never causes instant fail.
	if _calibrating:
		_calib_elapsed += delta
		_timer_label.text = "正在校正環境底噪…請保持安靜（%.1f 秒）" % maxf(0.0, CALIBRATION_SEC - _calib_elapsed)
		if _calib_elapsed >= CALIBRATION_SEC:
			_finish_calibration()
		return

	# Sustained-noise check: ignore brief 100ms spikes, fail only on sustained noise.
	if _last_db > _effective_max_db:
		_loud_accum += delta
		if _loud_accum >= FAIL_HOLD_SEC:
			_finish(false)
			return
	else:
		_loud_accum = maxf(0.0, _loud_accum - delta * 0.6)

	_remaining -= delta
	_timer_label.text = "剩餘安靜時間：%.1f 秒（警戒上限 %.0f dB）" % [maxf(0.0, _remaining), _effective_max_db]
	if _remaining <= 0.0:
		_finish(true)


func _on_mic_db(db_level: float, _is_speaking: bool) -> void:
	if not _active or _fallback_mode:
		return
	_last_db = db_level
	if not _mic_seen:
		_mic_seen = true
		_calibrating = true
		_calib_elapsed = 0.0
		_ambient_samples.clear()
	if _calibrating:
		_ambient_samples.append(db_level)
		_db_label.text = "校正中…目前環境音量：%.1f dB" % db_level
		_meter_bar.value = 15.0
		return
	var floor_db := _effective_max_db - 24.0
	var ratio := clampf((db_level - floor_db) / maxf(1.0, _effective_max_db - floor_db), 0.0, 1.0)
	_meter_bar.value = ratio * 100.0
	if db_level > _effective_max_db:
		_meter_bar.modulate = Color(1.0, 0.28, 0.32)
		_db_label.text = "太吵了！目前 %.1f dB（上限 %.0f dB）" % [db_level, _effective_max_db]
	elif ratio > 0.72:
		_meter_bar.modulate = Color(1.0, 0.72, 0.25)
		_db_label.text = "目前麥克風音量：%.1f dB（接近上限 %.0f dB）" % [db_level, _effective_max_db]
	else:
		_meter_bar.modulate = Color(0.55, 0.85, 0.65)
		_db_label.text = "目前麥克風音量：%.1f dB（環境底噪 %.0f dB）" % [db_level, _ambient_db]


func _on_mic_unavailable(reason: String) -> void:
	if _active and not _mic_seen:
		_enter_fallback(reason)


func _enter_fallback(reason: String) -> void:
	_fallback_mode = true
	_calibrating = false
	_hold_btn.visible = true
	_manual_fallback_btn.visible = false
	_meter_bar.visible = false
	_db_label.text = "%s，改用按住按鈕保持安靜的方式完成挑戰。" % reason


func _finish(success: bool) -> void:
	if not _active:
		return
	_active = false
	visible = false
	EventBus.silence_challenge_ended.emit(success)
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": _on_success if success else _on_fail})


func _fit_panel() -> void:
	var vp := get_viewport().get_visible_rect().size
	if _panel != null:
		_panel.custom_minimum_size = Vector2(minf(520.0, vp.x - 24.0), 260)


func set_font_scale(s: float) -> void:
	if _header != null:
		_header.add_theme_font_size_override("font_size", int(round(24.0 * s)))

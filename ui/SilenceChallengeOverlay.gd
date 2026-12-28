class_name SilenceChallengeOverlay
extends PanelContainer
## Live 'STAY SILENT' horror challenge using MicCapture dB (plus manual noise test button).

var _active: bool = false
var _remaining: float = 0.0
var _max_db: float = -28.0
var _on_success: Array = []
var _on_fail: Array = []

var _timer_label: Label
var _db_label: Label


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(440, 190)
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	var header := Label.new()
	header.text = "⚠ 腳步聲正在門外經過！保持絕對安靜！"
	header.modulate = Color(1.0, 0.35, 0.4)
	vbox.add_child(header)

	_timer_label = Label.new()
	vbox.add_child(_timer_label)

	_db_label = Label.new()
	vbox.add_child(_db_label)

	var noise_btn := Button.new()
	noise_btn.text = "（測試用）模擬不小心發出聲音"
	noise_btn.pressed.connect(func() -> void: _fail_challenge())
	vbox.add_child(noise_btn)

	EventBus.silence_challenge_started.connect(_start)
	EventBus.mic_level_updated.connect(_on_mic_db)


func _start(duration_sec: float, max_db: float, on_success: Array, on_fail: Array) -> void:
	_active = true
	_remaining = duration_sec
	_max_db = max_db
	_on_success = on_success
	_on_fail = on_fail
	visible = true


func _process(delta: float) -> void:
	if not _active:
		return
	_remaining -= delta
	_timer_label.text = "剩餘安靜時間：%.1f 秒（音量上限 %.0f dB）" % [maxf(0.0, _remaining), _max_db]
	if _remaining <= 0.0:
		_active = false
		visible = false
		NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": _on_success})


func _on_mic_db(db_level: float, _is_speaking: bool) -> void:
	if not _active:
		return
	_db_label.text = "目前麥克風音量：%.1f dB" % db_level
	if db_level > _max_db:
		_fail_challenge()


func _fail_challenge() -> void:
	if not _active:
		return
	_active = false
	visible = false
	NetworkManager.send_intent_to_host({"cmd": "intent_effects", "effects": _on_fail})

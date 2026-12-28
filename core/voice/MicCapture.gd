class_name MicCapture
extends Node
## Captures microphone PCM from muted "Record" AudioBus and emits live dB levels for silence/shout puzzles.

@export var record_bus_name: StringName = &"Record"
@export var vad_threshold_db: float = -35.0

var current_db: float = -60.0
var _mic_player: AudioStreamPlayer
var _capture: AudioEffectCapture


func _ready() -> void:
	if OS.has_feature("web"):
		return
	var bus_idx := AudioServer.get_bus_index(record_bus_name)
	if bus_idx == -1:
		return
	if AudioServer.get_bus_effect_count(bus_idx) > 0:
		_capture = AudioServer.get_bus_effect(bus_idx, 0) as AudioEffectCapture
	_mic_player = AudioStreamPlayer.new()
	_mic_player.bus = record_bus_name
	_mic_player.stream = AudioStreamMicrophone.new()
	add_child(_mic_player)
	_mic_player.play()


func _process(_delta: float) -> void:
	if _capture == null:
		return
	var frames := _capture.get_frames_available()
	if frames <= 0:
		return
	var stereo := _capture.get_buffer(frames)
	var sum_sq := 0.0
	for f in stereo:
		var s := (f.x + f.y) * 0.5
		sum_sq += s * s
	var rms := sqrt(sum_sq / maxf(1.0, float(stereo.size())))
	current_db = linear_to_db(maxf(rms, 0.00001))
	EventBus.mic_level_updated.emit(current_db, current_db >= vad_threshold_db)

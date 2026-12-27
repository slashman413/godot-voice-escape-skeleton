class_name MicCapture
extends Node
## Captures microphone PCM from the muted "Record" AudioBus via AudioEffectCapture.
## Emits live dB level (for silence/shout puzzles) and speech chunks via simple VAD.

signal pcm_chunk_ready(pcm_mono: PackedFloat32Array, sample_rate: int)
signal utterance_finished(pcm_mono: PackedFloat32Array, sample_rate: int)

@export var record_bus_name: StringName = &"Record"
@export var vad_threshold_db: float = -35.0
@export var silence_hold_sec: float = 0.45
@export var enable_mic_on_ready: bool = true

var _mic_player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _is_speaking: bool = false
var _silence_timer: float = 0.0
var _utterance_buffer: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	var bus_idx := AudioServer.get_bus_index(record_bus_name)
	if bus_idx == -1:
		push_warning("MicCapture: AudioBus '%s' not found." % String(record_bus_name))
		return

	if AudioServer.get_bus_effect_count(bus_idx) > 0:
		_capture = AudioServer.get_bus_effect(bus_idx, 0) as AudioEffectCapture

	if enable_mic_on_ready:
		start_capture()


func start_capture() -> void:
	if _mic_player != null:
		return
	_mic_player = AudioStreamPlayer.new()
	_mic_player.name = "MicInputPlayer"
	_mic_player.bus = record_bus_name
	_mic_player.stream = AudioStreamMicrophone.new()
	add_child(_mic_player)
	_mic_player.play()


func stop_capture() -> void:
	if _mic_player != null:
		_mic_player.stop()
		_mic_player.queue_free()
		_mic_player = null


func _process(delta: float) -> void:
	if _capture == null:
		return

	var frames_available := _capture.get_frames_available()
	if frames_available <= 0:
		return

	var stereo_frames: PackedVector2Array = _capture.get_buffer(frames_available)
	var mono := PackedFloat32Array()
	mono.resize(stereo_frames.size())

	var sum_sq: float = 0.0
	for i in range(stereo_frames.size()):
		var sample := (stereo_frames[i].x + stereo_frames[i].y) * 0.5
		mono[i] = sample
		sum_sq += sample * sample

	var rms := sqrt(sum_sq / maxf(1.0, float(mono.size())))
	var db := linear_to_db(maxf(rms, 0.00001))
	var active_now := db >= vad_threshold_db

	EventBus.mic_level_updated.emit(db, active_now)

	var sample_rate := int(AudioServer.get_mix_rate())
	if active_now:
		_is_speaking = true
		_silence_timer = 0.0
		_utterance_buffer.append_array(mono)
		pcm_chunk_ready.emit(mono, sample_rate)
	elif _is_speaking:
		_utterance_buffer.append_array(mono)
		_silence_timer += delta
		if _silence_timer >= silence_hold_sec:
			_is_speaking = false
			_silence_timer = 0.0
			utterance_finished.emit(_utterance_buffer, sample_rate)
			_utterance_buffer = PackedFloat32Array()

extends Node
## Procedurally synthesized horror audio (assets/audio/*.ogg, no licensed samples).
## - Per-pack ambience loop (rain/bell, ECG/AC hum, wind/organ).
## - Event SFX by name; falls back to a soft procedural cue if a file is missing.
## - Heartbeat loop fades in when sanity is low.
## Browsers block audio before a user gesture: playback starts on first input.

var _sfx_player: AudioStreamPlayer
var _amb_player: AudioStreamPlayer
var _heart_player: AudioStreamPlayer
var _pack_audio: Dictionary = {}
var _ambience_name: String = ""
var _started: bool = false
var _cache: Dictionary = {}


func _ready() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SfxPlayer"
	add_child(_sfx_player)
	_amb_player = AudioStreamPlayer.new()
	_amb_player.name = "AmbiencePlayer"
	_amb_player.volume_db = -13.0
	add_child(_amb_player)
	_heart_player = AudioStreamPlayer.new()
	_heart_player.name = "HeartbeatPlayer"
	_heart_player.volume_db = -20.0
	add_child(_heart_player)
	EventBus.sanity_changed.connect(_on_sanity_changed)


func _input(event: InputEvent) -> void:
	if not _started and (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch):
		_started = true
		_play_ambience()


func load_pack_audio(audio_map: Dictionary) -> void:
	_pack_audio = audio_map


func set_ambience(ambience_name: String) -> void:
	if ambience_name == _ambience_name:
		return
	_ambience_name = ambience_name
	if _started:
		_play_ambience()


func _stream_for(cue: String) -> AudioStream:
	if _cache.has(cue):
		return _cache[cue]
	var path := "res://assets/audio/%s.ogg" % cue
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream
	_cache[cue] = stream
	return stream


func _play_ambience() -> void:
	if _ambience_name.is_empty():
		_amb_player.stop()
		return
	var stream := _stream_for(_ambience_name)
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_amb_player.stream = stream
	_amb_player.play()


func _on_sanity_changed(value: float) -> void:
	if not _started:
		return
	if value < 35.0 and value > 0.0:
		var stream := _stream_for("heartbeat")
		if stream != null:
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			if not _heart_player.playing:
				_heart_player.stream = stream
				_heart_player.play()
			_heart_player.pitch_scale = lerpf(1.55, 1.0, clampf(value / 35.0, 0.0, 1.0))
			_heart_player.volume_db = lerpf(-9.0, -20.0, clampf(value / 35.0, 0.0, 1.0))
	elif _heart_player.playing:
		_heart_player.stop()


func play_sfx(name_or_path: String) -> void:
	if _pack_audio.has(name_or_path):
		_sfx_player.volume_db = 0.0
		_sfx_player.stream = _pack_audio[name_or_path]
		_sfx_player.play()
		return
	var stream := _stream_for(name_or_path)
	if stream != null:
		_sfx_player.volume_db = -4.0 if name_or_path in ["sting", "scare", "taboo"] else -8.0
		_sfx_player.stream = stream
		_sfx_player.play()
		return
	_play_procedural_cue(name_or_path)


func _play_procedural_cue(cue_name: String) -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	_sfx_player.stream = gen
	_sfx_player.volume_db = -12.0
	_sfx_player.play()
	var playback := _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var freq := 210.0
	match cue_name:
		"unlock", "success": freq = 420.0
		"taboo", "scare", "fail": freq = 85.0
		"pickup": freq = 510.0
		"click": freq = 290.0
	var frames := int(gen.mix_rate * 0.15)
	var phase := 0.0
	var inc := freq / gen.mix_rate
	for i in range(frames):
		var env := 1.0 - (float(i) / float(frames))
		var sample := sin(phase * TAU) * env * 0.32
		playback.push_frame(Vector2(sample, sample))
		phase = fmod(phase + inc, 1.0)

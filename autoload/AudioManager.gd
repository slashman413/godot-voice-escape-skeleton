extends Node
## Manages pack audio playback with safe procedural fallback cues when a pack omits audio files.

var _sfx_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _pack_audio: Dictionary = {} # relative_path -> AudioStream


func _ready() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SfxPlayer"
	add_child(_sfx_player)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "AmbientPlayer"
	_ambient_player.volume_db = -12.0
	add_child(_ambient_player)


func load_pack_audio(audio_map: Dictionary) -> void:
	_pack_audio = audio_map
	if _ambient_player.playing:
		_ambient_player.stop()


func play_sfx(name_or_path: String) -> void:
	if _pack_audio.has(name_or_path):
		_sfx_player.stream = _pack_audio[name_or_path]
		_sfx_player.play()
		return
	# Safe fallback: synthesize a subtle horror tone so missing SFX never blocks gameplay
	_play_procedural_cue(name_or_path)


func _play_procedural_cue(cue_name: String) -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	_sfx_player.stream = gen
	_sfx_player.volume_db = -10.0
	_sfx_player.play()

	var playback := _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return

	var freq := 220.0
	match cue_name:
		"unlock", "success": freq = 440.0
		"taboo", "scare", "fail": freq = 92.0
		"pickup": freq = 520.0
		"click": freq = 310.0

	var frames := int(gen.mix_rate * 0.16)
	var phase := 0.0
	var inc := freq / gen.mix_rate
	for i in range(frames):
		var env := 1.0 - (float(i) / float(frames))
		var sample := sin(phase * TAU) * env * 0.35
		playback.push_frame(Vector2(sample, sample))
		phase = fmod(phase + inc, 1.0)

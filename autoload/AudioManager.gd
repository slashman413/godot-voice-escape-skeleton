extends Node
## Horror audio (assets/audio/*.ogg): mostly procedurally synthesized;
## ghost moan/roar voices are CC0 clips, post-processed
## (scripts/process_ghost_voices.py, sources in CREDITS.md).
## - Per-pack ambience loop (rain/bell, ECG/AC hum, wind/organ).
## - Layered BGM per pack, crossfaded by sanity (research: unresolved tension):
##     drone    always on, audible 200-600Hz mid chord (laptop speakers)
##     strings  dissonant cluster present from the start, denser as sanity falls
##     musicbox detuned fragments occasionally from the start, louder < 35
## - Ambience is texture only: -24dB through a 1.6kHz lowpass so rain/AC
##   hiss never masks the music. Random one-shots every 45-90s,
##   random pan, never the same sound twice in a row, denser at low sanity.
## - Jump scare: BGM/ambience duck to near-silence 1.3s before the sting,
##   hold 1s after, then fade back (silence is the weapon).
## Browsers block audio before a user gesture: playback starts on first input.

const LAYERS := ["drone", "strings", "musicbox"]
const ONE_SHOTS := ["evt_knock", "evt_steps_up", "evt_breath", "evt_drip",
	"evt_scrape", "whisper", "creak", "bell", "evt_scream_far", "evt_cry"]
const SILENT_DB := -60.0
const AMBIENCE_DB := -24.0
## Per-cue trims: creak/bell source files are far hotter than the evt_* pool.
const ONE_SHOT_TRIM := {"creak": -12.0, "bell": -6.0, "knock": -4.0, "whisper": -2.0}

var bgm_enabled: bool = true:
	set(on):
		bgm_enabled = on
		if not on:
			for p in _layer_players.values():
				(p as AudioStreamPlayer).stop()
		elif _started:
			_play_layers()

var _sfx_player: AudioStreamPlayer
var _ui_player: AudioStreamPlayer  # dedicated UI feedback player (never cuts scares)
var _voice_player: AudioStreamPlayer  # ghost moan/roar, overlays the sting
var _amb_player: AudioStreamPlayer
var _heart_player: AudioStreamPlayer
var _evt_player: AudioStreamPlayer
var _evt_panner: AudioEffectPanner
var _layer_players: Dictionary = {}
var _layer_db: Dictionary = {}        # current (smoothed) volume per layer
var _pack_audio: Dictionary = {}
var _ambience_name: String = ""
var _pack_key: String = ""            # taiwan / hospital / manor
var _sanity: float = 100.0
var _started: bool = false
var _cache: Dictionary = {}
var _duck_until_ms: int = 0           # BGM held near-silent until this time
var _duck_release_ms: int = 0         # ...then fades back over ~1.5s
var _next_evt_ms: int = 0
var _last_evt: String = ""
var _silence_mute: bool = false


func _ready() -> void:
	_sfx_player = _make_player("SfxPlayer")
	_ui_player = _make_player("UiSfxPlayer")
	_voice_player = _make_player("GhostVoicePlayer")
	_amb_player = _make_player("AmbiencePlayer")
	_amb_player.volume_db = AMBIENCE_DB
	# Soften broadband hiss (rain/AC) so it sits under the BGM.
	var amb_bus := AudioServer.bus_count
	AudioServer.add_bus(amb_bus)
	AudioServer.set_bus_name(amb_bus, "Ambience")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 1600.0
	AudioServer.add_bus_effect(amb_bus, lp)
	_amb_player.bus = "Ambience"
	_heart_player = _make_player("HeartbeatPlayer")
	_heart_player.volume_db = -20.0
	for layer in LAYERS:
		_layer_players[layer] = _make_player("Bgm_" + layer)
		_layer_db[layer] = SILENT_DB
	# one-shot bus with a panner so events come from somewhere in the room
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "OneShot")
	_evt_panner = AudioEffectPanner.new()
	AudioServer.add_bus_effect(bus, _evt_panner)
	_evt_player = _make_player("OneShotPlayer")
	_evt_player.bus = "OneShot"
	EventBus.sanity_changed.connect(_on_sanity_changed)
	EventBus.silence_challenge_started.connect(_on_silence_started)
	EventBus.silence_challenge_ended.connect(_on_silence_ended)


func _make_player(player_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = player_name
	add_child(p)
	return p


func _input(event: InputEvent) -> void:
	if not _started and (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch):
		_started = true
		_play_ambience()
		if bgm_enabled:
			_play_layers()
		_schedule_next_event()


func load_pack_audio(audio_map: Dictionary) -> void:
	_pack_audio = audio_map


func set_ambience(ambience_name: String) -> void:
	if ambience_name == _ambience_name:
		return
	_ambience_name = ambience_name
	_pack_key = ambience_name.trim_prefix("amb_")
	if _started:
		_play_ambience()
		if bgm_enabled:
			_play_layers()


func _stream_for(cue: String) -> AudioStream:
	if _cache.has(cue):
		return _cache[cue]
	var path := "res://assets/audio/%s.ogg" % cue
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream
	_cache[cue] = stream
	return stream


func _loop_stream(cue: String) -> AudioStream:
	var stream := _stream_for(cue)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	return stream


func _play_ambience() -> void:
	if _ambience_name.is_empty():
		_amb_player.stop()
		return
	var stream := _loop_stream(_ambience_name)
	if stream == null:
		return
	_amb_player.stream = stream
	_amb_player.play()


func _play_layers() -> void:
	for layer in LAYERS:
		var stream := _loop_stream("bgm_%s_%s" % [_pack_key, layer])
		var player := _layer_players[layer] as AudioStreamPlayer
		if stream == null:
			player.stop()
			continue
		player.stream = stream
		player.volume_db = _layer_db[layer]
		player.play()


## Target volume per layer from sanity; ducking overrides everything.
func _layer_target(layer: String) -> float:
	if not bgm_enabled:
		return SILENT_DB
	match layer:
		"drone":
			return -10.0
		"strings":
			# present from the start (-23), swelling to -15 as sanity -> 35
			return lerpf(-15.0, -23.0, clampf((_sanity - 35.0) / 65.0, 0.0, 1.0))
		"musicbox":
			# sparse fragments audible from the start, closer below 35
			if _sanity <= 0.0:
				return SILENT_DB
			return -13.0 if _sanity < 35.0 else -18.0
	return SILENT_DB


func _duck_factor() -> float:
	if _silence_mute:
		return 0.0
	var now := Time.get_ticks_msec()
	if now < _duck_until_ms:
		return 0.0
	if now < _duck_release_ms:
		return clampf(float(now - _duck_until_ms) / float(maxi(_duck_release_ms - _duck_until_ms, 1)), 0.0, 1.0)
	return 1.0


func _process(delta: float) -> void:
	if not _started:
		return
	var duck := _duck_factor()
	# ambience ducks with the BGM; during silence challenge drop all the way to SILENT_DB
	var floor_db := SILENT_DB if _silence_mute else -48.0
	var fade_rate := 120.0 if _silence_mute else 14.0
	_amb_player.volume_db = lerpf(floor_db, AMBIENCE_DB, duck)
	if _silence_mute and _heart_player.playing:
		_heart_player.volume_db = SILENT_DB
	for layer in LAYERS:
		var target := _layer_target(layer)
		if duck < 1.0:
			target = lerpf(floor_db, target, duck)
		# smooth ~2.5s crossfades between sanity bands
		_layer_db[layer] = move_toward(_layer_db[layer], target, delta * fade_rate)
		(_layer_players[layer] as AudioStreamPlayer).volume_db = _layer_db[layer]
	_maybe_random_event()


## Called by ScareOverlay: pull all music/ambience out, wait in near-silence,
## then the caller fires the sting + visual. Release is automatic.
func _on_silence_started(_d: float, _m: float, _s: Array, _f: Array) -> void:
	_silence_mute = true
	if _sfx_player.playing:
		_sfx_player.stop()
	if _evt_player.playing:
		_evt_player.stop()


func _on_silence_ended(_success: bool) -> void:
	_silence_mute = false
	_on_sanity_changed(_sanity)


func scare_duck_and_wait() -> void:
	if not _started:
		return
	var now := Time.get_ticks_msec()
	_duck_until_ms = now + 3000        # 2.0s pre-silence + sting + 1s hold
	_duck_release_ms = _duck_until_ms + 1500
	await get_tree().create_timer(2.0).timeout


func _schedule_next_event() -> void:
	# 45-90s normally (sparse, not noisy); low sanity 30-60s
	var hi := 90.0 if _sanity >= 35.0 else 60.0
	var lo := 45.0 if _sanity >= 35.0 else 30.0
	_next_evt_ms = Time.get_ticks_msec() + int(randf_range(lo, hi) * 1000.0)


func _maybe_random_event() -> void:
	if _pack_key.is_empty() or Time.get_ticks_msec() < _next_evt_ms:
		return
	_schedule_next_event()
	if _duck_factor() < 1.0:
		return  # never step on a scare's silence
	var choices := ONE_SHOTS.filter(func(c: String) -> bool: return c != _last_evt)
	var cue: String = choices[randi() % choices.size()]
	_last_evt = cue
	var stream := _stream_for(cue)
	if stream == null:
		return
	_evt_panner.pan = randf_range(-0.8, 0.8)
	# quiet background events, slightly louder as sanity drops
	_evt_player.volume_db = lerpf(-17.0, -21.0, clampf(_sanity / 100.0, 0.0, 1.0)) \
		+ float(ONE_SHOT_TRIM.get(cue, 0.0))
	_evt_player.stream = stream
	_evt_player.play()


func _on_sanity_changed(value: float) -> void:
	_sanity = value
	if not _started:
		return
	if value < 35.0 and value > 0.0:
		var stream := _loop_stream("heartbeat")
		if stream != null:
			if not _heart_player.playing:
				_heart_player.stream = stream
				_heart_player.play()
			_heart_player.pitch_scale = lerpf(1.55, 1.0, clampf(value / 35.0, 0.0, 1.0))
			_heart_player.volume_db = lerpf(-9.0, -20.0, clampf(value / 35.0, 0.0, 1.0))
	elif _heart_player.playing:
		_heart_player.stop()



## Dedicated UI feedback SFX (CC0 Kenney Interface Sounds). Uses its own
## player so hover/click/modal cues never cut off horror stingers or voices.
func play_ui_sfx(cue: String, volume_db: float = -14.0) -> void:
	var stream := _stream_for(cue)
	if stream == null or _ui_player == null:
		return
	_ui_player.volume_db = volume_db
	_ui_player.stream = stream
	_ui_player.play()


func play_sfx(name_or_path: String) -> void:
	if _pack_audio.has(name_or_path):
		_sfx_player.volume_db = 0.0
		_sfx_player.stream = _pack_audio[name_or_path]
		_sfx_player.play()
		return
	var stream := _stream_for(name_or_path)
	if stream != null:
		# sting bursts out of the pre-scare silence: loudest cue, still
		# peak-safe (source peaks <= -0.25dB, soft-clipped at synthesis)
		_sfx_player.volume_db = -3.0 if name_or_path == "sting" \
			else (-4.0 if name_or_path in ["scare", "taboo"] else -12.0)
		_sfx_player.stream = stream
		_sfx_player.play()
		return
	_play_procedural_cue(name_or_path)


## Ghost voice on its own player so it layers over (face roar + sting)
## or stands alone (shadow/walk/corpse moan) without cutting the sting.
## Random pick between the two variants; volume_db is the caller's trim
## (glimpse passes a much quieter level than a full scare).
func play_ghost_voice(kind: String, volume_db: float) -> void:
	var cue := "ghost_%s%d" % [kind, randi() % 2 + 1]
	var stream := _stream_for(cue)
	if stream == null:
		return
	_voice_player.volume_db = volume_db
	_voice_player.stream = stream
	_voice_player.play()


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

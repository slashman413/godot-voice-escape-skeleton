class_name MicCapture
extends Node
## Mic level meter. Desktop: AudioEffectCapture on the Record bus.
## Web: getUserMedia + AnalyserNode via JavaScriptBridge, started only
## for the silence challenge and stopped right after it.

@export var record_bus_name: StringName = &"Record"
@export var vad_threshold_db: float = -35.0

var current_db: float = -60.0
var _mic_player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _web_active: bool = false
var _web_poll_accum: float = 0.0
var _web_error_reported: bool = false


func _ready() -> void:
	EventBus.silence_challenge_started.connect(_on_challenge_started)
	EventBus.silence_challenge_ended.connect(_on_challenge_ended)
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


func _on_challenge_started(_d: float, _m: float, _s: Array, _f: Array) -> void:
	if OS.has_feature("web"):
		_start_web_mic()


func _on_challenge_ended(_success: bool) -> void:
	if OS.has_feature("web"):
		_stop_web_mic()


func _start_web_mic() -> void:
	_web_active = true
	_web_error_reported = false
	JavaScriptBridge.eval("""
	(function() {
		window._godotMicDb = -999;
		window._godotMicError = '';
		if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
			window._godotMicError = '此瀏覽器不支援麥克風擷取';
			return;
		}
		navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: false } })
		.then(function(stream) {
			const ctx = new (window.AudioContext || window.webkitAudioContext)();
			if (ctx.state === 'suspended') { ctx.resume().catch(function() {}); }
			const src = ctx.createMediaStreamSource(stream);
			const analyser = ctx.createAnalyser();
			analyser.fftSize = 2048;
			src.connect(analyser);
			window._godotMic = { stream: stream, ctx: ctx, analyser: analyser, buf: new Float32Array(analyser.fftSize) };
		})
		.catch(function(err) { window._godotMicError = '麥克風權限被拒或無裝置 (' + err.name + ')'; });
	})();
	""")


func _stop_web_mic() -> void:
	_web_active = false
	JavaScriptBridge.eval("""
	if (window._godotMic) {
		window._godotMic.stream.getTracks().forEach(function(t) { t.stop(); });
		try { window._godotMic.ctx.close(); } catch (e) {}
		window._godotMic = null;
	}
	""")


func _poll_web_mic() -> void:
	var err := str(JavaScriptBridge.eval("window._godotMicError || ''"))
	if not err.is_empty():
		if not _web_error_reported:
			_web_error_reported = true
			EventBus.mic_unavailable.emit(err)
		return
	var db := float(JavaScriptBridge.eval("""
	(function() {
		const m = window._godotMic;
		if (!m) return -999;
		m.analyser.getFloatTimeDomainData(m.buf);
		let sum = 0;
		for (let i = 0; i < m.buf.length; i++) sum += m.buf[i] * m.buf[i];
		const rms = Math.sqrt(sum / m.buf.length);
		return 20 * Math.log10(Math.max(rms, 0.00001));
	})();
	"""))
	if db <= -900.0:
		return
	current_db = db
	EventBus.mic_level_updated.emit(current_db, current_db >= vad_threshold_db)


func _process(delta: float) -> void:
	if OS.has_feature("web"):
		if _web_active:
			_web_poll_accum += delta
			if _web_poll_accum >= 0.1:
				_web_poll_accum = 0.0
				_poll_web_mic()
		return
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

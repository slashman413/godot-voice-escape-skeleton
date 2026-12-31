class_name WebSpeechSTTProvider
extends STTProvider

var _is_listening: bool = false
var _resume_after_silence: bool = false
var _last_lang: String = "zh-TW"
var _js_on_result: Variant = null
var _js_on_status: Variant = null


func _ready() -> void:
	EventBus.silence_challenge_started.connect(_on_silence_started)
	EventBus.silence_challenge_ended.connect(_on_silence_ended)


func _on_silence_started(_d: float, _m: float, _s: Array, _f: Array) -> void:
	if _is_listening:
		_resume_after_silence = true
		stop_listening()


func _on_silence_ended(_success: bool) -> void:
	if _resume_after_silence:
		_resume_after_silence = false
		start_listening(_last_lang)


func is_supported() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("Boolean(window.SpeechRecognition || window.webkitSpeechRecognition)"))


func start_listening(lang: String = "zh-TW") -> bool:
	if not OS.has_feature("web"):
		EventBus.voice_engine_status_changed.emit("語音狀態：桌面版不支援即時辨識，請開選單用模擬語音打字")
		return false
	if not is_supported():
		EventBus.voice_engine_status_changed.emit("語音狀態：此瀏覽器不支援 Web Speech API，請用 Chrome/Edge 或模擬語音打字")
		return false
	if _is_listening:
		return true

	_last_lang = lang
	_is_listening = true
	_js_on_result = JavaScriptBridge.create_callback(_on_js_result)
	_js_on_status = JavaScriptBridge.create_callback(_on_js_status)

	var window := JavaScriptBridge.get_interface("window")
	window._godotSttOnResult = _js_on_result
	window._godotSttOnStatus = _js_on_status

	var js_code := """
	(function() {
		const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
		if (window._godotSpeechRec) { try { window._godotSpeechRec.stop(); } catch (e) {} }
		const rec = new SR();
		rec.lang = '%s';
		rec.continuous = true;
		rec.interimResults = true;
		window._godotSpeechActive = true;
		window._godotSpeechRestarts = 0;
		rec.onstart = () => { if (window._godotSttOnStatus) window._godotSttOnStatus('麥克風監聽中 (%s)'); };
		rec.onresult = (event) => {
			window._godotSpeechRestarts = 0;
			for (let i = event.resultIndex; i < event.results.length; i++) {
				const res = event.results[i];
				const text = res[0] ? res[0].transcript : '';
				if (window._godotSttOnResult) window._godotSttOnResult(text, Boolean(res.isFinal));
			}
		};
		rec.onerror = (event) => {
			const fatal = ['not-allowed', 'service-not-allowed', 'audio-capture'].includes(event.error);
			if (fatal) window._godotSpeechActive = false;
			if (window._godotSttOnStatus) window._godotSttOnStatus((fatal ? 'FATAL:' : '語音錯誤: ') + event.error);
		};
		rec.onend = () => {
			if (!window._godotSpeechActive) {
				if (window._godotSttOnStatus) window._godotSttOnStatus('語音已停止');
				return;
			}
			// Chrome ends recognition on silence; restart with backoff so a
			// persistently failing engine (network/iframe policy) cannot spin.
			window._godotSpeechRestarts = (window._godotSpeechRestarts || 0) + 1;
			if (window._godotSpeechRestarts > 8) {
				window._godotSpeechActive = false;
				if (window._godotSttOnStatus) window._godotSttOnStatus('FATAL:restart-loop');
				return;
			}
			const delay = Math.min(250 * window._godotSpeechRestarts, 2000);
			setTimeout(() => {
				if (window._godotSpeechActive) { try { rec.start(); } catch (e) {} }
			}, delay);
		};
		window._godotSpeechRec = rec;
		rec.start();
	})();
	""" % [lang, lang]

	JavaScriptBridge.eval(js_code)
	return true


func stop_listening() -> void:
	_is_listening = false
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval(
		"window._godotSpeechActive = false; if (window._godotSpeechRec) { try { window._godotSpeechRec.stop(); } catch(e){} }"
	)


func _on_js_result(args: Array) -> void:
	if args.size() >= 2:
		var text := str(args[0]).strip_edges()
		if not text.is_empty():
			transcript_ready.emit(text, bool(args[1]))


func _on_js_status(args: Array) -> void:
	if args.size() < 1:
		return
	var msg := str(args[0])
	if msg.begins_with("FATAL:"):
		_is_listening = false
		var reason := msg.trim_prefix("FATAL:")
		EventBus.voice_engine_status_changed.emit("語音狀態：麥克風不可用（%s），已停止監聽。請允許麥克風權限；若在 itch 內嵌畫面被擋，改全螢幕或外部瀏覽器開啟，或用選單打字唸咒" % reason)
		EventBus.voice_engine_stopped.emit(reason)
	else:
		EventBus.voice_engine_status_changed.emit(msg)

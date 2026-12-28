class_name WebSpeechSTTProvider
extends STTProvider
## Browser-native Speech-to-Text via Web Speech API (Chrome/Edge on HTTPS / GitHub Pages).

var _is_listening: bool = false
var _js_on_result: Variant = null
var _js_on_status: Variant = null


func is_supported() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("Boolean(window.SpeechRecognition || window.webkitSpeechRecognition)"))


func start_listening(lang: String = "zh-TW") -> void:
	if not OS.has_feature("web"):
		EventBus.voice_engine_status_changed.emit("桌面模式請使用下方語音模擬欄（匯出 Web 後啟用瀏覽器語音）")
		return
	if not is_supported():
		EventBus.voice_engine_status_changed.emit("此瀏覽器不支援 Web Speech API（建議使用 Chrome / Edge）")
		return
	if _is_listening:
		return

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
		rec.onstart = () => { if (window._godotSttOnStatus) window._godotSttOnStatus('語音監聽中 (%s)...'); };
		rec.onresult = (event) => {
			for (let i = event.resultIndex; i < event.results.length; i++) {
				const res = event.results[i];
				const text = res[0] ? res[0].transcript : '';
				if (window._godotSttOnResult) window._godotSttOnResult(text, Boolean(res.isFinal));
			}
		};
		rec.onerror = (event) => { if (window._godotSttOnStatus) window._godotSttOnStatus('語音錯誤: ' + event.error); };
		rec.onend = () => {
			if (window._godotSpeechActive) { try { rec.start(); } catch (e) {} }
			else if (window._godotSttOnStatus) { window._godotSttOnStatus('語音已停止'); }
		};
		window._godotSpeechRec = rec;
		rec.start();
	})();
	""" % [lang, lang]

	JavaScriptBridge.eval(js_code)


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
	if args.size() >= 1:
		EventBus.voice_engine_status_changed.emit(str(args[0]))

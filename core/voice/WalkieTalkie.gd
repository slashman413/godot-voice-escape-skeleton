class_name WalkieTalkie
extends Node
## Push-to-talk voice messages for 2-player rooms (max 10 seconds).
##
## Flow: hold the on-screen button -> MediaRecorder (opus/webm where
## available, mp4/AAC on Safari, 24 kbps mono) -> release -> base64,
## split into 16K-char chunks -> existing room relay
## ({cmd:"voice_msg", target:"others"}) -> partner reassembles and
## plays through an <audio> element. 10s at 24 kbps is ~30 KB of
## audio (~40 KB base64, 3 chunks), so no relay change is needed and
## each WebSocket message stays ~16 KB. Nothing is stored anywhere:
## the relay only forwards, exactly like game intents.
##
## Mutual exclusion with spell recognition is the caller's job: this
## node emits busy_changed(true) while requesting/recording/playing
## so main.gd can pause Web Speech STT (otherwise your own voice
## message, or the partner's played through speakers, could trigger
## spells / taboo words) and resume it afterwards.

signal busy_changed(busy: bool)
signal state_changed(state: String)
## Emitted when a partner message has been fully reassembled
## (before playback; also the hook the dual-client test asserts on).
signal message_assembled(from_peer_id: int, mime: String, duration_ms: int, base64_audio: String)

const MAX_RECORD_SEC := 10.0
const MIN_RECORD_MS := 400
const AUDIO_BITRATE := 24000
const CHUNK_CHARS := 16384
## Hard caps on what we accept from the wire, whatever the sender
## claims: 512K base64 chars ~= 384 KB of audio, far above a legit
## 10s/24kbps clip (~40K chars) but bounded against abuse/bugs.
const MAX_BASE64_CHARS := 524288
const MAX_CHUNKS := 32
const MAX_PLAY_QUEUE := 3
const REASSEMBLY_TIMEOUT_MS := 30000

var state: String = "idle"  # idle|requesting|recording|sending|playing

var _msg_counter: int = 0
var _record_started_ms: int = 0
var _pending: Dictionary = {}  # "from:id" -> reassembly entry
var _play_queue: Array[Dictionary] = []
var _js_on_recorded: Variant = null
var _js_on_record_status: Variant = null
var _js_on_play_end: Variant = null


func _ready() -> void:
	NetworkManager.voice_payload_received.connect(handle_payload)


func is_busy() -> bool:
	return state != "idle"


func record_elapsed_sec() -> float:
	if state != "recording" or _record_started_ms <= 0:
		return 0.0
	return float(Time.get_ticks_msec() - _record_started_ms) / 1000.0


func _set_state(next: String) -> void:
	if state == next:
		return
	var was_busy := is_busy()
	state = next
	state_changed.emit(state)
	if is_busy() != was_busy:
		busy_changed.emit(is_busy())


# ------------------------------------------------------------------
# Wire format (pure functions, unit-tested headless)
# ------------------------------------------------------------------

static func is_voice_payload(payload: Dictionary) -> bool:
	return str(payload.get("cmd", "")) == "voice_msg"


## Split one clip into relay payloads. Returns [] when the clip is
## empty or over the size/duration caps (caller must not send).
static func chunk_payloads(base64_audio: String, mime: String, duration_ms: int, msg_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if base64_audio.is_empty() or base64_audio.length() > MAX_BASE64_CHARS:
		return out
	if duration_ms < 0 or duration_ms > int(MAX_RECORD_SEC * 1000.0) + 500:
		return out
	if not _valid_mime(mime):
		return out
	var total := int(ceil(float(base64_audio.length()) / float(CHUNK_CHARS)))
	if total < 1 or total > MAX_CHUNKS:
		return out
	for seq in total:
		out.append({
			"cmd": "voice_msg",
			"id": msg_id,
			"seq": seq,
			"total": total,
			"mime": mime,
			"dur_ms": duration_ms,
			"data": base64_audio.substr(seq * CHUNK_CHARS, CHUNK_CHARS),
		})
	return out


static func _valid_mime(mime: String) -> bool:
	if mime.length() > 64:
		return false
	var re := RegEx.new()
	re.compile("^audio/[A-Za-z0-9.+-]+(;\\s*codecs=\"?[A-Za-z0-9.,+-]+\"?)?$")
	return re.search(mime) != null


# ------------------------------------------------------------------
# Sending
# ------------------------------------------------------------------

## Send an already-recorded clip to the partner. Used by the
## recorder callback and by tests with a fake payload.
func send_voice_message(base64_audio: String, mime: String, duration_ms: int) -> bool:
	if not NetworkManager.is_online() or NetworkManager.connected_peers.size() < 2:
		EventBus.toast_requested.emit("對講機：隊友不在房間，語音未送出", Color.html("#ff4d6d"))
		return false
	_msg_counter += 1
	var msg_id := "%d-%d" % [NetworkManager.local_peer_id, _msg_counter]
	var payloads := chunk_payloads(base64_audio, mime, duration_ms, msg_id)
	if payloads.is_empty():
		EventBus.toast_requested.emit("對講機：語音太長或格式不支援，未送出", Color.html("#ff4d6d"))
		return false
	for payload in payloads:
		if not NetworkManager.send_voice_payload(payload):
			EventBus.toast_requested.emit("對講機：連線中斷，語音未送出", Color.html("#ff4d6d"))
			return false
	EventBus.toast_requested.emit("對講機：已送出 %.1f 秒語音給隊友" % (float(duration_ms) / 1000.0), Color.html("#80ed99"))
	return true


# ------------------------------------------------------------------
# Receiving / reassembly / playback queue
# ------------------------------------------------------------------

func handle_payload(from_peer_id: int, payload: Dictionary) -> void:
	if not is_voice_payload(payload):
		return
	var msg_id := str(payload.get("id", ""))
	var seq := int(payload.get("seq", -1))
	var total := int(payload.get("total", 0))
	var mime := str(payload.get("mime", ""))
	var dur_ms := int(payload.get("dur_ms", 0))
	var data := str(payload.get("data", ""))
	# Validate every field; a buggy/hostile sender must not be able
	# to grow memory or queue unbounded audio.
	if msg_id.is_empty() or msg_id.length() > 32:
		return
	if total < 1 or total > MAX_CHUNKS or seq < 0 or seq >= total:
		return
	if data.is_empty() or data.length() > CHUNK_CHARS:
		return
	if dur_ms < 0 or dur_ms > int(MAX_RECORD_SEC * 1000.0) + 500:
		return
	if not _valid_mime(mime):
		return
	var key := "%d:%s" % [from_peer_id, msg_id]
	var entry: Dictionary = _pending.get(key, {})
	if entry.is_empty():
		if _pending.size() >= 4:
			return
		var parts: Array[String] = []
		parts.resize(total)
		entry = {
			"parts": parts, "total": total, "mime": mime, "dur_ms": dur_ms,
			"received": 0, "chars": 0,
			"deadline_ms": Time.get_ticks_msec() + REASSEMBLY_TIMEOUT_MS,
		}
		_pending[key] = entry
	elif int(entry["total"]) != total or str(entry["mime"]) != mime:
		_pending.erase(key)  # inconsistent stream, drop it
		return
	var parts: Array = entry["parts"]
	if not str(parts[seq]).is_empty():
		return  # duplicate chunk
	entry["chars"] = int(entry["chars"]) + data.length()
	if int(entry["chars"]) > MAX_BASE64_CHARS:
		_pending.erase(key)
		return
	parts[seq] = data
	entry["received"] = int(entry["received"]) + 1
	if int(entry["received"]) < total:
		return
	_pending.erase(key)
	var joined := ""
	for part in parts:
		joined += str(part)
	message_assembled.emit(from_peer_id, mime, dur_ms, joined)
	if _play_queue.size() >= MAX_PLAY_QUEUE:
		EventBus.toast_requested.emit("對講機：語音訊息太多，最新一則已略過", Color.html("#ffd166"))
		return
	_play_queue.append({"mime": mime, "dur_ms": dur_ms, "data": joined})
	_play_next()


func _play_next() -> void:
	# Never play over our own recording (mic would pick it up) or
	# over another clip; the queue drains when we return to idle.
	if state != "idle" or _play_queue.is_empty():
		return
	var clip: Dictionary = _play_queue.pop_front()
	if not OS.has_feature("web"):
		# Desktop/headless: reassembly already verified via signal;
		# there is no <audio> element to play through.
		_play_next()
		return
	_set_state("playing")
	EventBus.toast_requested.emit("對講機：隊友語音播放中（%.1f 秒）" % (float(int(clip["dur_ms"])) / 1000.0), Color.html("#a7c4bc"))
	_js_on_play_end = JavaScriptBridge.create_callback(_on_js_play_end)
	var window := JavaScriptBridge.get_interface("window")
	window._godotWalkieOnPlayEnd = _js_on_play_end
	JavaScriptBridge.eval("""
(function(){
  try {
    var b64 = %s, mime = %s;
    var bin = atob(b64), bytes = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    var url = URL.createObjectURL(new Blob([bytes], {type: mime}));
    var audio = new Audio(url);
    window._godotWalkieAudio = audio;
    var done = function(){ URL.revokeObjectURL(url); if (window._godotWalkieOnPlayEnd) window._godotWalkieOnPlayEnd(); };
    audio.onended = done;
    audio.onerror = done;
    audio.play().catch(done);
  } catch (e) {
    if (window._godotWalkieOnPlayEnd) window._godotWalkieOnPlayEnd();
  }
})()
""" % [JSON.stringify(str(clip["data"])), JSON.stringify(str(clip["mime"]))])


func _on_js_play_end(_args: Array) -> void:
	if state == "playing":
		_set_state("idle")
	_play_next()


# ------------------------------------------------------------------
# Recording (Web MediaRecorder)
# ------------------------------------------------------------------

func start_recording() -> void:
	if state == "requesting" or state == "recording":
		return
	if not NetworkManager.is_online() or NetworkManager.connected_peers.size() < 2:
		EventBus.toast_requested.emit("對講機：先建立／加入房間，等隊友進來才能傳語音", Color.html("#ffd166"))
		return
	if state == "playing":
		EventBus.toast_requested.emit("對講機：隊友語音播放中，播完再說", Color.html("#ffd166"))
		return
	if not OS.has_feature("web"):
		EventBus.toast_requested.emit("對講機：網頁版（Chrome/Edge/Safari）才能錄音傳語音", Color.html("#ffd166"))
		return
	_set_state("requesting")
	_js_on_recorded = JavaScriptBridge.create_callback(_on_js_recorded)
	_js_on_record_status = JavaScriptBridge.create_callback(_on_js_record_status)
	var window := JavaScriptBridge.get_interface("window")
	window._godotWalkieOnRecorded = _js_on_recorded
	window._godotWalkieOnStatus = _js_on_record_status
	JavaScriptBridge.eval(_record_js())


## Release-to-send (send=true) or discard (send=false, e.g. leaving
## the room). Safe to call in any state; a release that lands while
## the mic permission prompt is still up cancels cleanly.
func stop_recording(send: bool = true) -> void:
	if state != "requesting" and state != "recording":
		return
	if not OS.has_feature("web"):
		_set_state("idle")
		return
	_set_state("sending" if send else "idle")
	JavaScriptBridge.eval("""
(function(){
  var w = window._godotWalkie;
  if (!w) return;
  w.discard = %s;
  w.releasePending = true;
  if (w.rec && w.rec.state !== 'inactive') { try { w.rec.stop(); } catch (e) {} }
})()
""" % ["false" if send else "true"])
	if not send:
		_play_next()


func cancel_all() -> void:
	_play_queue.clear()
	_pending.clear()
	if state == "requesting" or state == "recording":
		stop_recording(false)
	elif state == "playing" and OS.has_feature("web"):
		JavaScriptBridge.eval("if (window._godotWalkieAudio) { try { window._godotWalkieAudio.pause(); } catch (e) {} }")
		_set_state("idle")


func _process(_delta: float) -> void:
	# 10s hard cap in GDScript as well as in JS (belt and braces:
	# a throttled background tab may delay the JS timer).
	if state == "recording" and record_elapsed_sec() >= MAX_RECORD_SEC:
		stop_recording(true)
	# Expire half-reassembled messages.
	if not _pending.is_empty():
		var now := Time.get_ticks_msec()
		for key in _pending.keys():
			if now > int(_pending[key]["deadline_ms"]):
				_pending.erase(key)


func _on_js_record_status(args: Array) -> void:
	if args.size() < 1:
		return
	var status := str(args[0])
	if status == "recording":
		_record_started_ms = Time.get_ticks_msec()
		_set_state("recording")
		return
	# Everything else is terminal for this attempt.
	var was_sending := state == "sending"
	_set_state("idle")
	match status:
		"cancelled":
			pass
		"too_short":
			EventBus.toast_requested.emit("對講機：按住說話，放開才送出（太短了）", Color.html("#ffd166"))
		"not-allowed":
			EventBus.toast_requested.emit("對講機：麥克風權限被拒。請在瀏覽器允許麥克風；若在 itch 內嵌畫面被擋，改全螢幕或外部瀏覽器開啟", Color.html("#ff4d6d"))
		"no-device":
			EventBus.toast_requested.emit("對講機：找不到麥克風裝置", Color.html("#ff4d6d"))
		"unsupported":
			EventBus.toast_requested.emit("對講機：此瀏覽器不支援錄音，請用 Chrome/Edge/Safari", Color.html("#ff4d6d"))
		_:
			if was_sending:
				EventBus.toast_requested.emit("對講機：錄音失敗（%s）" % status, Color.html("#ff4d6d"))
	_play_next()


func _on_js_recorded(args: Array) -> void:
	_set_state("idle")
	if args.size() >= 3:
		send_voice_message(str(args[0]), str(args[1]), int(args[2]))
	_play_next()


func _record_js() -> String:
	# WALKIE_JS_BEGIN (extracted by tests for node --check)
	return """
(function(){
  var status = function(s){ if (window._godotWalkieOnStatus) window._godotWalkieOnStatus(s); };
  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia || typeof MediaRecorder === 'undefined') {
    status('unsupported');
    return;
  }
  var w = { stream: null, rec: null, chunks: [], startedAt: 0, timer: 0, discard: false, releasePending: false };
  window._godotWalkie = w;
  navigator.mediaDevices.getUserMedia({
    audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true, channelCount: 1 }
  }).then(function(stream){
    w.stream = stream;
    if (w.releasePending) {
      // Released before the permission prompt resolved: never record.
      stream.getTracks().forEach(function(t){ t.stop(); });
      status('cancelled');
      return;
    }
    var mimes = ['audio/webm;codecs=opus', 'audio/webm', 'audio/mp4', 'audio/ogg;codecs=opus', 'audio/ogg'];
    var mime = '';
    for (var i = 0; i < mimes.length; i++) {
      if (MediaRecorder.isTypeSupported && MediaRecorder.isTypeSupported(mimes[i])) { mime = mimes[i]; break; }
    }
    var rec = null;
    try {
      rec = new MediaRecorder(stream, mime ? { mimeType: mime, audioBitsPerSecond: 24000 } : { audioBitsPerSecond: 24000 });
    } catch (e) {
      try { rec = new MediaRecorder(stream); } catch (e2) { rec = null; }
    }
    if (!rec) {
      stream.getTracks().forEach(function(t){ t.stop(); });
      status('unsupported');
      return;
    }
    w.rec = rec;
    rec.ondataavailable = function(e){ if (e.data && e.data.size > 0) w.chunks.push(e.data); };
    rec.onstop = function(){
      clearTimeout(w.timer);
      stream.getTracks().forEach(function(t){ t.stop(); });
      var durMs = Math.round(performance.now() - w.startedAt);
      if (w.discard) { status('cancelled'); return; }
      if (durMs < 400 || w.chunks.length === 0) { status('too_short'); return; }
      var type = rec.mimeType || mime || 'audio/webm';
      var blob = new Blob(w.chunks, { type: type });
      blob.arrayBuffer().then(function(buf){
        var bytes = new Uint8Array(buf), bin = '', step = 32768;
        for (var i = 0; i < bytes.length; i += step) {
          bin += String.fromCharCode.apply(null, bytes.subarray(i, i + step));
        }
        if (window._godotWalkieOnRecorded) window._godotWalkieOnRecorded(btoa(bin), type, Math.min(durMs, 10000));
      }).catch(function(){ status('encode-error'); });
    };
    rec.onerror = function(){ status('recorder-error'); };
    w.startedAt = performance.now();
    rec.start();
    // 10 second cap: auto-stop and send, same as releasing.
    w.timer = setTimeout(function(){
      if (rec.state !== 'inactive') { try { rec.stop(); } catch (e) {} }
    }, 10000);
    status('recording');
  }).catch(function(err){
    if (err && (err.name === 'NotAllowedError' || err.name === 'SecurityError')) status('not-allowed');
    else if (err && (err.name === 'NotFoundError' || err.name === 'OverconstrainedError')) status('no-device');
    else status('error:' + (err ? err.name : 'unknown'));
  });
})()
"""
	# WALKIE_JS_END

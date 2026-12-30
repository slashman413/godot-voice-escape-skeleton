class_name WebTextInput
extends Node
## Mobile-web text entry fix.
## Godot LineEdit on web draws into the canvas; with
## html/experimental_virtual_keyboard=false (and often even with it, inside
## the itch.io iframe) tapping it never opens the phone keyboard, so the
## spell / keypad inputs were unusable on mobile.
## On touch web devices we intercept the tap and open a real DOM <input>
## overlay instead — native keyboard, IME (注音/拼音) included. Desktop
## and non-web keep the normal LineEdit behaviour untouched.
##
## Options (attach's 4th arg) for code-like inputs such as the room code:
##   inputmode:      "numeric" pops the big phone number pad
##   autocapitalize: "characters" | "off" (default)
##   autocomplete:   e.g. "one-time-code" for codes
##   font_size:      px in the overlay (default 20; room code 36)
##   letter_spacing: em, for grouped-code readability
##   align_center:   bool
##   ok_label:       confirm button text (default 送出)
##   clean:          "room_code" live-cleans typing/paste in JS,
##                   mirroring NetworkManager.clean_room_code

var _edit: LineEdit
var _title: String = "輸入"
var _submit_on_confirm: bool = false
var _options: Dictionary = {}
var _js_callback: JavaScriptObject
var _open: bool = false


static func attach(edit: LineEdit, title: String, submit_on_confirm: bool = false, options: Dictionary = {}) -> WebTextInput:
	var helper := WebTextInput.new()
	helper._edit = edit
	helper._title = title
	helper._submit_on_confirm = submit_on_confirm
	helper._options = options
	edit.add_child(helper)
	edit.virtual_keyboard_enabled = true
	edit.gui_input.connect(helper._on_gui_input)
	return helper


static func is_touch_web() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval(
		"Boolean(window.matchMedia && window.matchMedia('(pointer: coarse)').matches)"))


func _on_gui_input(event: InputEvent) -> void:
	if _open or not is_touch_web():
		return
	var pressed := false
	if event is InputEventScreenTouch and event.pressed:
		pressed = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
	if pressed:
		_edit.accept_event()
		_edit.release_focus()
		open_overlay()


func open_overlay() -> void:
	if _open or not OS.has_feature("web"):
		return
	_open = true
	_js_callback = JavaScriptBridge.create_callback(_on_js_done)
	var window := JavaScriptBridge.get_interface("window")
	window.__ve_text_cb = _js_callback
	var js := """
(function(){
  var opts=%s;
  var old=document.getElementById('ve-text-overlay');
  if(old) old.remove();
  var wrap=document.createElement('div');
  wrap.id='ve-text-overlay';
  wrap.style.cssText='position:fixed;inset:0;z-index:99999;background:rgba(0,0,0,0.72);display:flex;align-items:flex-end;justify-content:center;';
  var box=document.createElement('form');
  box.style.cssText='width:100%%;max-width:560px;background:#141018;border-top:2px solid #8a2b3a;padding:16px 16px 24px;box-sizing:border-box;font-family:sans-serif;';
  var label=document.createElement('div');
  label.textContent=%s;
  label.style.cssText='color:#f4d58d;font-size:18px;margin-bottom:10px;';
  var input=document.createElement('input');
  input.type='text';
  input.value=%s;
  input.placeholder=%s;
  input.autocomplete=opts.autocomplete||'off';
  input.setAttribute('autocapitalize',opts.autocapitalize||'off');
  input.setAttribute('autocorrect','off');
  input.setAttribute('spellcheck','false');
  if(opts.inputmode) input.setAttribute('inputmode',opts.inputmode);
  if(opts.pattern) input.setAttribute('pattern',opts.pattern);
  input.style.cssText='width:100%%;box-sizing:border-box;font-size:'+(opts.font_size||20)+'px;padding:16px 14px;border-radius:10px;border:2px solid #8a6d3b;background:#000;color:#fff;'
    +(opts.align_center?'text-align:center;':'')
    +(opts.letter_spacing?'letter-spacing:'+opts.letter_spacing+'em;font-weight:700;':'');
  // Room-code live cleaning, mirroring NetworkManager.clean_room_code:
  // pasted invite/link -> extract code; typing -> code chars, uppercase.
  function cleanRoom(v){
    var m=v.match(/(?:[?&#]room=|\\/room\\/)([A-Za-z0-9]{4,12})|房號[\\s:：]*([A-Za-z0-9]{4,12})/i);
    if(m) return (m[1]||m[2]).toUpperCase();
    m=v.match(/([0-9]{3})[\\s\\-]([0-9]{3})(?![0-9])/);
    if(m) return m[1]+m[2];
    if(v.length>12||/\\s/.test(v)){
      m=v.match(/(?:^|[^0-9A-Za-z])([0-9]{6})(?![0-9A-Za-z])/);
      if(m) return m[1];
    }
    return v.toUpperCase().replace(/[^A-Z0-9]/g,'').slice(0,12);
  }
  if(opts.clean==='room_code'){
    input.addEventListener('input',function(){
      var c=cleanRoom(input.value);
      if(c!==input.value){ input.value=c; }
    });
  }
  var row=document.createElement('div');
  row.style.cssText='display:flex;gap:10px;margin-top:12px;';
  var ok=document.createElement('button');
  ok.type='submit'; ok.textContent=opts.ok_label||'送出';
  ok.style.cssText='flex:1;font-size:20px;padding:16px;border:0;border-radius:10px;background:#8a2b3a;color:#fff;';
  var cancel=document.createElement('button');
  cancel.type='button'; cancel.textContent='取消';
  cancel.style.cssText='font-size:19px;padding:16px 20px;border:1px solid #555;border-radius:10px;background:#222;color:#ddd;';
  function done(v){ wrap.remove(); if(window.__ve_text_cb) window.__ve_text_cb(v); }
  box.addEventListener('submit',function(e){ e.preventDefault(); done(opts.clean==='room_code'?cleanRoom(input.value):input.value); });
  cancel.addEventListener('click',function(){ done(null); });
  wrap.addEventListener('click',function(e){ if(e.target===wrap) done(null); });
  row.appendChild(ok); row.appendChild(cancel);
  box.appendChild(label); box.appendChild(input); box.appendChild(row);
  wrap.appendChild(box);
  document.body.appendChild(wrap);
  input.focus();
  try{ input.setSelectionRange(input.value.length,input.value.length); }catch(e){}
})();
""" % [JSON.stringify(_options), JSON.stringify(_title), JSON.stringify(_edit.text), JSON.stringify(_edit.placeholder_text)]
	JavaScriptBridge.eval(js)


func _on_js_done(args: Array) -> void:
	_open = false
	if args.is_empty() or args[0] == null:
		return
	var value := str(args[0])
	_edit.text = value
	if _submit_on_confirm:
		_edit.text_submitted.emit(value)

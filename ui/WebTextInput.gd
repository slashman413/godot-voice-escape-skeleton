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

var _edit: LineEdit
var _title: String = "輸入"
var _submit_on_confirm: bool = false
var _js_callback: JavaScriptObject
var _open: bool = false


static func attach(edit: LineEdit, title: String, submit_on_confirm: bool = false) -> WebTextInput:
	var helper := WebTextInput.new()
	helper._edit = edit
	helper._title = title
	helper._submit_on_confirm = submit_on_confirm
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
  var old=document.getElementById('ve-text-overlay');
  if(old) old.remove();
  var wrap=document.createElement('div');
  wrap.id='ve-text-overlay';
  wrap.style.cssText='position:fixed;inset:0;z-index:99999;background:rgba(0,0,0,0.72);display:flex;align-items:flex-end;justify-content:center;';
  var box=document.createElement('form');
  box.style.cssText='width:100%;max-width:560px;background:#141018;border-top:2px solid #8a2b3a;padding:16px 16px 24px;box-sizing:border-box;font-family:sans-serif;';
  var label=document.createElement('div');
  label.textContent=%s;
  label.style.cssText='color:#f4d58d;font-size:18px;margin-bottom:10px;';
  var input=document.createElement('input');
  input.type='text';
  input.value=%s;
  input.placeholder=%s;
  input.autocomplete='off';
  input.setAttribute('autocapitalize','off');
  input.style.cssText='width:100%%;box-sizing:border-box;font-size:20px;padding:14px;border-radius:8px;border:1px solid #555;background:#000;color:#fff;';
  var row=document.createElement('div');
  row.style.cssText='display:flex;gap:10px;margin-top:12px;';
  var ok=document.createElement('button');
  ok.type='submit'; ok.textContent='送出';
  ok.style.cssText='flex:1;font-size:19px;padding:14px;border:0;border-radius:8px;background:#8a2b3a;color:#fff;';
  var cancel=document.createElement('button');
  cancel.type='button'; cancel.textContent='取消';
  cancel.style.cssText='font-size:19px;padding:14px 20px;border:1px solid #555;border-radius:8px;background:#222;color:#ddd;';
  function done(v){ wrap.remove(); if(window.__ve_text_cb) window.__ve_text_cb(v); }
  box.addEventListener('submit',function(e){ e.preventDefault(); done(input.value); });
  cancel.addEventListener('click',function(){ done(null); });
  wrap.addEventListener('click',function(e){ if(e.target===wrap) done(null); });
  row.appendChild(ok); row.appendChild(cancel);
  box.appendChild(label); box.appendChild(input); box.appendChild(row);
  wrap.appendChild(box);
  document.body.appendChild(wrap);
  input.focus();
  input.setSelectionRange(input.value.length,input.value.length);
})();
""" % [JSON.stringify(_title), JSON.stringify(_edit.text), JSON.stringify(_edit.placeholder_text)]
	JavaScriptBridge.eval(js)


func _on_js_done(args: Array) -> void:
	_open = false
	if args.is_empty() or args[0] == null:
		return
	var value := str(args[0])
	_edit.text = value
	if _submit_on_confirm:
		_edit.text_submitted.emit(value)

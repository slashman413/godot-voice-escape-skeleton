class_name TouchScrollContainer
extends ScrollContainer
## Mobile-friendly ScrollContainer for HTML5 Web & desktop.
## Handles both InputEventScreenDrag and left-mouse drag smoothly inside its
## rect without locking child Button visual states; callers can check
## was_just_dragged() in button handlers to ignore clicks after a scroll drag.

const DRAG_THRESHOLD_PX: float = 12.0

var _pressing: bool = false
var _dragging: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_pos: Vector2 = Vector2.ZERO
var _last_drag_end_ms: int = -10000


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll_deadzone = int(DRAG_THRESHOLD_PX)


func was_just_dragged() -> bool:
	return _dragging or (Time.get_ticks_msec() - _last_drag_end_ms) < 180


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed:
			if get_global_rect().has_point(ev.position):
				_pressing = true
				_dragging = false
				_press_pos = ev.position
				_last_pos = ev.position
		else:
			if _dragging:
				_last_drag_end_ms = Time.get_ticks_msec()
			_pressing = false
			_dragging = false
	elif event is InputEventScreenDrag and _pressing:
		var ev := event as InputEventScreenDrag
		_handle_drag(ev.position)
	elif event is InputEventMouseButton:
		var ev := event as InputEventMouseButton
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				if get_global_rect().has_point(ev.position):
					_pressing = true
					_dragging = false
					_press_pos = ev.position
					_last_pos = ev.position
			else:
				if _dragging:
					_last_drag_end_ms = Time.get_ticks_msec()
				_pressing = false
				_dragging = false
	elif event is InputEventMouseMotion and _pressing:
		var ev := event as InputEventMouseMotion
		if (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_handle_drag(ev.position)


func _handle_drag(pos: Vector2) -> void:
	if not _dragging and pos.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
		_dragging = true
	if _dragging:
		var dy := _last_pos.y - pos.y
		scroll_vertical = maxi(0, scroll_vertical + int(round(dy)))
		get_viewport().set_input_as_handled()
	_last_pos = pos

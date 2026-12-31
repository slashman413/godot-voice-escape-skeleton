class_name BagIcon
extends Control
## Vector-drawn backpack icon for the collapsible inventory dock.
## Zero emoji / no raster asset so it renders crisply on every browser.

var is_open: bool = false:
	set(value):
		if is_open != value:
			is_open = value
			queue_redraw()

var has_items: bool = false:
	set(value):
		if has_items != value:
			has_items = value
			queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var accent := Color.html("#ffd166") if is_open else (Color.html("#f4d58d") if has_items else Color(0.68, 0.65, 0.60, 0.85))
	var fill := Color(0.14, 0.11, 0.09, 0.92) if is_open else Color(0.08, 0.07, 0.08, 0.88)
	var w := minf(size.x, size.y)
	var cx := size.x * 0.5
	var cy := size.y * 0.52

	# Top carry handle arch
	draw_arc(Vector2(cx, cy - w * 0.25), w * 0.13, PI, TAU, 16, accent, 2.8, true)

	# Main backpack body
	var body_w := w * 0.58
	var body_h := w * 0.54
	var body := Rect2(cx - body_w * 0.5, cy - body_h * 0.44, body_w, body_h)
	draw_rect(body, fill, true)
	draw_rect(body, accent, false, 2.6)

	# Top flap
	var flap_h := body_h * 0.36
	var flap := Rect2(body.position.x - 2.0, body.position.y, body_w + 4.0, flap_h)
	draw_rect(flap, Color(accent, 0.22 if is_open else 0.12), true)
	draw_rect(flap, accent, false, 2.2)

	# Center brass buckle clasp
	var bw := w * 0.14
	var bh := w * 0.10
	var buckle := Rect2(cx - bw * 0.5, body.position.y + flap_h - bh * 0.45, bw, bh)
	draw_rect(buckle, accent, true)

	# Front lower pocket
	var pw := body_w * 0.62
	var ph := body_h * 0.28
	var pocket := Rect2(cx - pw * 0.5, body.end.y - ph - body_h * 0.10, pw, ph)
	draw_rect(pocket, accent, false, 1.8)

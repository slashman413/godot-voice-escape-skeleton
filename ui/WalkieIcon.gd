class_name WalkieIcon
extends Control
## Vector-drawn walkie-talkie icon for the push-to-talk button.
## No emoji / no raster asset: antenna, body, speaker grille, screen,
## knob and side PTT key are drawn with primitives so it stays crisp
## at any size. State drives the accent colour and signal arcs:
## idle (cream), requesting/sending (amber), recording (red, pulsing
## ring), playing (green, animated arcs), waiting (dim grey).

var state: String = "idle":
	set(value):
		if state != value:
			state = value
			queue_redraw()

var _pulse: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(delta: float) -> void:
	if state in ["recording", "playing", "requesting"]:
		_pulse = fmod(_pulse + delta * 1.6, 1.0)
		queue_redraw()


func _accent() -> Color:
	match state:
		"recording":
			return Color.html("#ff4d5e")
		"playing":
			return Color.html("#7be495")
		"requesting", "sending":
			return Color.html("#ffc857")
		"waiting":
			return Color(0.55, 0.55, 0.58, 0.75)
		_:
			return Color.html("#f4d58d")


func _draw() -> void:
	var accent := _accent()
	var ink := Color.html("#101418")
	if state == "waiting":
		ink = Color(0.16, 0.16, 0.18, 0.8)
	var cx := size.x * 0.5
	# Icon occupies the upper part; the status label sits below it.
	var top := 6.0
	var body_w := 46.0
	var body_h := 62.0
	var body := Rect2(cx - body_w * 0.5, top + 22.0, body_w, body_h)

	# Pulsing ring while recording.
	if state == "recording":
		var r := 34.0 + _pulse * 16.0
		draw_arc(Vector2(cx, body.get_center().y), r, 0.0, TAU, 48,
			Color(accent, 0.55 * (1.0 - _pulse)), 3.0, true)

	# Signal arcs (top-right of the antenna), animated when active.
	var arc_origin := Vector2(cx + 13.0, top + 8.0)
	var arc_alpha := 0.35
	if state in ["recording", "playing"]:
		arc_alpha = 0.45 + 0.55 * absf(sin(_pulse * PI))
	elif state == "waiting":
		arc_alpha = 0.15
	for i in 3:
		var rad := 7.0 + float(i) * 7.0
		draw_arc(arc_origin, rad, -0.9, 0.55, 20,
			Color(accent, arc_alpha * (1.0 - float(i) * 0.22)), 3.2, true)

	# Antenna.
	var ant_base := Vector2(cx - 13.0, body.position.y + 2.0)
	var ant_tip := Vector2(cx - 17.0, top + 2.0)
	draw_line(ant_base, ant_tip, accent, 5.0, true)
	draw_circle(ant_tip, 4.5, accent)

	# Top knob.
	draw_rect(Rect2(cx + 6.0, body.position.y - 7.0, 12.0, 8.0), accent, true)

	# Body with accent outline.
	draw_rect(body, ink, true)
	draw_rect(body, accent, false, 3.5)

	# Side PTT key (left), filled red while recording.
	var ptt := Rect2(body.position.x - 6.0, body.position.y + 14.0, 6.0, 20.0)
	draw_rect(ptt, accent if state == "recording" else Color(accent, 0.55), true)

	# Screen.
	var screen := Rect2(body.position.x + 8.0, body.position.y + 8.0, body_w - 16.0, 14.0)
	draw_rect(screen, Color(accent, 0.28 if state != "waiting" else 0.12), true)
	draw_rect(screen, Color(accent, 0.8), false, 1.6)
	# Channel bars on the screen.
	for i in 4:
		var bh := 3.0 + float(i) * 2.2
		var bx := screen.position.x + 4.0 + float(i) * 6.0
		draw_rect(Rect2(bx, screen.end.y - 2.5 - bh, 3.6, bh), accent, true)

	# Speaker grille: three horizontal slots.
	for i in 3:
		var gy := body.position.y + 32.0 + float(i) * 8.0
		draw_line(Vector2(body.position.x + 9.0, gy),
			Vector2(body.end.x - 9.0, gy), Color(accent, 0.85), 3.4, true)

	# Mic dot.
	draw_circle(Vector2(cx, body.end.y - 6.0), 2.6, accent)

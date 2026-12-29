class_name ScareOverlay
extends Control
## Jump-scare presentation: ghost/corpse sprite walks across, lunges at the
## camera, or stands flickering in the dark. Procedural silhouettes in
## assets/images/ghost_*.png. Can be disabled in the menu (photosensitivity).

var enabled: bool = true
var _black: ColorRect
var _ghost: TextureRect
var _busy: bool = false

const TEXTURES := {
	"walk": "res://assets/images/ghost_figure.png",
	"shadow": "res://assets/images/ghost_figure.png",
	"face": "res://assets/images/ghost_face.png",
	"corpse": "res://assets/images/ghost_corpse.png",
}


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_ghost = TextureRect.new()
	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ghost)
	EventBus.jump_scare_requested.connect(_on_jump_scare)


func _on_jump_scare(kind: String, message: String) -> void:
	if not message.is_empty():
		EventBus.toast_requested.emit(message, Color.html("#ff4d6d"))
	if not enabled or _busy:
		return
	_busy = true
	if kind == "glimpse":
		await _play_glimpse()  # faint figure, no duck/sting/sanity cost
		_busy = false
		return
	await AudioManager.scare_duck_and_wait()  # 2.0s near-silence first
	AudioManager.play_sfx("sting")
	EventBus.scare_triggered.emit(1.0)
	var path: String = TEXTURES.get(kind, TEXTURES["shadow"])
	_ghost.texture = load(path) as Texture2D
	visible = true
	var vp := get_viewport_rect().size
	match kind:
		"walk":
			_ghost.size = Vector2(vp.y * 0.42, vp.y * 0.78)
			_ghost.position = Vector2(-_ghost.size.x, vp.y * 0.16)
			_ghost.modulate = Color(1, 1, 1, 0.92)
			var tw := create_tween()
			tw.tween_property(_ghost, "position:x", vp.x + 40.0, 1.6).set_trans(Tween.TRANS_LINEAR)
			tw.parallel().tween_property(_black, "color:a", 0.35, 0.12)
			tw.parallel().tween_property(_black, "color:a", 0.0, 0.5).set_delay(0.45)
			await tw.finished
		"face":
			_ghost.size = Vector2(vp.y * 0.7, vp.y * 0.95)
			_ghost.pivot_offset = _ghost.size * 0.5
			_ghost.position = (vp - _ghost.size) * 0.5
			_ghost.scale = Vector2(0.55, 0.55)
			_ghost.modulate = Color(1, 1, 1, 0.0)
			var tw := create_tween()
			tw.tween_property(_black, "color:a", 0.85, 0.06)
			tw.tween_property(_black, "color:a", 0.25, 0.05)
			tw.parallel().tween_property(_ghost, "modulate:a", 1.0, 0.08)
			tw.parallel().tween_property(_ghost, "scale", Vector2(1.5, 1.5), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(_black, "color:a", 1.0, 0.07)
			tw.tween_interval(0.28)
			tw.tween_property(_black, "color:a", 0.0, 0.35)
			await tw.finished
			_ghost.scale = Vector2.ONE
		_:  # shadow / corpse: stands there, flickers, gone
			_ghost.size = Vector2(vp.y * 0.45, vp.y * 0.85)
			_ghost.position = Vector2(vp.x * 0.62, vp.y * 0.12)
			_ghost.modulate = Color(0.85, 0.9, 1.0, 0.0)
			var tw := create_tween()
			tw.tween_property(_ghost, "modulate:a", 0.88, 0.14)
			for i in range(5):
				tw.tween_property(_ghost, "modulate:a", 0.25, 0.05)
				tw.tween_property(_ghost, "modulate:a", 0.88, 0.05)
			tw.tween_interval(0.85)
			tw.tween_property(_ghost, "modulate:a", 0.0, 0.22)
			await tw.finished
	visible = false
	_black.color.a = 0.0
	_busy = false


## Ambient dread: a translucent figure stands in the corner of the room
## for a moment. No sting, no silence duck, no sanity cost.
func _play_glimpse() -> void:
	_ghost.texture = load(TEXTURES["shadow"]) as Texture2D
	visible = true
	var vp := get_viewport_rect().size
	_ghost.size = Vector2(vp.y * 0.40, vp.y * 0.78)
	_ghost.position = Vector2(vp.x * randf_range(0.08, 0.78), vp.y * 0.14)
	_ghost.modulate = Color(0.8, 0.85, 1.0, 0.0)
	var tw := create_tween()
	tw.tween_property(_ghost, "modulate:a", 0.42, 0.5)
	tw.tween_interval(randf_range(0.7, 1.3))
	tw.tween_property(_ghost, "modulate:a", 0.0, 0.45)
	await tw.finished
	visible = false

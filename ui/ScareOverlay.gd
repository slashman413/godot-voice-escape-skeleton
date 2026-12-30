class_name ScareOverlay
extends Control
## Jump-scare presentation: ghost/corpse sprite walks across, lunges at the
## camera, or stands flickering in the dark. Procedural sprites in
## assets/images/ghost_*.png (scripts/make_ghost_images.py). The face lunge
## fills the screen with jitter + red/cyan chromatic split; the walk is
## slow and near-opaque so it reads as something physically in the room.
## Can be disabled in the menu (photosensitivity).

var enabled: bool = true
var _black: ColorRect
var _ghost: TextureRect
var _ghost_r: TextureRect  # chromatic-aberration ghosts (face lunge)
var _ghost_c: TextureRect
var _busy: bool = false

const TEXTURES := {
	"walk": "res://assets/images/ghost_figure.png",
	"shadow": "res://assets/images/ghost_figure.png",
	"corpse": "res://assets/images/ghost_corpse.png",
}
## Chang's photo ghost faces, post-processed per pack
## (scripts/process_ghost_faces.py): wet-hair woman = Taiwan old house,
## bandaged corpse = hospital, cracked-mirror woman = manor.
## "face" lunges with the current pack's face; "face_random" picks any.
const PACK_FACES := {
	"taiwan_old_house": "res://assets/images/ghost_face_taiwan.jpg",
	"abandoned_hospital": "res://assets/images/ghost_face_hospital.jpg",
	"occult_manor": "res://assets/images/ghost_face_manor.jpg",
	# Expansion packs reuse the three photo faces, tinted per pack below.
	"abandoned_school": "res://assets/images/ghost_face_taiwan.jpg",
	"midnight_metro": "res://assets/images/ghost_face_hospital.jpg",
	"onsen_ryokan": "res://assets/images/ghost_face_manor.jpg",
}
## Per-pack colour grade so a reused face still belongs to its scene.
const PACK_FACE_TINTS := {
	"abandoned_school": Color(0.82, 0.95, 0.80),
	"midnight_metro": Color(0.78, 0.88, 1.05),
	"onsen_ryokan": Color(1.05, 0.88, 0.78),
}


func _face_texture(kind: String) -> Texture2D:
	if kind == "face_random":
		var paths: Array = PACK_FACES.values()
		return load(str(paths[randi() % paths.size()])) as Texture2D
	var path: String = PACK_FACES.get(GameState.current_pack_id, PACK_FACES["taiwan_old_house"])
	return load(path) as Texture2D


func _make_ghost() -> TextureRect:
	var g := TextureRect.new()
	g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.visible = false
	add_child(g)
	return g


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_ghost_r = _make_ghost()
	_ghost_c = _make_ghost()
	_ghost = _make_ghost()
	EventBus.jump_scare_requested.connect(_on_jump_scare)


func _set_all(texture: Texture2D) -> void:
	for g in [_ghost, _ghost_r, _ghost_c]:
		g.texture = texture
		g.visible = true
	_ghost_r.modulate = Color(1.0, 0.15, 0.2, 0.0)
	_ghost_c.modulate = Color(0.15, 0.85, 1.0, 0.0)


func _hide_all() -> void:
	for g in [_ghost, _ghost_r, _ghost_c]:
		g.visible = false
		g.scale = Vector2.ONE
		g.rotation = 0.0
	visible = false
	_black.color.a = 0.0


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
	if kind in ["face", "face_random"]:
		# face lunge: ghost roar ONLY (Chang: no sting/other sound
		# mixed in — its high scream layer read as a weird high tone)
		AudioManager.play_ghost_voice("roar", -2.0)
	else:
		# walk/shadow/corpse: ghost wail with low groan, no sting —
		# it is in the room with you, not attacking yet
		AudioManager.play_ghost_voice("moan", -6.0)
	EventBus.scare_triggered.emit(1.0)
	if kind in ["face", "face_random"]:
		_set_all(_face_texture(kind))
	else:
		var path: String = TEXTURES.get(kind, TEXTURES["shadow"])
		_set_all(load(path) as Texture2D)
	visible = true
	var vp := get_viewport_rect().size
	match kind:
		"walk":
			# slow, tall, near-opaque: it crosses the room, it does not
			# float through it. Slight vertical bob = footsteps.
			_ghost.size = Vector2(vp.y * 0.55, vp.y * 0.98)
			_ghost.position = Vector2(-_ghost.size.x, vp.y * 0.03)
			_ghost.modulate = Color(1, 1, 1, 0.97)
			var tw := create_tween()
			tw.tween_property(_ghost, "position:x", vp.x + 40.0, 2.6) \
				.set_trans(Tween.TRANS_LINEAR)
			for i in range(6):
				tw.parallel().tween_property(_ghost, "position:y",
					vp.y * 0.03 + (10.0 if i % 2 else -6.0), 0.43)
			tw.parallel().tween_property(_black, "color:a", 0.45, 0.12)
			tw.parallel().tween_property(_black, "color:a", 0.0, 0.8).set_delay(1.6)
			await tw.finished
		"face", "face_random":
			# fills the screen fast, then stays in your face: jitter,
			# head-tilt snap and red/cyan split while it screams.
			_ghost.size = Vector2(vp.y * 0.95, vp.y * 1.30)
			_ghost.pivot_offset = _ghost.size * 0.5
			_ghost.position = (vp - _ghost.size) * 0.5
			_ghost.scale = Vector2(0.35, 0.35)
			var tint: Color = PACK_FACE_TINTS.get(GameState.current_pack_id, Color.WHITE)
			_ghost.modulate = Color(tint.r, tint.g, tint.b, 0.0)
			for g in [_ghost_r, _ghost_c]:
				g.size = _ghost.size
				g.pivot_offset = _ghost.pivot_offset
				g.position = _ghost.position
				g.scale = _ghost.scale
			var tw := create_tween()
			tw.tween_property(_black, "color:a", 0.9, 0.05)
			tw.tween_property(_black, "color:a", 0.30, 0.04)
			for g in [_ghost, _ghost_r, _ghost_c]:
				tw.parallel().tween_property(g, "scale", Vector2(1.85, 1.85), 0.30) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(_ghost, "modulate:a", 1.0, 0.06)
			tw.parallel().tween_property(_ghost_r, "modulate:a", 0.55, 0.10)
			tw.parallel().tween_property(_ghost_c, "modulate:a", 0.55, 0.10)
			# hold in-face: violent jitter + chromatic split + tilt snap
			var centre := _ghost.position
			for i in range(9):
				var j := Vector2(randf_range(-16, 16), randf_range(-12, 12))
				tw.tween_property(_ghost, "position", centre + j, 0.055)
				tw.parallel().tween_property(_ghost_r, "position",
					centre + j + Vector2(-14, 4), 0.055)
				tw.parallel().tween_property(_ghost_c, "position",
					centre + j + Vector2(14, -4), 0.055)
				tw.parallel().tween_property(_ghost, "rotation",
					randf_range(-0.06, 0.06), 0.055)
			tw.tween_property(_black, "color:a", 1.0, 0.06)
			tw.tween_interval(0.30)
			tw.tween_property(_black, "color:a", 0.0, 0.4)
			await tw.finished
		_:  # shadow / corpse: stands there, flickers, drifts closer, gone
			_ghost.size = Vector2(vp.y * 0.52, vp.y * 0.96)
			_ghost.pivot_offset = _ghost.size * 0.5
			_ghost.position = Vector2(vp.x * 0.60, vp.y * 0.03)
			_ghost.modulate = Color(0.9, 0.92, 1.0, 0.0)
			var tw := create_tween()
			tw.tween_property(_ghost, "modulate:a", 0.95, 0.12)
			tw.parallel().tween_property(_ghost, "scale", Vector2(1.18, 1.18), 1.7) \
				.set_trans(Tween.TRANS_LINEAR)
			for i in range(7):
				tw.tween_property(_ghost, "modulate:a", 0.18, 0.045)
				tw.tween_property(_ghost, "modulate:a", 0.95, 0.045)
			tw.tween_interval(0.9)
			tw.tween_property(_ghost, "modulate:a", 0.0, 0.2)
			await tw.finished
	_hide_all()
	_busy = false


## Ambient dread: a translucent figure stands in the corner of the room
## for a moment. No sting, no silence duck, no sanity cost.
func _play_glimpse() -> void:
	AudioManager.play_ghost_voice("moan", -18.0)  # faint wail, far corner
	_ghost.texture = load(TEXTURES["shadow"]) as Texture2D
	_ghost.visible = true
	visible = true
	var vp := get_viewport_rect().size
	_ghost.size = Vector2(vp.y * 0.46, vp.y * 0.90)
	_ghost.position = Vector2(vp.x * randf_range(0.08, 0.74), vp.y * 0.06)
	_ghost.modulate = Color(0.85, 0.88, 1.0, 0.0)
	var tw := create_tween()
	tw.tween_property(_ghost, "modulate:a", 0.58, 0.5)
	tw.tween_interval(randf_range(0.9, 1.6))
	tw.tween_property(_ghost, "modulate:a", 0.0, 0.45)
	await tw.finished
	_hide_all()

extends Node
## Ghost-face pool sim: 6 packs x 3 dedicated faces, every texture loads,
## random picks stay in the current pack's pool and never repeat
## consecutively, and a "face" jump scare actually triggers.
## Run: godot --headless --path <project> res://tests/ghost_faces_sim.tscn
var fails := 0

func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fails += 1

func _ready() -> void:
	seed(413)
	var overlay := ScareOverlay.new()
	add_child(overlay)
	await get_tree().process_frame

	var pools: Dictionary = ScareOverlay.PACK_FACES
	check(pools.size() == 6, "6 packs in PACK_FACES, got %d" % pools.size())
	var all_paths: Array = []
	for pid in pools:
		var pool: Array = pools[pid]
		check(pool.size() == 3, pid + " pool has 3 faces, got %d" % pool.size())
		for path in pool:
			all_paths.append(path)
			check(ResourceLoader.exists(path), path + " exists")
			var tex := load(path) as Texture2D
			check(tex != null and tex.get_width() == 768,
					path + " loads at width 768")
	check(all_paths.size() == 18, "18 faces total, got %d" % all_paths.size())
	var uniq := {}
	for p in all_paths: uniq[p] = true
	check(uniq.size() == 18, "18 unique face paths, got %d" % uniq.size())

	# per pack: 60 picks (alternating face / face_random paths through
	# _face_texture) stay in-pool, cover all 3, never repeat consecutively
	for pid in pools:
		GameState.current_pack_id = pid
		var pool: Array = pools[pid]
		var seen := {}
		var prev := ""
		var in_pool := true
		var no_repeat := true
		for i in range(60):
			var kind := "face" if i % 2 == 0 else "face_random"
			var tex := overlay._face_texture(kind)
			var picked: String = overlay._last_face_path
			if tex == null or picked not in pool: in_pool = false
			if picked == prev: no_repeat = false
			seen[picked] = true
			prev = picked
		check(in_pool, pid + " picks stay in own pool (face+face_random)")
		check(no_repeat, pid + " no consecutive repeat in 60 picks")
		check(seen.size() == 3, pid + " all 3 faces appear, got %d" % seen.size())

	# unknown/external pack falls back to a valid pool, no crash
	GameState.current_pack_id = "some_external_pack"
	check(overlay._pick_face_path() in pools["taiwan_old_house"],
			"unknown pack falls back to taiwan pool")

	# face trigger: emit the real signal, overlay must show a face texture
	GameState.current_pack_id = "abandoned_school"
	overlay.enabled = true
	EventBus.jump_scare_requested.emit("face", "")
	# scare_duck_and_wait holds ~2s of near-silence before the lunge;
	# poll so the check catches the overlay while it is up
	var saw_visible := false
	var waited := 0.0
	while waited < 8.0 and not saw_visible:
		await get_tree().process_frame
		waited += get_process_delta_time()
		saw_visible = overlay.visible and overlay._ghost.texture != null
	check(saw_visible, "face scare overlay visible after trigger")
	check(overlay._ghost.texture != null, "face scare texture set")
	check(overlay._last_face_path in pools["abandoned_school"],
			"triggered face from school pool: " + overlay._last_face_path)
	waited = 0.0
	while waited < 8.0 and overlay._busy:
		await get_tree().process_frame
		waited += get_process_delta_time()
	check(not overlay.visible and not overlay._busy,
			"face scare finishes and hides")

	overlay.queue_free()
	await get_tree().process_frame
	print("GHOST FACES SIM fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)

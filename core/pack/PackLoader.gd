class_name PackLoader
extends RefCounted
## Loads Scenario Packs from either:
## 1) Built-in res://packs/<pack_id>/pack.json (Web & Desktop safe)
## 2) External .zip file via Godot 4 ZIPReader (Desktop FileDialog or Web upload bytes)

const BUILTIN_PACK_IDS: PackedStringArray = PackedStringArray([
	"taiwan_old_house",
	"abandoned_hospital",
	"occult_manor",
])


static func list_builtin_packs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pack_id in BUILTIN_PACK_IDS:
		var json_path := "res://packs/%s/pack.json" % pack_id
		if FileAccess.file_exists(json_path):
			var text := FileAccess.get_file_as_string(json_path)
			var parsed: Variant = JSON.parse_string(text)
			if typeof(parsed) == TYPE_DICTIONARY:
				out.append({
					"id": str(parsed.get("id", pack_id)),
					"title": str(parsed.get("title", pack_id)),
					"subtitle": str(parsed.get("subtitle", "")),
					"source": "builtin",
				})
	return out


static func load_builtin_pack(pack_id: String) -> Dictionary:
	var base_dir := "res://packs/%s" % pack_id
	var json_path := "%s/pack.json" % base_dir
	if not FileAccess.file_exists(json_path):
		push_error("PackLoader: Missing %s" % json_path)
		return {}

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("PackLoader: Invalid JSON in %s" % json_path)
		return {}

	var pack: Dictionary = parsed
	var textures: Dictionary = {}
	for img_rel in _collect_image_paths(pack):
		var full_path := "%s/%s" % [base_dir, img_rel]
		var tex := _load_texture_from_file(full_path)
		if tex != null:
			textures[img_rel] = tex

	pack["_textures"] = textures
	pack["_audio"] = {}
	pack["_source"] = "builtin"
	return pack


static func load_pack_from_zip(zip_path: String) -> Dictionary:
	var reader := ZIPReader.new()
	var err := reader.open(zip_path)
	if err != OK:
		push_error("PackLoader: Failed to open zip %s (%s)" % [zip_path, error_string(err)])
		return {}

	var files := reader.get_files()
	var json_entry := ""
	var prefix := ""
	for f in files:
		if f == "pack.json" or f.ends_with("/pack.json"):
			json_entry = f
			prefix = f.substr(0, f.length() - "pack.json".length())
			break

	if json_entry.is_empty():
		reader.close()
		push_error("PackLoader: No pack.json found inside %s" % zip_path)
		return {}

	var raw_json := reader.read_file(json_entry).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(raw_json)
	if typeof(parsed) != TYPE_DICTIONARY:
		reader.close()
		push_error("PackLoader: Invalid pack.json inside %s" % zip_path)
		return {}

	var pack: Dictionary = parsed
	var textures: Dictionary = {}
	for img_rel in _collect_image_paths(pack):
		var zip_entry := prefix + img_rel
		if reader.file_exists(zip_entry):
			var buf := reader.read_file(zip_entry)
			var tex := _load_texture_from_buffer(buf, img_rel)
			if tex != null:
				textures[img_rel] = tex

	reader.close()
	pack["_textures"] = textures
	pack["_audio"] = {}
	pack["_source"] = "zip:" + zip_path.get_file()
	return pack


static func _collect_image_paths(pack: Dictionary) -> PackedStringArray:
	var paths: Dictionary = {}
	var views: Dictionary = pack.get("views", {})
	for view_id in views.keys():
		var view: Dictionary = views[view_id]
		for key in ["base_image", "alt_image"]:
			var p := str(view.get(key, ""))
			if not p.is_empty():
				paths[p] = true
		for hs in view.get("hotspots", []):
			var cp := str(hs.get("closeup_image", ""))
			if not cp.is_empty():
				paths[cp] = true
	var result := PackedStringArray()
	for k in paths.keys():
		result.append(str(k))
	return result


static func _load_texture_from_file(res_or_abs_path: String) -> Texture2D:
	if ResourceLoader.exists(res_or_abs_path):
		var loaded := ResourceLoader.load(res_or_abs_path)
		if loaded is Texture2D:
			return loaded
	if FileAccess.file_exists(res_or_abs_path):
		var buf := FileAccess.get_file_as_bytes(res_or_abs_path)
		return _load_texture_from_buffer(buf, res_or_abs_path)
	return null


static func _load_texture_from_buffer(buf: PackedByteArray, filename: String) -> Texture2D:
	var img := Image.new()
	var lower := filename.to_lower()
	var err := ERR_FILE_UNRECOGNIZED
	if lower.ends_with(".png"):
		err = img.load_png_from_buffer(buf)
	elif lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
		err = img.load_jpg_from_buffer(buf)
	elif lower.ends_with(".webp"):
		err = img.load_webp_from_buffer(buf)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)

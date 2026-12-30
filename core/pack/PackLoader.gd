class_name PackLoader
extends RefCounted
## Loads Scenario Packs from res://packs/ or external .zip files via ZIPReader.

const BUILTIN_PACK_IDS: Array = [
	"taiwan_old_house",
	"abandoned_hospital",
	"occult_manor",
	"abandoned_school",
	"midnight_metro",
	"onsen_ryokan",
]


static func list_builtin_packs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pack_id in BUILTIN_PACK_IDS:
		var json_path := "res://packs/%s/pack.json" % pack_id
		if FileAccess.file_exists(json_path):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
			if typeof(parsed) == TYPE_DICTIONARY:
				out.append({
					"id": str(parsed.get("id", pack_id)),
					"title": str(parsed.get("title", pack_id)),
					"subtitle": str(parsed.get("subtitle", "")),
				})
	return out


static func load_builtin_pack(pack_id: String) -> Dictionary:
	var base_dir := "res://packs/%s" % pack_id
	var json_path := "%s/pack.json" % base_dir
	if not FileAccess.file_exists(json_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}

	var pack: Dictionary = parsed
	var textures: Dictionary = {}
	for img_rel in _collect_image_paths(pack):
		var tex := _load_texture_from_file("%s/%s" % [base_dir, img_rel])
		if tex != null:
			textures[img_rel] = tex
	pack["_textures"] = textures
	pack["_audio"] = {}
	pack["_source"] = "builtin"
	return pack


static func load_pack_from_zip(zip_path: String) -> Dictionary:
	var reader := ZIPReader.new()
	if reader.open(zip_path) != OK:
		return {}

	var json_entry := ""
	var prefix := ""
	for f in reader.get_files():
		if f == "pack.json" or f.ends_with("/pack.json"):
			json_entry = f
			prefix = f.substr(0, f.length() - "pack.json".length())
			break

	if json_entry.is_empty():
		reader.close()
		return {}

	var parsed: Variant = JSON.parse_string(reader.read_file(json_entry).get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		reader.close()
		return {}

	var pack: Dictionary = parsed
	var textures: Dictionary = {}
	for img_rel in _collect_image_paths(pack):
		var zip_entry := prefix + img_rel
		if reader.file_exists(zip_entry):
			var tex := _load_texture_from_buffer(reader.read_file(zip_entry), img_rel)
			if tex != null:
				textures[img_rel] = tex
	reader.close()
	pack["_textures"] = textures
	pack["_audio"] = {}
	pack["_source"] = "zip:" + zip_path.get_file()
	return pack


static func _collect_image_paths(pack: Dictionary) -> PackedStringArray:
	var paths: Dictionary = {}
	for view in pack.get("views", {}).values():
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


static func _load_texture_from_file(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path)
		if loaded is Texture2D:
			return loaded
	if FileAccess.file_exists(path):
		return _load_texture_from_buffer(FileAccess.get_file_as_bytes(path), path)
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

extends RefCounted
class_name CampaignSaveRepository
## Two generations in the same directory. One writer per profile.

const SCHEMA := 1
const MAX_BYTES := 256 * 1024
const MAX_GENERATION := 2_000_000_000

var directory: String

func _init(path := "user://campaign") -> void:
	directory = path

func inspect() -> Dictionary:
	var newest := {}
	var invalid := 0
	for slot in 2:
		var candidate := _read(_path(slot))
		match candidate.error:
			OK:
				if newest.is_empty() or candidate.generation > newest.generation:
					newest = candidate
			ERR_FILE_NOT_FOUND:
				continue
			ERR_UNAVAILABLE:
				return {"error": ERR_UNAVAILABLE}
			ERR_FILE_CORRUPT:
				invalid += 1
			_:
				return candidate
	if newest.is_empty():
		return {"error": ERR_FILE_CORRUPT if invalid else ERR_FILE_NOT_FOUND}
	newest["recovered"] = invalid > 0
	return newest

func write_snapshot(data: Dictionary, replace_corrupt := false) -> Error:
	var current := inspect()
	if current.error != OK and current.error != ERR_FILE_NOT_FOUND:
		if current.error != ERR_FILE_CORRUPT or not replace_corrupt:
			return current.error
	var generation := int(current.get("generation", 0)) + 1
	if generation > MAX_GENERATION:
		return ERR_OUT_OF_MEMORY
	var err := DirAccess.make_dir_recursive_absolute(directory)
	if err != OK:
		return err
	var final_path := _path(generation % 2)
	var temp := final_path + ".tmp"
	var payload := JSON.stringify(data)
	var body := JSON.stringify({
		"schema": SCHEMA,
		"generation": generation,
		"payload": payload,
		"sha256": ("%d\n%d\n%s" % [SCHEMA, generation, payload]).sha256_text(),
	})
	if body.to_utf8_buffer().size() > MAX_BYTES:
		return ERR_INVALID_DATA
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(body)
	file.flush()
	err = file.get_error()
	file.close()
	if err != OK:
		return err
	var verified := _read(temp)
	if verified.error != OK or verified.generation != generation:
		return ERR_FILE_CORRUPT
	return DirAccess.rename_absolute(temp, final_path)

func _path(slot: int) -> String:
	return directory.path_join("slot-%d.json" % slot)

func _integer(value: Variant, maximum: int) -> bool:
	return (value is float or value is int) and value >= 1 and value <= maximum and value == int(value)

func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": FileAccess.get_open_error()}
	if file.get_length() > MAX_BYTES:
		return {"error": ERR_FILE_CORRUPT}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {"error": ERR_FILE_CORRUPT}
	var root: Variant = parser.data
	if not root is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	var schema: Variant = root.get("schema")
	var generation: Variant = root.get("generation")
	var payload: Variant = root.get("payload")
	var digest: Variant = root.get("sha256")
	if not _integer(schema, MAX_GENERATION) or not _integer(generation, MAX_GENERATION) or not payload is String or not digest is String:
		return {"error": ERR_FILE_CORRUPT}
	if ("%d\n%d\n%s" % [schema, generation, payload]).sha256_text() != digest:
		return {"error": ERR_FILE_CORRUPT}
	if int(schema) != SCHEMA:
		return {"error": ERR_UNAVAILABLE}
	if parser.parse(payload) != OK:
		return {"error": ERR_FILE_CORRUPT}
	var data: Variant = parser.data
	if not data is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "generation": int(generation), "data": data}

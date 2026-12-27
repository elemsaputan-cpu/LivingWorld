extends Node
## Versioned JSON saves. Any node in the "persist" group that implements
## save_id(), get_save_data() and apply_save_data() is included.

const SAVE_VERSION := 1
const DEFAULT_PATH := "user://save_slot_1.json"
const BACKUP_SUFFIX := ".bak"


func save_game(path: String = DEFAULT_PATH) -> bool:
	if not NetSession.is_authority():
		return false
	var sections := {}
	for node in get_tree().get_nodes_in_group("persist"):
		sections[node.save_id()] = node.get_save_data()
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_warning("Cannot write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify({"version": SAVE_VERSION, "sections": sections}))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		return false
	# Keep the previous good save; never back up a damaged one.
	var previous := _read_sections(path)
	if not previous.is_empty() and _sections_valid(previous):
		DirAccess.copy_absolute(path, path + BACKUP_SUFFIX)
	return DirAccess.rename_absolute(temp_path, path) == OK


func load_game(path: String = DEFAULT_PATH) -> bool:
	if not NetSession.is_authority():
		return false
	var sections := _read_sections(path)
	if sections.is_empty() or not _sections_valid(sections):
		sections = _read_sections(path + BACKUP_SUFFIX)
	if sections.is_empty() or not _sections_valid(sections):
		return false
	for node in get_tree().get_nodes_in_group("persist"):
		var data: Variant = sections.get(node.save_id())
		if data is Dictionary:
			node.apply_save_data(data)
	# Systems that depend on several sections reconnect them afterwards.
	for node in get_tree().get_nodes_in_group("persist"):
		if node.has_method("after_load"):
			node.after_load()
	return true


## Every system checks its own section before anything is applied.
func _sections_valid(sections: Dictionary) -> bool:
	for node in get_tree().get_nodes_in_group("persist"):
		if node.has_method("validate_save_data"):
			var data: Variant = sections.get(node.save_id())
			if data is Dictionary and not node.validate_save_data(data):
				return false
	return true


## Returns an empty dictionary for a missing, damaged or unsupported file.
func _read_sections(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var content: Variant = json.data
	if not content is Dictionary:
		return {}
	var version: Variant = content.get("version")
	if not (version is float or version is int):
		return {}
	if version < 1 or version > SAVE_VERSION:
		return {}
	var sections: Variant = content.get("sections")
	if not sections is Dictionary:
		return {}
	return sections

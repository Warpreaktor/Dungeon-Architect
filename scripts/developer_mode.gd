class_name DeveloperMode
extends RefCounted

const SETTINGS_PATH: String = "user://editor_state.cfg"
const SECTION: String = "developer"
const LOADOUT_SECTION: String = "developer_loadouts"


static func is_available() -> bool:
	return OS.has_feature("editor")


static func is_enabled() -> bool:
	if not is_available():
		return false
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return false
	return bool(config.get_value(SECTION, "enabled", false))


static func set_enabled(enabled: bool) -> bool:
	if not is_available():
		return false
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(SECTION, "enabled", enabled)
	return config.save(SETTINGS_PATH) == OK


static func _loadout_key(map_id: String, party_ids: Array[String]) -> String:
	return "%s__%s" % [map_id, "_".join(party_ids)]


static func loadout_snapshot(snapshot: Dictionary, party_ids: Array[String]) -> Dictionary:
	var members: Variant = snapshot.get("active_heroes")
	var fallen: Variant = snapshot.get("fallen_heroes")
	if not members is Array or not fallen is Array or not fallen.is_empty() or members.size() != party_ids.size():
		return {}
	for index in party_ids.size():
		if not members[index] is Dictionary or members[index].get("hero_id") != party_ids[index]:
			return {}
	var result := snapshot.duplicate(true)
	result["inventory_member_index"] = -1
	return result


static func loadout(map_id: String, party_ids: Array[String]) -> Dictionary:
	if not is_enabled() or map_id.is_empty():
		return {}
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return {}
	var value: Variant = config.get_value(LOADOUT_SECTION, _loadout_key(map_id, party_ids), {})
	return loadout_snapshot(value, party_ids) if value is Dictionary else {}


static func save_loadout(map_id: String, party_ids: Array[String], snapshot: Dictionary) -> bool:
	if not is_enabled() or map_id.is_empty() or snapshot.is_empty():
		return false
	var normalized := loadout_snapshot(snapshot, party_ids)
	if normalized.is_empty():
		return false
	var config := ConfigFile.new()
	var error := config.load(SETTINGS_PATH)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		return false
	config.set_value(LOADOUT_SECTION, _loadout_key(map_id, party_ids), normalized)
	return config.save(SETTINGS_PATH) == OK

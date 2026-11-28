class_name BattleEnvironmentCatalog
extends RefCounted

const DIRECTORY := "res://battle_environments"
const DEFAULT_ID := "crypt"
const DEFAULT_PROFILE: BattleEnvironmentProfile = preload("res://battle_environments/crypt.tres")


static func list_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in ResourceCatalog.list_ids(DIRECTORY):
		if _load_profile(id) != null:
			ids.append(id)
	return ids


static func get_profile(id: String = DEFAULT_ID) -> BattleEnvironmentProfile:
	var profile := _load_profile(id)
	return profile if profile != null else DEFAULT_PROFILE


static func _load_profile(id: String) -> BattleEnvironmentProfile:
	var profile := ResourceCatalog.load_by_id(DIRECTORY, id) as BattleEnvironmentProfile
	return profile if profile != null and profile.environment_id == id and profile.is_valid() else null

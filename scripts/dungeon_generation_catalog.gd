class_name DungeonGenerationCatalog
extends RefCounted

const DIRECTORY := "res://data/dungeon_generation"
const DEFAULT_PROFILE_ID := "catacombs"


static func list_ids() -> Array[String]:
	var ids: Array[String] = []
	for profile_id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(profile_id) != null:
			ids.append(profile_id)
	return ids


static func definition(profile_id: String) -> DungeonGenerationProfile:
	var profile := ResourceCatalog.load_by_id(DIRECTORY, profile_id) as DungeonGenerationProfile
	return profile if profile != null and profile.validation_error().is_empty() else null

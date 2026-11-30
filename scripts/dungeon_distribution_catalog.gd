class_name DungeonDistributionCatalog
extends RefCounted

const DIRECTORY := "res://data/dungeon_distribution"
const DEFAULT_PROFILE_ID := "uniform"


static func list_ids() -> Array[String]:
	var ids: Array[String] = []
	for profile_id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(profile_id) != null:
			ids.append(profile_id)
	ids.sort_custom(_profile_precedes)
	return ids


static func definition(profile_id: String) -> DungeonDistributionProfile:
	var profile := ResourceCatalog.load_by_id(DIRECTORY, profile_id) as DungeonDistributionProfile
	return profile if profile != null and profile.profile_id == profile_id and profile.validation_error().is_empty() else null


static func _profile_precedes(left: String, right: String) -> bool:
	var left_profile := definition(left)
	var right_profile := definition(right)
	return left < right if left_profile.sort_order == right_profile.sort_order else left_profile.sort_order < right_profile.sort_order

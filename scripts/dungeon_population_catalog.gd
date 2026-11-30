class_name DungeonPopulationCatalog
extends RefCounted

const DIRECTORY := "res://data/dungeon_population"
const DEFAULT_PROFILE_ID := "restless"


static func list_ids() -> Array[String]:
	var ids: Array[String] = []
	for profile_id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(profile_id) != null:
			ids.append(profile_id)
	ids.sort_custom(_profile_precedes)
	return ids


static func _profile_precedes(left: String, right: String) -> bool:
	var left_profile := definition(left)
	var right_profile := definition(right)
	return left < right if left_profile.sort_order == right_profile.sort_order else left_profile.sort_order < right_profile.sort_order


static func definition(profile_id: String) -> DungeonPopulationProfile:
	var profile := ResourceCatalog.load_by_id(DIRECTORY, profile_id) as DungeonPopulationProfile
	return profile if profile != null and profile.profile_id == profile_id and profile.validation_error().is_empty() else null


static func is_eligible(monster_id: String) -> bool:
	return MonsterCatalog.has(monster_id) and not MonsterCatalog.is_bond_companion(monster_id)


static func requires_permission(monster_id: String) -> bool:
	var monster := MonsterCatalog.definition(monster_id)
	return monster == null or monster.rank != MonsterDefinition.Rank.COMMON or monster.population_requires_permission or MonsterCatalog.is_exclusive_encounter(monster)


static func default_monster_weights() -> Dictionary:
	var weights := {}
	for monster_id in MonsterCatalog.list_placeable_ids():
		var monster := MonsterCatalog.definition(monster_id)
		if not requires_permission(monster_id) and is_finite(monster.population_weight) and monster.population_weight > 0.0:
			weights[monster_id] = monster.population_weight
	return weights

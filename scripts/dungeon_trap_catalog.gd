class_name DungeonTrapCatalog
extends RefCounted

const DIRECTORY := "res://data/dungeon_traps"
const DEFAULT_PROFILE_ID := "cunning_traps"


static func list_ids() -> Array[String]:
	var ids: Array[String] = []
	for profile_id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(profile_id) != null:
			ids.append(profile_id)
	ids.sort_custom(_profile_precedes)
	return ids


static func definition(profile_id: String) -> DungeonTrapProfile:
	var profile := ResourceCatalog.load_by_id(DIRECTORY, profile_id) as DungeonTrapProfile
	return profile if profile != null and profile.profile_id == profile_id and profile.validation_error().is_empty() else null


static func _profile_precedes(left: String, right: String) -> bool:
	var left_profile := definition(left)
	var right_profile := definition(right)
	return left < right if left_profile.sort_order == right_profile.sort_order else left_profile.sort_order < right_profile.sort_order


static func supports_definition(trap: TrapDefinition) -> bool:
	return trap != null and trap.generation_placement_supported and not trap.blocks_path \
		and trap.trap_id != SlidingPlates.TRIGGER \
		and trap.placement in ["floor", "door", "edge"] \
		and trap.placement_constraint in ["any", "narrow_passage"] \
		and is_finite(trap.generation_weight) and trap.generation_weight >= 0.0


static func is_eligible(trap_id: String) -> bool:
	return supports_definition(TrapCatalog.definition(trap_id))


static func eligible_trap_ids(placement: String = "") -> Array[String]:
	var ids: Array[String] = []
	for trap_id in TrapCatalog.list_ids(placement):
		if is_eligible(trap_id):
			ids.append(trap_id)
	return ids


static func default_trap_weights() -> Dictionary:
	var weights := {}
	for trap_id in eligible_trap_ids():
		weights[trap_id] = TrapCatalog.definition(trap_id).generation_weight
	return weights

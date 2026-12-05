class_name DungeonTrapPatternCatalog
extends RefCounted

const DIRECTORY := "res://data/dungeon_trap_patterns"


static func definition(pattern_id: String) -> DungeonTrapPattern:
	var pattern := ResourceCatalog.load_by_id(DIRECTORY, pattern_id) as DungeonTrapPattern
	return pattern if pattern != null and pattern.pattern_id == pattern_id and pattern.is_valid() else null


static func list_ids() -> Array[String]:
	return ResourceCatalog.list_ids(DIRECTORY).filter(func(id: String) -> bool: return definition(id) != null)


static func default_weights() -> Dictionary:
	var weights := {}
	for id in list_ids():
		weights[id] = definition(id).default_weight
	return weights

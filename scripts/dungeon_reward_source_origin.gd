class_name DungeonRewardSourceOrigin
extends RefCounted

const KEY := "reward_source_origin"
const AUTHOR := "author"
const EDITOR := "editor"
const SESSION := "session"


static func of(entity: Dictionary) -> String:
	var source := DungeonRewardSourceCatalog.for_entity(entity)
	if source == null or source.placement_weight <= 0.0:
		return ""
	var value: Variant = entity.get("properties", {}).get(KEY)
	return value if value is String and value in [EDITOR, SESSION] else AUTHOR


static func is_replaceable(entity: Dictionary) -> bool:
	return of(entity) == EDITOR and DungeonReachability.key_rewards(entity).is_empty()


static func protect(entity: Dictionary) -> void:
	if entity.get("properties", {}).get(KEY) == EDITOR and of(entity) == EDITOR:
		entity["properties"].erase(KEY)

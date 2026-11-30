class_name MonsterPopulationOrigin
extends RefCounted

const KEY := "population_origin"
const AUTHOR := "author"
const EDITOR := "editor"
const SESSION := "session"


static func of(entity: Dictionary) -> String:
	if entity.get("type") != "monster":
		return ""
	var value: Variant = entity.get("properties", {}).get(KEY)
	if value is String and value in [EDITOR, SESSION]:
		return value
	return AUTHOR


static func is_replaceable(entity: Dictionary) -> bool:
	return of(entity) == EDITOR


static func protect(entity: Dictionary) -> void:
	if is_replaceable(entity):
		entity["properties"].erase(KEY)

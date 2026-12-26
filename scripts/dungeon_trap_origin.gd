class_name DungeonTrapOrigin
extends RefCounted

const KEY := "trap_origin"
const AUTHOR := "author"
const EDITOR := "editor"
const SESSION := "session"


static func of(entity: Dictionary) -> String:
	if entity.get("type") == SlidingPlates.TRIGGER:
		return AUTHOR
	var properties := _trap_properties(entity)
	if properties.is_empty():
		return AUTHOR if entity.get("type") in ["trap", "edge_trap"] else ""
	var value: Variant = properties.get(KEY)
	return value if value is String and value in [EDITOR, SESSION] else AUTHOR


static func _trap_properties(entity: Dictionary) -> Dictionary:
	var properties: Variant = entity.get("properties", {})
	if not properties is Dictionary:
		return {}
	if entity.get("type") in ["trap", "edge_trap"]:
		return properties
	if entity.get("type") == "door":
		var attachment: Variant = properties.get("trap")
		if attachment is Dictionary and not attachment.is_empty():
			return attachment
	return {}


static func properties_for(trap_id: String, origin: String = AUTHOR) -> Dictionary:
	var properties := {"trap_id": trap_id}
	if origin in [EDITOR, SESSION]:
		properties[KEY] = origin
	return properties


static func is_replaceable(entity: Dictionary) -> bool:
	return of(entity) == EDITOR


static func protect(entity: Dictionary) -> void:
	if is_replaceable(entity):
		_trap_properties(entity).erase(KEY)


static func without_session(entities: Array) -> Array:
	var retained: Array = []
	for entity: Dictionary in entities:
		if of(entity) != SESSION:
			retained.append(entity)
		elif entity.get("type") == "door":
			var copy := entity.duplicate(true)
			copy.properties.erase("trap")
			retained.append(copy)
	return retained

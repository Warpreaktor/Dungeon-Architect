@tool
class_name AdventureLocationDefinition
extends Resource

@export var location_id: String
@export var display_name: String
@export var theme_ids: Array[String] = []
@export var illustration: Texture2D:
	set(value):
		if illustration == value:
			return
		illustration = value
		emit_changed()


func is_valid() -> bool:
	if not ResourceCatalog.is_valid_id(location_id) or display_name.strip_edges().is_empty() or theme_ids.is_empty():
		return false
	var seen := {}
	for theme_id in theme_ids:
		if not ResourceCatalog.is_valid_id(theme_id) or seen.has(theme_id):
			return false
		seen[theme_id] = true
	return true

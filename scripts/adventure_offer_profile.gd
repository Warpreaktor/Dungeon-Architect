class_name AdventureOfferProfile
extends Resource

@export var architecture_ids: Array[String] = []
@export var floor_style_ids: Array[String] = []
@export var wall_style_ids: Array[String] = []


func is_valid() -> bool:
	if architecture_ids.is_empty() or floor_style_ids.is_empty() or wall_style_ids.is_empty():
		return false
	var seen := {}
	for id in architecture_ids:
		if seen.has(id) or DungeonGenerationCatalog.definition(id) == null:
			return false
		seen[id] = true
	seen.clear()
	for id in theme_ids:
		if seen.has(id) or not ResourceCatalog.is_valid_id(id):
			return false
		seen[id] = true
	return true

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
	return _valid_styles("floor", floor_style_ids) and _valid_styles("wall", wall_style_ids)


static func _valid_styles(kind: String, ids: Array[String]) -> bool:
	var seen := {}
	for id in ids:
		var style := TerrainStyleCatalog.definition(id)
		if seen.has(id) or style == null or style.terrain_kind != kind:
			return false
		seen[id] = true
	return true

class_name AdventureThemeMaterials
extends Resource

@export var floor_style_id: String
@export var wall_style_id: String
@export_range(1, 1000, 1, "or_greater") var weight: int = 1


func is_available() -> bool:
	if weight <= 0:
		return false
	var floor_style := TerrainStyleCatalog.definition(floor_style_id)
	var wall_style := TerrainStyleCatalog.definition(wall_style_id)
	return floor_style != null and floor_style.terrain_kind == "floor" and wall_style != null and wall_style.terrain_kind == "wall"

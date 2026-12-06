class_name AdventureThemeDefinition
extends Resource

@export var theme_id: String
@export var display_name: String
@export var enabled: bool = true
@export_range(1, 1000, 1, "or_greater") var weight: int = 1
@export var architecture_ids: Array[String] = []
@export var material_sets: Array[AdventureThemeMaterials] = []
@export var semantic_tags: Array[String] = []
@export var name_word_ids: Array[String] = []


func is_valid() -> bool:
	if not ResourceCatalog.is_valid_id(theme_id) or display_name.strip_edges().is_empty() or weight <= 0:
		return false
	if not _valid_ids(architecture_ids) or not _valid_ids(semantic_tags) or not _valid_ids(name_word_ids):
		return false
	if enabled and material_sets.is_empty():
		return false
	var seen := {}
	for materials in material_sets:
		if materials == null or materials.weight <= 0 or not ResourceCatalog.is_valid_id(materials.floor_style_id) or not ResourceCatalog.is_valid_id(materials.wall_style_id):
			return false
		var key := [materials.floor_style_id, materials.wall_style_id]
		if seen.has(key):
			return false
		seen[key] = true
	return true


func supports_architecture(architecture_id: String) -> bool:
	return DungeonGenerationCatalog.definition(architecture_id) != null and (architecture_ids.is_empty() or architecture_ids.has(architecture_id))


func available_material_sets() -> Array[AdventureThemeMaterials]:
	var result: Array[AdventureThemeMaterials] = []
	if not enabled or not is_valid():
		return result
	for materials in material_sets:
		if materials.is_available():
			result.append(materials)
	return result


static func _valid_ids(ids: Array[String]) -> bool:
	var seen := {}
	for id in ids:
		if not ResourceCatalog.is_valid_id(id) or seen.has(id):
			return false
		seen[id] = true
	return true

class_name AdventureThemeCatalog
extends RefCounted

const DIRECTORY := "res://data/adventure_themes"
const DEFAULT_ID := "stone_dungeon"


static func definition(theme_id: String) -> AdventureThemeDefinition:
	var theme := ResourceCatalog.load_by_id(DIRECTORY, theme_id) as AdventureThemeDefinition
	return theme if theme != null and theme.theme_id == theme_id and theme.is_valid() else null


static func list_ids() -> Array[String]:
	var result: Array[String] = []
	for id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(id) != null:
			result.append(id)
	return result


static func available_themes(architecture_id: String, allowed_ids: Array[String] = []) -> Array[AdventureThemeDefinition]:
	var result: Array[AdventureThemeDefinition] = []
	for id in list_ids():
		if not allowed_ids.is_empty() and not allowed_ids.has(id):
			continue
		var theme := definition(id)
		if theme.supports_architecture(architecture_id) and not theme.available_material_sets().is_empty():
			result.append(theme)
	return result


static func resolve_theme(theme_id: String, architecture_id: String) -> AdventureThemeDefinition:
	var fallback: AdventureThemeDefinition
	for theme in available_themes(architecture_id):
		if theme.theme_id == theme_id:
			return theme
		if fallback == null or theme.theme_id == DEFAULT_ID:
			fallback = theme
	return fallback


static func resolve_materials(theme_id: String, architecture_id: String, floor_style_id: String = "", wall_style_id: String = "") -> Dictionary:
	var theme := resolve_theme(theme_id, architecture_id)
	if theme == null:
		return {}
	var selected: AdventureThemeMaterials
	for materials in theme.available_material_sets():
		if theme.theme_id == theme_id and materials.floor_style_id == floor_style_id and materials.wall_style_id == wall_style_id:
			selected = materials
			break
		if selected == null or materials.weight > selected.weight:
			selected = materials
	if selected == null:
		return {}
	return {"theme_id": theme.theme_id, "floor_style_id": selected.floor_style_id, "wall_style_id": selected.wall_style_id}


static func choose_materials(themes: Array[AdventureThemeDefinition], theme_rng: RandomNumberGenerator, material_rng: RandomNumberGenerator) -> Dictionary:
	if themes.is_empty():
		return {}
	var theme_weights := PackedFloat32Array()
	for theme in themes:
		theme_weights.append(theme.weight)
	var selected := themes[theme_rng.rand_weighted(theme_weights)]
	var sets := selected.available_material_sets()
	if sets.is_empty():
		return {}
	var material_weights := PackedFloat32Array()
	for materials in sets:
		material_weights.append(materials.weight)
	var pair := sets[material_rng.rand_weighted(material_weights)]
	return {"theme_id": selected.theme_id, "floor_style_id": pair.floor_style_id, "wall_style_id": pair.wall_style_id}

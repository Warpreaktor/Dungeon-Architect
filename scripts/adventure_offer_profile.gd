class_name AdventureOfferProfile
extends Resource

@export var architecture_ids: Array[String] = []
@export var theme_ids: Array[String] = []
@export var name_locale: String = AdventureNameGenerator.DEFAULT_LOCALE
@export_range(1, 4096, 1) var multi_zone_min_area: int = 1
@export_range(1, 4096, 1) var zone_area_per_extra: int = 1
@export_range(1, AdventureThemeZones.MAX_ZONES, 1) var max_zones: int = 1


func is_valid() -> bool:
	if architecture_ids.is_empty() or multi_zone_min_area < 1 or zone_area_per_extra < 1 or max_zones < 1 or max_zones > AdventureThemeZones.MAX_ZONES:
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


func zone_count(size: Vector2i) -> int:
	var area := size.x * size.y
	if area < multi_zone_min_area:
		return 1
	@warning_ignore("integer_division")
	return mini(max_zones, 2 + (area - multi_zone_min_area) / zone_area_per_extra)

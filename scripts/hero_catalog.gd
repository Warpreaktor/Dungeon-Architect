class_name HeroCatalog
extends RefCounted

const DEFAULT_HERO_ID: String = "varg"
const HERO_DIRECTORY: String = "res://heroes"


static func list_ids() -> Array[String]:
	var result: Array[String] = []
	for hero_id in ResourceCatalog.list_ids(HERO_DIRECTORY):
		if has(hero_id):
			result.append(hero_id)
	return result


static func has(hero_id: String) -> bool:
	var hero := ResourceCatalog.load_by_id(HERO_DIRECTORY, hero_id) as HeroDefinition
	return hero != null and hero.validation_error().is_empty()


static func get_hero(hero_id: String) -> HeroDefinition:
	var hero: HeroDefinition = ResourceCatalog.load_by_id(HERO_DIRECTORY, hero_id) as HeroDefinition
	if hero != null:
		return hero if hero.validation_error().is_empty() else null
	var fallback := ResourceCatalog.load_by_id(HERO_DIRECTORY, DEFAULT_HERO_ID) as HeroDefinition
	return fallback if fallback != null and fallback.validation_error().is_empty() else null

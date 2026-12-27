class_name AdventureLocationCatalog
extends RefCounted

const DIRECTORY := "res://data/adventure_locations"


static func definition(location_id: String) -> AdventureLocationDefinition:
	var location := ResourceCatalog.load_by_id(DIRECTORY, location_id) as AdventureLocationDefinition
	return location if location != null and location.location_id == location_id and location.is_valid() else null


static func list_ids() -> Array[String]:
	var result: Array[String] = []
	for id in ResourceCatalog.list_ids(DIRECTORY):
		if definition(id) != null:
			result.append(id)
	return result


static func for_theme(theme_id: String) -> AdventureLocationDefinition:
	if not ResourceCatalog.is_valid_id(theme_id):
		return null
	var found: AdventureLocationDefinition
	for id in list_ids():
		var location := definition(id)
		if not location.theme_ids.has(theme_id):
			continue
		if found != null:
			push_error("Theme '%s' belongs to multiple adventure locations: '%s', '%s'." % [theme_id, found.location_id, location.location_id])
			return null
		found = location
	return found

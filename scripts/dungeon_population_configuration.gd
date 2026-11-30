class_name DungeonPopulationConfiguration
extends RefCounted

const METADATA_KEY := "random_population"

var enabled: bool = false
var parameters: DungeonPopulationParameters


static func from_metadata(metadata: Dictionary) -> DungeonPopulationConfiguration:
	var configuration := DungeonPopulationConfiguration.new()
	var raw: Variant = metadata.get(METADATA_KEY)
	if raw is Dictionary and raw.size() == 2 and raw.get("enabled") is bool:
		var restored := DungeonPopulationParameters.restore(raw.get("parameters"))
		if restored["ok"]:
			configuration.enabled = raw["enabled"]
			configuration.parameters = restored["parameters"]
			return configuration
	var defaults := DungeonPopulationParameters.prepare()
	if defaults["ok"]:
		configuration.parameters = defaults["parameters"]
	return configuration


static func encode(active: bool, population: DungeonPopulationParameters) -> Dictionary:
	if population == null:
		return {}
	var restored := DungeonPopulationParameters.restore(population.to_dict())
	if not restored["ok"]:
		return {}
	return {"enabled": active, "parameters": restored["parameters"].to_dict()}

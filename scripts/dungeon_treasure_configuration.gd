class_name DungeonTreasureConfiguration
extends RefCounted

const METADATA_KEY := "random_treasure"

var enabled := false
var parameters: DungeonTreasureParameters
var distribution_id := "progressive"
var source_ids: Array[String] = []


static func from_metadata(metadata: Dictionary) -> DungeonTreasureConfiguration:
	var configuration := DungeonTreasureConfiguration.new()
	var raw: Variant = metadata.get(METADATA_KEY)
	if raw is Dictionary and raw.get("enabled") is bool:
		var restored := DungeonTreasureParameters.restore(raw.get("parameters"))
		var distribution: Variant = raw.get("distribution_id")
		var sources: Variant = raw.get("source_ids", [])
		if sources is Array and sources.has("weapon_rack"):
			sources = sources.duplicate()
			if sources.has("chest"):
				sources.erase("weapon_rack")
			else:
				sources[sources.find("weapon_rack")] = "chest"
		if restored.ok and distribution is String and DungeonDistributionCatalog.definition(distribution) != null and _valid_sources(sources):
			configuration.enabled = raw.enabled
			configuration.parameters = restored.parameters
			configuration.distribution_id = distribution
			configuration.source_ids.assign(sources)
			return configuration
	configuration.parameters = DungeonTreasureParameters.prepare().get("parameters")
	return configuration


static func encode(active: bool, treasure: DungeonTreasureParameters, distribution: String, sources: Array[String]) -> Dictionary:
	if treasure == null or DungeonDistributionCatalog.definition(distribution) == null or not _valid_sources(sources):
		return {}
	var restored := DungeonTreasureParameters.restore(treasure.to_dict())
	if not restored.ok:
		return {}
	var sorted := sources.duplicate()
	sorted.sort()
	return {"enabled": active, "parameters": restored.parameters.to_dict(), "distribution_id": distribution, "source_ids": sorted}


static func _valid_sources(sources: Variant) -> bool:
	if not sources is Array:
		return false
	var allowed := DungeonRewardPlacement._placement_sources()
	var seen := {}
	for id in sources:
		if not id is String or seen.has(id) or not allowed.any(func(source: DungeonRewardSourceDefinition) -> bool: return source.source_id == id):
			return false
		seen[id] = true
	return true

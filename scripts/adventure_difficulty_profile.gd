class_name AdventureDifficultyProfile
extends Resource

@export var difficulty_id: String
@export var display_name: String
@export var population_profile_id: String
@export var treasure_profile_id: String
@export var trap_profile_id: String
@export var population_overrides: Dictionary = {}
@export var treasure_overrides: Dictionary = {}
@export var trap_overrides: Dictionary = {}
@export var treasure_distribution_id: String = "progressive"


func is_valid() -> bool:
	return ResourceCatalog.is_valid_id(difficulty_id) and not display_name.strip_edges().is_empty() and not generation_configuration().is_empty()


func generation_configuration() -> Dictionary:
	var population := DungeonPopulationParameters.prepare(population_profile_id, population_overrides)
	var treasure := DungeonTreasureParameters.prepare(treasure_profile_id, treasure_overrides)
	var traps := DungeonTrapParameters.prepare(trap_profile_id, trap_overrides)
	if not population.ok or not treasure.ok or not traps.ok:
		return {}
	var population_config := DungeonPopulationConfiguration.encode(true, population.parameters)
	var treasure_config := DungeonTreasureConfiguration.encode(true, treasure.parameters, treasure_distribution_id, [])
	var trap_config := DungeonTrapConfiguration.encode(true, traps.parameters)
	if population_config.is_empty() or treasure_config.is_empty() or trap_config.is_empty():
		return {}
	return {
		DungeonPopulationConfiguration.METADATA_KEY: population_config,
		DungeonTreasureConfiguration.METADATA_KEY: treasure_config,
		DungeonTrapConfiguration.METADATA_KEY: trap_config,
	}


static func restore_configuration(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != 3:
		return {}
	raw = raw.duplicate(true)
	DungeonTreasureConfiguration.remove_retired_armament(raw)
	var population := DungeonPopulationConfiguration.from_metadata(raw)
	var treasure := DungeonTreasureConfiguration.from_metadata(raw)
	var traps := DungeonTrapConfiguration.from_metadata(raw)
	if not population.enabled or not treasure.enabled or not traps.enabled:
		return {}
	var result := {
		DungeonPopulationConfiguration.METADATA_KEY: DungeonPopulationConfiguration.encode(true, population.parameters),
		DungeonTreasureConfiguration.METADATA_KEY: DungeonTreasureConfiguration.encode(true, treasure.parameters, treasure.distribution_id, treasure.source_ids),
		DungeonTrapConfiguration.METADATA_KEY: DungeonTrapConfiguration.encode(true, traps.parameters),
	}
	for key in result:
		if result[key].is_empty() or JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(result[key]), "", true, true) != JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(raw[key]), "", true, true):
			return {}
	return result

class_name AdventureProgressionTier
extends Resource

@export var tier_id: String
@export_range(1, 1000000, 1, "or_greater") var first_raid: int = 1
@export_range(0.0, 1.0, 0.01) var local_quality_floor: float = 0.0
@export_range(0.0, 10.0, 0.01) var population_density_multiplier: float = 1.0
@export_range(0.0, 1000.0, 0.01, "or_greater") var danger_per_cell: float = 1.0
@export_range(0.0, 1.0, 0.01) var group_probability_bonus: float = 0.0
@export_range(0, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS - 1, 1) var group_size_bonus: int = 0
@export var group_size_weights: Dictionary[String, float] = {}
@export var rank_weights: Dictionary[int, float] = {}
@export var species_weights: Dictionary[String, float] = {}
@export_range(0.0, 10.0, 0.01) var treasure_budget_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.01) var trap_budget_multiplier: float = 1.0
@export_range(0, 1000000, 1, "or_greater") var reward_depth: int = 0
@export_range(0, 1000000, 1, "or_greater") var reward_victories: int = 0
@export var forecast: DungeonHeroForecastProfile
@export var assortment_tier_id: String
@export var boss_weights: Dictionary[String, float] = {}


func is_valid() -> bool:
	if not ResourceCatalog.is_valid_id(tier_id) or first_raid < 1 or not ResourceCatalog.is_valid_id(assortment_tier_id):
		return false
	if forecast == null or not forecast.is_valid() or reward_depth < 0 or reward_victories < 0:
		return false
	for value in [local_quality_floor, group_probability_bonus]:
		if not DungeonPopulationParameters._number(value) or value < 0.0 or value > 1.0:
			return false
	for value in [population_density_multiplier, danger_per_cell, treasure_budget_multiplier, trap_budget_multiplier]:
		if not DungeonPopulationParameters._number(value) or value < 0.0:
			return false
	if group_size_bonus < 0 or group_size_bonus >= MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS:
		return false
	for rank in rank_weights:
		if rank not in [MonsterDefinition.Rank.COMMON, MonsterDefinition.Rank.ELITE] or not _weight(rank_weights[rank]):
			return false
	for id in species_weights:
		if not DungeonPopulationCatalog.is_eligible(id) or not _weight(species_weights[id]):
			return false
	for size in group_size_weights:
		if not size.is_valid_int() or int(size) < 2 or int(size) > MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS or not _weight(group_size_weights[size]):
			return false
	var total := 0.0
	for id in boss_weights:
		var definition := MonsterCatalog.definition(id)
		if definition == null or definition.rank != MonsterDefinition.Rank.BOSS or not DungeonPopulationCatalog.is_eligible(id) or not MonsterCatalog.valid_encounter([definition]) or not _weight(boss_weights[id]):
			return false
		total += boss_weights[id]
	return total > 0.0 and is_finite(total)


static func _weight(value: float) -> bool:
	return is_finite(value) and value >= 0.0


func configuration(difficulty: AdventureDifficultyProfile) -> Dictionary:
	var result := difficulty.generation_configuration()
	if result.is_empty():
		return {}
	var population: Dictionary = result[DungeonPopulationConfiguration.METADATA_KEY].parameters.settings
	var weights: Dictionary = population.monster_weights
	for id in MonsterCatalog.list_placeable_ids():
		var monster := MonsterCatalog.definition(id)
		if monster.rank == MonsterDefinition.Rank.BOSS or MonsterCatalog.is_exclusive_encounter(monster):
			weights.erase(id)
			continue
		var weight := float(weights.get(id, 0.0 if monster.rank == MonsterDefinition.Rank.COMMON else monster.population_weight))
		if monster.rank == MonsterDefinition.Rank.COMMON and monster.population_requires_permission and not weights.has(id):
			continue
		weight *= float(rank_weights.get(monster.rank, 0.0)) * float(species_weights.get(id, 1.0))
		weights[id] = weight
	population.density = minf(1.0, population.density * population_density_multiplier)
	if population.encounter_density >= 0.0:
		population.encounter_density = minf(1.0, population.encounter_density * population_density_multiplier)
	population.group_probability = minf(1.0, population.group_probability + group_probability_bonus)
	population.max_group_size = mini(MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS, population.max_group_size + group_size_bonus)
	population["local_quality_floor"] = local_quality_floor
	population["danger_per_cell"] = danger_per_cell * population.density
	population["group_size_weights"] = group_size_weights.duplicate()
	var treasure: Dictionary = result[DungeonTreasureConfiguration.METADATA_KEY].parameters.settings
	treasure.budget_multiplier *= treasure_budget_multiplier
	var traps: Dictionary = result[DungeonTrapConfiguration.METADATA_KEY].parameters.settings
	traps.danger_budget_multiplier *= trap_budget_multiplier
	var pop := DungeonPopulationParameters.restore(result[DungeonPopulationConfiguration.METADATA_KEY].parameters)
	var loot := DungeonTreasureParameters.restore(result[DungeonTreasureConfiguration.METADATA_KEY].parameters)
	var trap := DungeonTrapParameters.restore(result[DungeonTrapConfiguration.METADATA_KEY].parameters)
	if not pop.ok or not loot.ok or not trap.ok:
		return {}
	result[DungeonPopulationConfiguration.METADATA_KEY].parameters = pop.parameters.to_dict()
	result[DungeonTreasureConfiguration.METADATA_KEY].parameters = loot.parameters.to_dict()
	result[DungeonTrapConfiguration.METADATA_KEY].parameters = trap.parameters.to_dict()
	return result

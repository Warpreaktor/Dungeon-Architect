class_name DungeonRewardProgression
extends RefCounted

const DUNGEON_REWARD_VALUE := preload("res://scripts/dungeon_reward_value.gd")

const PROFILE: DungeonDistributionProfile = preload("res://data/dungeon_distribution/progressive.tres")

var _difficulty: DungeonRouteDifficulty


static func analyze(map_data: DungeonMap, runtime_monsters: Dictionary = {}, cancellation: GenerationCancellation = null, initial_keys: Dictionary = {}, entry_cells: Array[Vector2i] = []) -> DungeonRewardProgression:
	var result := DungeonRewardProgression.new()
	if map_data == null:
		return result
	var snapshot := map_data.copy_for_population()
	if snapshot.sliding_plates_is_shifted():
		snapshot.switch_sliding_plates({})
	var entities := snapshot.entities
	for entity: Dictionary in runtime_monsters.values():
		var copy := entity.duplicate(true)
		copy["properties"].erase(MonsterPopulationOrigin.KEY)
		entities.append(copy)
	snapshot.entities = entities
	result._difficulty = DungeonRouteDifficulty.analyze(snapshot, entry_cells, initial_keys, cancellation)
	return result


func is_complete() -> bool:
	return _difficulty != null and _difficulty.is_complete()


func is_reachable(cell: Vector2i) -> bool:
	return is_complete() and _difficulty.is_reachable(cell)


func context_at(cell: Vector2i) -> Dictionary:
	var depth := 0.0
	var difficulty := 0.0
	if _difficulty != null and _difficulty.is_reachable(cell):
		depth = _difficulty.depth_at(cell)
		difficulty = _difficulty.relative_difficulty_at(cell)
	var effective := PROFILE.effective_depth(depth, difficulty)
	return {"depth": depth, "difficulty": difficulty, "effective_depth": effective,
		"quality_ceiling": PROFILE.quality_ceiling(effective)}


static func eligible_weights(weights: Dictionary, ceiling: float) -> Dictionary:
	if ceiling < 0.0:
		return weights
	var values := {}
	var groups := {}
	var ranges := {}
	for id in weights:
		var item := ItemCatalog.get_item(str(id))
		if not DungeonTreasureCatalog.is_eligible_item(item) or int(weights[id]) <= 0:
			continue
		var assessment := DUNGEON_REWARD_VALUE.evaluate_item(item)
		if not assessment.valid or assessment.excluded:
			continue
		var group := Vector3i(item.category, item.equipment_slot, item.consumable_effect)
		var value := float(assessment.value)
		values[id] = value
		groups[id] = group
		var bounds: Array = ranges.get(group, [value, value])
		ranges[group] = [minf(bounds[0], value), maxf(bounds[1], value)]
	var eligible := {}
	for id in values:
		var bounds: Array = ranges[groups[id]]
		var limit := lerpf(bounds[0], bounds[1], clampf(ceiling, 0.0, 1.0))
		if values[id] <= limit or is_equal_approx(values[id], limit):
			eligible[id] = weights[id]
	return eligible


static func supply_allows(supply: Dictionary, item_id: String) -> bool:
	return supply.is_empty() or item_id in supply.item_ids


static func supply_filter(weights: Dictionary, supply: Dictionary, next_filter: Callable) -> Dictionary:
	var eligible := weights
	if not supply.is_empty():
		eligible = {}
		for id in weights:
			if supply_allows(supply, str(id)):
				eligible[id] = weights[id]
	return next_filter.call(eligible) if next_filter.is_valid() else eligible


static func supply_rarity_weights(supply: Dictionary, weights: Dictionary = {}) -> Dictionary:
	var result := weights.duplicate()
	if not supply.has("rarity_ceiling"):
		return result
	for rarity in ItemMagicCatalog.RULES.rarities:
		if rarity != null and rarity.tier > int(supply.rarity_ceiling):
			result[rarity.tier] = 0
	return result

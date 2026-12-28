class_name DungeonRewardBudget
extends RefCounted

const DUNGEON_REWARD_VALUE := preload("res://scripts/dungeon_reward_value.gd")

const RULES: DungeonRewardBudgetRules = preload("res://data/dungeon_reward_budget_rules.tres")

var _parameters: DungeonTreasureParameters
var _rules: DungeonRewardBudgetRules
var _rng := RandomNumberGenerator.new()
var _progression: DungeonRewardProgression
var _values: Dictionary = {}
var _weights: Dictionary = {}
var _item_sources: Dictionary = {}
var _items: Dictionary = {}
var _quantities: Dictionary = {}
var _forecast_stages: Array[Dictionary] = []
var _estimate_cache: Dictionary = {}
var _instance_number := 0
var _seed: int
var _victories: int
var _floor_depth: int
var _reward_supply: Dictionary = {}
var _branch_cells: Dictionary = {}
var _branch_fraction := -1.0
var _distribution: DungeonDistributionProfile = DungeonRewardProgression.PROFILE
var _slot_sources: Dictionary = {}


static func plan(map_data: DungeonMap, cells: Array[Vector2i], parameters: DungeonTreasureParameters, context: Dictionary, seed_value: int, cancellation: GenerationCancellation = null, rules: DungeonRewardBudgetRules = RULES) -> Dictionary:
	if map_data == null or parameters == null or rules == null or not rules.is_valid():
		return _failure("invalid_input")
	for key in ["reference_budget", "reference_ceiling"]:
		if not _nonnegative(context.get(key)):
			return _failure("invalid_reference")
	for key in ["victories", "floor_depth"]:
		if not _nonnegative(context.get(key, 0)) or float(context.get(key, 0)) > DungeonTreasureParameters.MAX_EXACT_INTEGER or float(context.get(key, 0)) != floorf(float(context.get(key, 0))):
			return _failure("invalid_progress")
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	var budget := parameters.value_budget(float(context.reference_budget))
	var ceiling := parameters.item_value_ceiling(float(context.reference_ceiling))
	if budget < 0.0 or ceiling < 0.0 or not is_finite(ceiling):
		return _failure("invalid_reference")
	var planner := DungeonRewardBudget.new()
	planner._parameters = parameters
	planner._rules = rules
	planner._seed = seed_value
	planner._rng.seed = seed_value
	planner._victories = int(context.get("victories", 0))
	planner._floor_depth = int(context.get("floor_depth", 0))
	planner._reward_supply = context.get("reward_supply", {})
	if context.has("branch_budget_fraction"):
		if not _nonnegative(context.branch_budget_fraction) or context.branch_budget_fraction > 1.0 or not context.get("branch_cells") is Dictionary:
			return _failure("invalid_branch_budget")
		planner._branch_fraction = float(context.branch_budget_fraction)
		planner._branch_cells = context.branch_cells.duplicate()
	if not planner._prepare_forecast(map_data, context.get("forecast", {})):
		return _failure("invalid_forecast")
	var distribution: Variant = context.get("distribution", DungeonRewardProgression.PROFILE)
	if not distribution is DungeonDistributionProfile or not distribution.validation_error().is_empty():
		return _failure("invalid_distribution")
	planner._distribution = distribution
	var slot_sources: Variant = context.get("slot_sources", {})
	if not slot_sources is Dictionary:
		return _failure("invalid_slot_sources")
	for cell in slot_sources:
		if not cell is Vector2i or not slot_sources[cell] is Array:
			return _failure("invalid_slot_sources")
		for id in slot_sources[cell]:
			if not id is String or DungeonRewardSourceCatalog.definition(id) == null:
				return _failure("invalid_slot_sources")
	planner._slot_sources = slot_sources.duplicate(true)
	var entry_cells: Array[Vector2i] = []
	var raw_entries: Variant = context.get("entry_cells", [])
	if not raw_entries is Array:
		return _failure("invalid_entry_cells")
	for cell in raw_entries:
		if not cell is Vector2i or not DungeonMap.valid_arrival_cell(map_data, cell):
			return _failure("invalid_entry_cells")
		entry_cells.append(cell)
	var initial_keys: Variant = context.get("initial_keys", {})
	if not initial_keys is Dictionary:
		return _failure("invalid_initial_keys")
	for id in initial_keys:
		if id not in LockCatalog.LOCK_IDS or not DungeonTreasureParameters._integer_in_range(initial_keys[id], 0, DungeonTreasureParameters.MAX_EXACT_INTEGER):
			return _failure("invalid_initial_keys")
	planner._progression = DungeonRewardProgression.analyze(map_data, {}, cancellation, initial_keys, entry_cells)
	if not planner._progression.is_complete():
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_progression")
	return planner._plan(map_data, cells, budget, ceiling, cancellation)


func _plan(map_data: DungeonMap, cells: Array[Vector2i], budget: float, ceiling: float, cancellation: GenerationCancellation) -> Dictionary:
	var slots: Array[Dictionary] = []
	var seen := {}
	for cell in cells:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if seen.has(cell) or not _progression.is_reachable(cell):
			return _failure("invalid_slot")
		seen[cell] = true
		var spatial := _progression.context_at(cell)
		var need := _need_at(float(spatial.depth))
		var distribution_depth := _distribution.effective_depth(float(spatial.depth), float(spatial.difficulty))
		var weight := _distribution.quantity_weight(distribution_depth)
		var quality := minf(float(spatial.quality_ceiling), _distribution.quality_ceiling(distribution_depth))
		weight *= 1.0 + _rules.forecast_influence * float(need.pressure)
		if not is_finite(weight):
			return _failure("invalid_weight")
		slots.append({"cell": cell, "depth": spatial.depth, "effective_depth": spatial.effective_depth,
			"quality_ceiling": quality, "unit_ceiling": ceiling * quality,
			"weight": weight, "need": need})
	slots.sort_custom(_slot_before)
	var existing := _reserve_existing(map_data, cancellation)
	if existing.is_empty():
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "invalid_existing_rewards")
	var reserved: float = existing.fixed_value + existing.random_value
	var available := maxf(budget - reserved, 0.0)
	if not is_finite(reserved):
		return _failure("invalid_existing_rewards")
	for id in existing.quantities:
		_quantities[id] = ceili(float(existing.quantities[id]))
	_prepare_items()
	var groups := _budget_groups(slots, available)
	var allocated := 0.0
	var allocations: Array[Dictionary] = []
	for slot in slots:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		var group: Dictionary = groups[slot.group]
		if not is_finite(float(group.weight)):
			return _failure("invalid_weight")
		var share := float(slot.weight) / float(group.weight) if group.weight > 0.0 else 1.0 / float(group.count)
		var remaining := maxf(float(group.budget) - float(group.spent), 0.0)
		var allowance := minf(remaining, remaining * clampf(share, 0.0, 1.0))
		if group.count == 1:
			allowance = remaining
		allowance = minf(allowance, maxf(available - allocated, 0.0))
		var rewards := _allocate(slot, allowance)
		var assessment := DUNGEON_REWARD_VALUE.evaluate_rewards(rewards)
		if not assessment.valid or not assessment.resolved or assessment.value > allowance:
			return _failure("invalid_allocation")
		var value: float = assessment.value
		allocated += value
		group.spent += value
		group.weight = maxf(float(group.weight) - float(slot.weight), 0.0)
		group.count -= 1
		for reward in rewards:
			var id: String = reward.item_id
			_quantities[id] = int(_quantities.get(id, 0)) + int(reward.quantity)
		allocations.append({"cell": slot.cell, "depth": slot.depth, "effective_depth": slot.effective_depth,
			"unit_ceiling": slot.unit_ceiling, "budget": allowance, "value": value, "rewards": rewards, "need": slot.need})
	return {"ok": true, "seed": _seed, "budget": budget, "reserved_fixed": existing.fixed_value,
		"reserved_random": existing.random_value, "existing_quantities": existing.quantities,
		"existing_over_budget": maxf(reserved - budget, 0.0), "available": available,
		"allocated": allocated, "unspent": maxf(available - allocated, 0.0), "allocations": allocations}


func _budget_groups(slots: Array[Dictionary], available: float) -> Dictionary:
	var groups := {}
	for slot in slots:
		var branch := _branch_fraction >= 0.0 and _branch_cells.has(slot.cell)
		slot["group"] = branch
		if not groups.has(branch):
			groups[branch] = {"budget": available, "spent": 0.0, "weight": 0.0, "count": 0}
		groups[branch].weight += float(slot.weight)
		groups[branch].count += 1
	if groups.size() == 2:
		groups[true].budget = available * _branch_fraction
		groups[false].budget = available - float(groups[true].budget)
	return groups


static func _slot_before(left: Dictionary, right: Dictionary) -> bool:
	if left.effective_depth != right.effective_depth:
		return left.effective_depth < right.effective_depth
	var a: Vector2i = left.cell
	var b: Vector2i = right.cell
	return a.y < b.y or (a.y == b.y and a.x < b.x)


func _prepare_items() -> void:
	var sources := DungeonRewardSourceCatalog.placement_sources()
	for id in _parameters.allowed_item_ids():
		if not DungeonRewardProgression.supply_allows(_reward_supply, id):
			continue
		var item := ItemCatalog.get_item(id)
		var compatible: Array[String] = []
		for source in sources:
			if source.accepts_item(item):
				compatible.append(source.source_id)
		if compatible.is_empty():
			continue
		var assessment := DUNGEON_REWARD_VALUE.evaluate_item(item)
		if assessment.valid and not assessment.excluded and assessment.value > 0.0:
			_values[id] = float(assessment.value)
			_weights[id] = _parameters.item_weight(id)
			_item_sources[id] = compatible
			_items[id] = item


func _allocate(slot: Dictionary, allowance: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var spent := 0.0
	var used := {}
	var compatible: Array[String] = []
	if _slot_sources.has(slot.cell):
		compatible.assign(_slot_sources[slot.cell])
		if compatible.is_empty():
			return result
	for index in range(_rules.maximum_entries_per_source):
		var reward := _pick_reward(slot, allowance - spent, used, compatible)
		if reward.is_empty():
			break
		var assessment := DUNGEON_REWARD_VALUE.evaluate_rewards([reward])
		if not assessment.valid or not assessment.resolved or spent + float(assessment.value) > allowance:
			break
		spent += float(assessment.value)
		used[reward.item_id] = true
		var sources: Array[String] = _item_sources[reward.item_id]
		if compatible.is_empty():
			compatible.assign(sources)
		else:
			compatible = compatible.filter(func(id: String) -> bool: return sources.has(id))
		result.append(reward)
	return result


func _pick_reward(slot: Dictionary, allowance: float, used: Dictionary, compatible: Array[String]) -> Dictionary:
	var limit := minf(allowance, float(slot.unit_ceiling))
	if limit <= 0.0:
		return {}
	var table := ItemCatalog.LOOT_TABLE
	var stage := LootProfile.level_rules(1).stage_for(table, _victories, _floor_depth, float(slot.effective_depth))
	if not _reward_supply.is_empty():
		stage = int(_reward_supply.loot_stage)
	var candidates: Array[String] = []
	var weights: Array[float] = []
	var total := 0.0
	for id in _values:
		var value: float = _values[id]
		if used.has(id) or value > limit or (_reward_supply.is_empty() and not table.allows(id, stage)) or _parameters.remaining_item_quantity(id, int(_quantities.get(id, 0))) == 0:
			continue
		var sources: Array[String] = _item_sources[id]
		if not compatible.is_empty() and not compatible.any(func(source_id: String) -> bool: return sources.has(source_id)):
			continue
		var item: ItemDefinition = _items[id]
		var weight: float = _weights[id] * (1.0 + _rules.forecast_influence * _item_need(item, slot.need))
		if not is_finite(weight) or not is_finite(total + weight):
			return {}
		if weight > 0.0:
			candidates.append(id)
			weights.append(weight)
			total += weight
	if candidates.is_empty():
		return {}
	var roll := _rng.randf() * total
	var chosen: String = candidates.back()
	for index in range(candidates.size()):
		roll -= weights[index]
		if roll < 0.0:
			chosen = candidates[index]
			break
	var item: ItemDefinition = _items[chosen]
	var value: float = _values[chosen]
	var quantity := 1
	if item.stackable:
		quantity = maxi(table.quantity(chosen, item.default_quantity, _rng), 1)
		quantity = int(minf(float(quantity), floorf(allowance / value)))
		var remaining := _parameters.remaining_item_quantity(chosen, int(_quantities.get(chosen, 0)))
		if remaining >= 0:
			quantity = mini(quantity, remaining)
		if quantity <= 0 or value * quantity > allowance:
			return {}
	var reward := {"item_id": chosen, "quantity": quantity}
	if item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable:
		reward["roll_magic"] = true
		reward["loot_stage"] = stage
		reward["rarity_weights"] = DungeonRewardProgression.supply_rarity_weights(_reward_supply)
		var resolved := DungeonRewardPayload.materialize(reward, _rng, stage, _allocate_instance)
		var assessment := DUNGEON_REWARD_VALUE.evaluate_rewards([resolved])
		if not assessment.valid or assessment.value > limit:
			reward.erase("roll_magic")
			resolved = DungeonRewardPayload.materialize(reward, _rng, stage, _allocate_instance)
			assessment = DUNGEON_REWARD_VALUE.evaluate_rewards([resolved])
		if not assessment.valid or assessment.value > limit:
			return {}
		reward = resolved
	return reward


func _allocate_instance(item: ItemDefinition, durability: int) -> ItemInstance:
	_instance_number += 1
	return ItemInstance.create("treasure_%d_%d" % [_seed, _instance_number], item, durability)


func _reserve_existing(map_data: DungeonMap, cancellation: GenerationCancellation) -> Dictionary:
	var result := {"fixed_value": 0.0, "random_value": 0.0, "quantities": {}}
	var entities: Array[Dictionary] = []
	for entity in map_data.entities:
		entities.append(entity)
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	for entity in entities:
		if GenerationCancellation.requested(cancellation):
			return {}
		var payload := DungeonRewardPayload.from_entity(entity)
		if payload == null:
			var pickup := ItemCatalog.get_item(str(entity.get("type", "")))
			if pickup != null:
				var quantity := ItemCatalog.quantity_for_entity(entity)
				var assessment := DUNGEON_REWARD_VALUE.evaluate_rewards([{"item_id": pickup.item_id, "quantity": quantity}])
				if not assessment.valid:
					return {}
				result.fixed_value += assessment.value
				_add_quantity(result.quantities, pickup.item_id, quantity)
			continue
		var fixed := payload.fixed_at(_victories)
		var assessment := DUNGEON_REWARD_VALUE.evaluate_rewards(fixed)
		if not assessment.valid:
			return {}
		var spatial := _progression.context_at(Vector2i(int(entity.x), int(entity.y)))
		var estimated := _estimate(payload, fixed, spatial, cancellation)
		if estimated.is_empty():
			return {}
		result.fixed_value += estimated.fixed_value
		result.random_value += estimated.random_value
		for reward in fixed:
			_add_quantity(result.quantities, reward.item_id, float(reward.quantity))
		for id in estimated.quantities:
			_add_quantity(result.quantities, id, float(estimated.quantities[id]))
	return result


func _estimate(payload: DungeonRewardPayload, fixed: Array[Dictionary], spatial: Dictionary, cancellation: GenerationCancellation) -> Dictionary:
	var profile := payload.random_profile
	var key := str([profile.resource_path if profile != null else "", payload.random_mode, payload.level, fixed, spatial.effective_depth if payload.random_mode else 0.0, spatial.quality_ceiling if payload.random_mode else 0.0])
	if _estimate_cache.has(key):
		return _estimate_cache[key]
	var result := {"fixed_value": 0.0, "random_value": 0.0, "quantities": {}}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, key])
	spatial = spatial.duplicate()
	spatial["reward_supply"] = _reward_supply
	var filter := DungeonRewardProgression.eligible_weights.bind(float(spatial.quality_ceiling))
	for sample in range(_rules.estimation_samples):
		if GenerationCancellation.requested(cancellation):
			return {}
		var random := payload.roll_random(rng, _victories, _floor_depth, spatial, filter)
		for entry in random:
			_add_quantity(result.quantities, entry.item_id, float(entry.quantity) / _rules.estimation_samples)
		var fixed_assessment := _estimate_value(fixed, rng)
		var random_assessment := _estimate_value(random, rng)
		if fixed_assessment < 0.0 or random_assessment < 0.0:
			return {}
		result.fixed_value += fixed_assessment / _rules.estimation_samples
		result.random_value += random_assessment / _rules.estimation_samples
	_estimate_cache[key] = result
	return result


func _estimate_value(rewards: Array[Dictionary], rng: RandomNumberGenerator) -> float:
	var total := 0.0
	for reward in rewards:
		if reward.has("instances"):
			var exact := DUNGEON_REWARD_VALUE.evaluate_rewards([reward])
			if not exact.valid:
				return -1.0
			total += float(exact.value)
			continue
		var quantity: int = reward.quantity
		var unit := reward.duplicate(true)
		unit.quantity = 1
		var materialized := DungeonRewardPayload.materialize(unit, rng, ItemCatalog.LOOT_TABLE.stage_for_victories(_victories), _allocate_instance)
		var value := DUNGEON_REWARD_VALUE.evaluate_rewards([materialized])
		if not value.valid:
			return -1.0
		total += float(value.value) * quantity
	return total if is_finite(total) else -1.0


static func _add_quantity(quantities: Dictionary, id: String, amount: float) -> void:
	quantities[id] = float(quantities.get(id, 0.0)) + amount


func _prepare_forecast(map_data: DungeonMap, forecast: Variant) -> bool:
	if not forecast is Dictionary:
		return false
	if forecast.is_empty():
		return true
	if forecast.get("map_id") != map_data.map_id or forecast.get("map_size") != Vector2i(map_data.width, map_data.height) or not forecast.get("stages") is Array or not forecast.get("initial") is Dictionary:
		return false
	for stage in forecast.stages:
		if not stage is Dictionary or not _nonnegative(stage.get("depth")) or stage.depth > 1.0 or not stage.get("expected_load") is Dictionary or not stage.get("before") is Dictionary or not _nonnegative(stage.get("conditional_completion_probability")) or stage.conditional_completion_probability > 1.0 or not _nonnegative(stage.get("minimum_damage")):
			return false
		if float(stage.minimum_damage) <= 0.0:
			continue
		var state: Dictionary = stage.before if not stage.before.is_empty() else forecast.initial
		var load: Dictionary = stage.expected_load
		for key in ["health", "healing_reserve", "energy", "durability"]:
			if not _nonnegative(state.get(key, 0.0)):
				return false
		for key in ["health_restore_needed", "energy_restore_needed", "durability_loss"]:
			if not _nonnegative(load.get(key, 0.0)):
				return false
		var health := _fraction(float(load.get("health_restore_needed", 0.0)), float(state.get("health", 0.0)) + float(state.get("healing_reserve", 0.0)))
		var energy := _fraction(float(load.get("energy_restore_needed", 0.0)), float(state.get("energy", 0.0)))
		var equipment := maxf(_fraction(float(load.get("durability_loss", 0.0)), float(state.get("durability", 0.0))), 1.0 - float(stage.conditional_completion_probability))
		_forecast_stages.append({"depth": stage.depth, "need": {"health": health, "equipment": equipment, "energy": energy,
			"pressure": maxf(maxf(health, energy), equipment)}})
	_forecast_stages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.depth < b.depth)
	return true


func _need_at(depth: float) -> Dictionary:
	var low := 0
	var high := _forecast_stages.size()
	while low < high:
		var middle := (low + high) >> 1
		if float(_forecast_stages[middle].depth) < depth:
			low = middle + 1
		else:
			high = middle
	if low < _forecast_stages.size():
		return _forecast_stages[low].need.duplicate()
	return {"health": 0.0, "equipment": 0.0, "energy": 0.0, "pressure": 0.0}


static func _fraction(demand: float, supply: float) -> float:
	if demand <= 0.0:
		return 0.0
	return clampf(demand / supply, 0.0, 1.0) if supply > 0.0 else 1.0


static func _item_need(item: ItemDefinition, need: Dictionary) -> float:
	if item.category == ItemDefinition.Category.EQUIPMENT:
		return float(need.equipment)
	if item.category == ItemDefinition.Category.CONSUMABLE:
		if item.consumable_effect == ItemDefinition.ConsumableEffect.HEAL or item.healing_amount > 0:
			return float(need.health)
		return float(need.equipment)
	return 0.0


static func _nonnegative(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and value >= 0.0


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

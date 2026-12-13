class_name DungeonExplorationBalance
extends RefCounted

const DUNGEON_REWARD_VALUE := preload("res://scripts/dungeon_reward_value.gd")

const RULES: DungeonExplorationBalanceRules = preload("res://data/dungeon_exploration_balance_rules.tres")


static func plan(map_data: DungeonMap, cells: Array[Vector2i], parameters: DungeonTreasureParameters, population_profile_id: String, seed_value: int, source: GameSession = null, profile: DungeonHeroForecastProfile = null, combat_rules: DungeonCombatLoadRules = DungeonCombatLoad.RULES, cancellation: GenerationCancellation = null, rules: DungeonExplorationBalanceRules = RULES, progress: Dictionary = {}, entry_cells: Array[Vector2i] = [], distribution: DungeonDistributionProfile = DungeonRewardProgression.PROFILE, slot_sources: Dictionary = {}) -> Dictionary:
	if profile == null:
		profile = DungeonHeroForecastProfile.default_profile()
	if map_data == null or parameters == null or DungeonPopulationCatalog.definition(population_profile_id) == null or profile == null or not profile.is_valid() or combat_rules == null or not combat_rules.is_valid() or rules == null or not rules.is_valid():
		return _failure("invalid_input")
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	var victories: Variant = progress.get("victories", source.loot_victories if source != null else 0)
	var floor_depth: Variant = progress.get("floor_depth", source.loot_depth() if source != null else 0)
	for value in [victories, floor_depth]:
		if not DungeonTreasureParameters._integer_in_range(value, 0, DungeonTreasureParameters.MAX_EXACT_INTEGER):
			return _failure("invalid_progress")
	var baseline := DungeonHeroForecast.prepare_baseline(source, profile)
	if baseline == null:
		return _failure("invalid_party")
	var initial_keys := {}
	for id in LockCatalog.LOCK_IDS:
		initial_keys[id] = int(baseline.carried_items.get(id, 0))
	if map_data.sliding_plates_is_shifted():
		map_data = map_data.copy_for_population()
		map_data.switch_sliding_plates({})
	var progression := DungeonProgression.analyze(map_data, entry_cells, initial_keys, cancellation)
	if not progression.is_complete():
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_progression")
	var seen := {}
	for cell in cells:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if seen.has(cell) or not progression.is_reachable(cell):
			return _failure("invalid_slot")
		seen[cell] = true
	var branch_cells := {}
	for cell in cells:
		if not progression.is_main_route(cell):
			branch_cells[cell] = true
	var initial := DungeonHeroForecast.snapshot(baseline)
	var load_model := DungeonCombatLoad.create(map_data, baseline.party, seed_value, combat_rules, cancellation)
	if load_model == null:
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "invalid_load")
	var reward_progression := DungeonRewardProgression.analyze(map_data, {}, cancellation, initial_keys, entry_cells)
	if not reward_progression.is_complete():
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_progression")
	var supply: Dictionary = progress.get("reward_supply", {})
	var existing := _existing_rewards(map_data, reward_progression, seed_value, int(victories), int(floor_depth), cancellation, supply)
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	var direct: Array[Vector2i] = []
	var routes := progression.main_routes()
	if not routes.is_empty():
		direct.assign(routes.front())
	var load := {}
	var direct_forecast := {}
	var direct_valid := false
	if not direct.is_empty():
		load = load_model.estimate_goal(direct.front(), direct.back(), initial_keys, cancellation)
		if load.is_empty():
			return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_load")
		direct_valid = DungeonReachability.route_is_traversable(map_data, direct, initial_keys)
		if direct_valid:
			direct_forecast = _forecast(map_data, direct, existing, source, profile, seed_value, combat_rules, cancellation, initial_keys)
			if direct_forecast.is_empty():
				return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_forecast")
	var demand := resource_pressure(load, initial)
	var reference := _reference_values(parameters, int(victories), int(floor_depth), supply)
	var multiplier := minf(1.0 + rules.load_influence * demand.pressure, rules.maximum_load_multiplier)
	var reference_budget := float(reference.typical) * cells.size() * multiplier
	var branch_fraction := rules.branch_fraction(population_profile_id)
	var context := {"reference_budget": reference_budget, "reference_ceiling": reference.ceiling,
		"victories": victories, "floor_depth": floor_depth, "forecast": direct_forecast, "reward_supply": supply,
		"branch_cells": branch_cells, "branch_budget_fraction": branch_fraction, "initial_keys": initial_keys,
		"entry_cells": entry_cells, "distribution": distribution, "slot_sources": slot_sources}
	var allocation := DungeonRewardBudget.plan(map_data, cells, parameters, context, seed_value, cancellation)
	if not allocation.ok:
		return allocation
	var planned := existing.duplicate(true)
	var branch_value := 0.0
	var main_value := 0.0
	var alternative_cells := {}
	for slot in allocation.allocations:
		if slot.rewards.is_empty():
			continue
		_append_rewards(planned, slot.cell, slot.rewards)
		if branch_cells.has(slot.cell):
			branch_value += float(slot.value)
			alternative_cells[slot.cell] = true
		else:
			main_value += float(slot.value)
	for cell: Vector2i in existing:
		if progression.is_reachable(cell) and not progression.is_main_route(cell):
			alternative_cells[cell] = true
	var comparisons: Array[Dictionary] = []
	if direct_valid:
		var forecast := _forecast(map_data, direct, planned, source, profile, seed_value, combat_rules, cancellation, initial_keys)
		if forecast.is_empty():
			return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_forecast")
		comparisons.append(_comparison(direct, forecast, DungeonProgression.NO_CELL, direct_forecast))
	if not direct.is_empty():
		var alternatives: Array[Vector2i] = []
		alternatives.assign(alternative_cells.keys())
		alternatives.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := progression.distance_at(a)
			var db := progression.distance_at(b)
			return da < db if da != db else DungeonProgression._cell_before(a, b))
		var attempted := 0
		var compared := 0
		for cell in alternatives:
			if compared >= rules.maximum_alternatives or attempted >= rules.maximum_route_attempts:
				break
			if GenerationCancellation.requested(cancellation):
				return _failure("cancelled")
			attempted += 1
			var route := _detour(map_data, direct, cell, initial_keys, cancellation)
			if route.is_empty() or not DungeonReachability.route_is_traversable(map_data, route, initial_keys):
				continue
			var alternative := _forecast(map_data, route, planned, source, profile, seed_value, combat_rules, cancellation, initial_keys)
			if alternative.is_empty():
				return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_forecast")
			comparisons.append(_comparison(route, alternative, cell, {}))
			compared += 1
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	var best_gain := 0.0
	if direct_valid:
		for comparison in comparisons:
			comparison["gain_over_direct"] = float(comparison.completion_probability) - float(comparisons.front().completion_probability)
			best_gain = maxf(best_gain, comparison.gain_over_direct)
	return {"ok": true, "exploration_gain_available": direct_valid and comparisons.size() > 1, "best_exploration_gain": best_gain, "reference_budget": reference_budget, "reference_ceiling": reference.ceiling,
		"load_multiplier": multiplier, "demand": demand, "load": load, "branch_budget_fraction": branch_fraction,
		"branch_value": branch_value, "main_value": main_value, "plan": allocation, "comparisons": comparisons,
		"direct_route_requires_key_detour": not direct.is_empty() and not direct_valid,
		"initial": initial}


static func resource_pressure(load: Dictionary, initial: Dictionary) -> Dictionary:
	var expected: Dictionary = load.get("expected", {})
	var health := _ratio(float(expected.get("health_restore_needed", 0.0)), float(initial.get("health", 0.0)) + float(initial.get("healing_reserve", 0.0)))
	var energy := _ratio(float(expected.get("energy_restore_needed", 0.0)), float(initial.get("energy", 0.0)))
	var durability := _ratio(float(expected.get("durability_loss", 0.0)), float(initial.get("durability", 0.0)))
	var minimum_damage := float(load.get("minimum_damage", 0.0))
	var damage := clampf(1.0 - float(expected.get("enemy_hp_damage", 0.0)) / minimum_damage, 0.0, 1.0) if minimum_damage > 0.0 else 0.0
	var incoming := _ratio(float(expected.get("incoming_raw_damage", 0.0)), float(initial.get("health", 0.0)) + float(initial.get("healing_reserve", 0.0)))
	return {"health": health, "energy": energy, "durability": durability, "damage": damage, "incoming": incoming,
		"pressure": maxf(maxf(health, energy), maxf(durability, maxf(damage, incoming)))}


static func _ratio(demand: float, available: float) -> float:
	if demand <= 0.0:
		return 0.0
	return 1.0 / (1.0 + available / demand) if available > 0.0 else 1.0


static func _reference_values(parameters: DungeonTreasureParameters, victories: int, floor_depth: int, supply: Dictionary = {}) -> Dictionary:
	var values: Array[float] = []
	var table := ItemCatalog.LOOT_TABLE
	var stage := LootProfile.level_rules(1).stage_for(table, victories, floor_depth, 1.0)
	for id in parameters.allowed_item_ids():
		if not DungeonRewardProgression.supply_allows(supply, id) or (supply.is_empty() and not table.allows(id, stage)):
			continue
		var assessment := DUNGEON_REWARD_VALUE.evaluate_item(ItemCatalog.get_item(id))
		if assessment.valid and not assessment.excluded and assessment.value > 0.0:
			values.append(float(assessment.value))
	if values.is_empty():
		return {"typical": 0.0, "ceiling": 0.0}
	values.sort()
	return {"typical": values[values.size() >> 1], "ceiling": values.back()}


static func _existing_rewards(map_data: DungeonMap, progression: DungeonRewardProgression, seed_value: int, victories: int, floor_depth: int, cancellation: GenerationCancellation, supply: Dictionary = {}) -> Dictionary:
	var result := {}
	for entity in map_data.entities:
		if GenerationCancellation.requested(cancellation):
			return {}
		var cell := Vector2i(int(entity.x), int(entity.y))
		if not progression.is_reachable(cell):
			continue
		var rewards: Array[Dictionary] = []
		var payload := DungeonRewardPayload.from_entity(entity)
		if payload != null:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([seed_value, str(entity.id)])
			var spatial := progression.context_at(cell)
			spatial["reward_supply"] = supply
			rewards = payload.roll(rng, victories, floor_depth, spatial, DungeonRewardProgression.eligible_weights.bind(float(spatial.quality_ceiling)))
		else:
			var item := ItemCatalog.get_item(str(entity.type))
			if item != null:
				rewards.append({"item_id": item.item_id, "quantity": ItemCatalog.quantity_for_entity(entity)})
		if not rewards.is_empty():
			_append_rewards(result, cell, rewards)
	return result


static func _append_rewards(target: Dictionary, cell: Vector2i, rewards: Array) -> void:
	if not target.has(cell):
		target[cell] = []
	target[cell].append_array(rewards.duplicate(true))


static func _forecast(map_data: DungeonMap, route: Array[Vector2i], rewards: Dictionary, source: GameSession, profile: DungeonHeroForecastProfile, seed_value: int, rules: DungeonCombatLoadRules, cancellation: GenerationCancellation, initial_keys: Dictionary) -> Dictionary:
	var stages := DungeonHeroForecast.stages_for_route(map_data, route, rewards, initial_keys, cancellation)
	return DungeonHeroForecast.forecast(map_data, stages, source, profile, seed_value, rules, cancellation)


static func _comparison(route: Array[Vector2i], forecast: Dictionary, detour_cell: Vector2i, baseline: Dictionary) -> Dictionary:
	return {"route": route, "detour_cell": detour_cell, "forecast": forecast,
		"completion_probability": forecast.completion_probability, "baseline": baseline}


static func _detour(map_data: DungeonMap, direct: Array[Vector2i], cell: Vector2i, initial_keys: Dictionary, cancellation: GenerationCancellation) -> Array[Vector2i]:
	var path := DungeonReachability.shortest_spatial_route(map_data, direct.front(), cell, initial_keys, cancellation)
	if path.is_empty():
		return []
	var direct_positions := {}
	for index in range(direct.size()):
		direct_positions[direct[index]] = index
	var split := path.size() - 1
	while split >= 0 and not direct_positions.has(path[split]):
		split -= 1
	if split < 0 or split == path.size() - 1:
		return []
	var rejoin: int = direct_positions[path[split]]
	if rejoin == direct.size() - 1:
		return []
	var route: Array[Vector2i] = []
	route.assign(direct.slice(0, rejoin + 1))
	route.append_array(path.slice(split + 1))
	for index in range(path.size() - 2, split - 1, -1):
		var here := path[index + 1]
		if path[index] not in DungeonReachability.route_neighbors(map_data, here, direct.front(), {here: map_data.entities_at(here.x, here.y)}):
			return []
		route.append(path[index])
	route.append_array(direct.slice(rejoin + 1))
	return route


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

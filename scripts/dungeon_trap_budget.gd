class_name DungeonTrapBudget
extends RefCounted

const RULES: DungeonTrapBudgetRules = preload("res://data/dungeon_trap_budget_rules.tres")

var _geometry: DungeonTrapGeometry
var _parameters: DungeonTrapParameters
var _settings: Dictionary
var _rules: DungeonTrapBudgetRules
var _initial: Dictionary
var _forecast: Dictionary = {}
var _route_states: Dictionary = {}
var _forecast_stages: Dictionary = {}
var _routes: Array[Dictionary] = []
var _route_paths: Array = []
var _routes_by_cell: Dictionary = {}
var _area: Dictionary = {}
var _encounters: Dictionary = {}
var _traps: Dictionary = {}
var _safe_cells: Dictionary = {}
var _estimates: Dictionary = {}
var _target: int
var _total_combat := 0.0
var _total_traps := 0.0
var _existing_count := 0
var _reserved_count := 0
var _total_budget := 0.0


static func create(map_data: DungeonMap, parameters: DungeonTrapParameters, seed_value: int = 0, source: GameSession = null, profile: DungeonHeroForecastProfile = null, entries: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], cancellation: GenerationCancellation = null, rules: DungeonTrapBudgetRules = RULES, combat_rules: DungeonCombatLoadRules = DungeonCombatLoad.RULES) -> DungeonTrapBudget:
	if profile == null:
		profile = DungeonHeroForecastProfile.default_profile()
	if map_data == null or parameters == null or rules == null or not rules.is_valid() or combat_rules == null or not combat_rules.is_valid() or GenerationCancellation.requested(cancellation):
		return null
	var baseline := DungeonHeroForecast.prepare_baseline(source, profile)
	if baseline == null:
		return null
	var keys := {}
	for id in LockCatalog.LOCK_IDS:
		keys[id] = int(baseline.carried_items.get(id, 0))
	var snapshot := map_data.copy_for_population()
	var result := DungeonTrapBudget.new()
	result._geometry = DungeonTrapGeometry.analyze(snapshot, parameters, entries, reserved_cells, keys, cancellation)
	if not result._geometry.is_complete():
		return null
	result._parameters = parameters
	result._settings = parameters.to_dict().settings
	result._rules = rules.duplicate() as DungeonTrapBudgetRules
	result._initial = DungeonHeroForecast.snapshot(baseline)
	for cell in result._geometry.area_cells():
		result._area[cell] = true
	result._target = parameters.trap_target(result._area.size())
	result._total_budget = parameters.danger_budget(result._target * rules.reference_per_trap)
	if result._target < 0 or result._total_budget < 0.0:
		return null
	if not result._build(snapshot, baseline, source, profile, keys, seed_value, combat_rules, cancellation):
		return null
	return result


func _build(map_data: DungeonMap, baseline: GameSession, source: GameSession, profile: DungeonHeroForecastProfile, keys: Dictionary, seed_value: int, combat_rules: DungeonCombatLoadRules, cancellation: GenerationCancellation) -> bool:
	var progression := DungeonProgression.analyze(map_data, _geometry.entrances(), keys, cancellation)
	if not progression.is_complete():
		return false
	var reward_progression := DungeonRewardProgression.analyze(map_data, {}, cancellation, keys, _geometry.entrances())
	if not reward_progression.is_complete():
		return false
	var victories := source.loot_victories if source != null else 0
	var floor_depth := source.loot_depth() if source != null else maxi(int(map_data.metadata.get("loot_depth", 0)), 0)
	var rewards := DungeonExplorationBalance._existing_rewards(map_data, reward_progression, seed_value, victories, floor_depth, cancellation)
	var main_routes := progression.main_routes()
	for route_variant in main_routes:
		var route: Array[Vector2i] = []
		route.assign(route_variant)
		if route.is_empty() or not DungeonReachability.route_is_traversable(map_data, route, keys):
			continue
		# Один репрезентативный маршрут; для остальных областей используется начальный резерв.
		_forecast = DungeonExplorationBalance._forecast(map_data, route, rewards, source, profile, seed_value, combat_rules, cancellation, keys)
		if _forecast.is_empty():
			return false
		_index_route(route)
		break
	if GenerationCancellation.requested(cancellation):
		return false
	var load := DungeonCombatLoad.create(map_data, baseline.party, seed_value, combat_rules, cancellation)
	if load == null:
		return false
	for id in TrapCatalog.list_ids():
		var trap := TrapCatalog.definition(id)
		if not DungeonTrapCatalog.supports_definition(trap):
			continue
		for hidden in [false, true]:
			var estimate := DungeonTrapDanger.estimate(trap, baseline, hidden, cancellation)
			if estimate.is_empty():
				if GenerationCancellation.requested(cancellation):
					return false
				push_warning("Trap forecast unavailable: " + id)
				continue
			_estimates[[id, hidden]] = estimate
	for entity in map_data.entities:
		if GenerationCancellation.requested(cancellation):
			return false
		var cell := Vector2i(int(entity.x), int(entity.y))
		if entity.type == "monster" and progression.is_reachable(cell):
			var estimate := load.estimate_encounter(str(entity.id), cancellation)
			if estimate.is_empty():
				return false
			var state := _state_at(cell)
			var stage: Dictionary = _forecast_stages.get(cell, {})
			var encounter_count := 0
			for occupant in map_data.entities_at(cell.x, cell.y):
				encounter_count += int(occupant.type == "monster")
			var pressure := _combat_pressure(estimate, state, stage if encounter_count == 1 else {})
			var entry := {"id": str(entity.id), "cost": pressure * _rules.combat_weight, "pressure": pressure, "enemy_count": estimate.enemy_count}
			if not _encounters.has(cell):
				_encounters[cell] = []
			_encounters[cell].append(entry)
			_total_combat += float(entry.cost)
		var trap := TrapCatalog.from_door(entity) if entity.type == "door" else TrapCatalog.from_entity(entity)
		if trap == null:
			continue
		var hidden: bool = TrapCatalog.settings(entity).get("hidden", trap.hidden_by_default)
		var cost := _cost_at(trap.trap_id, cell, hidden)
		if not _traps.has(cell):
			_traps[cell] = []
		_traps[cell].append({"trap_id": trap.trap_id, "cost": cost, "existing": true, "edge_axis": entity.get("properties", {}).get("edge_axis", "")})
		_existing_count += 1
		_total_traps += cost
	for route_variant in main_routes:
		if GenerationCancellation.requested(cancellation):
			return false
		var route: Array[Vector2i] = []
		route.assign(route_variant)
		var route_id := _routes.size()
		var seen := {}
		for cell in route:
			if seen.has(cell):
				continue
			seen[cell] = true
			if not _routes_by_cell.has(cell):
				_routes_by_cell[cell] = []
			_routes_by_cell[cell].append(route_id)
		_routes.append(_region_totals(route, true))
		_route_paths.append(route)
	return not GenerationCancellation.requested(cancellation)


func _index_route(route: Array[Vector2i]) -> void:
	for stage in _forecast.stages:
		if not _forecast_stages.has(stage.cell):
			_forecast_stages[stage.cell] = stage
	var state: Dictionary = _initial
	for cell in route:
		if _route_states.has(cell):
			continue
		if _forecast_stages.has(cell):
			var stage: Dictionary = _forecast_stages[cell]
			_route_states[cell] = stage.before if not stage.before.is_empty() else state
			state = stage.after if not stage.after.is_empty() else {}
		else:
			_route_states[cell] = state


func _state_at(cell: Vector2i) -> Dictionary:
	return _route_states.get(cell, _initial)


func _combat_pressure(estimate: Dictionary, state: Dictionary, stage: Dictionary) -> float:
	if int(stage.get("reached", 0)) > 0 and int(stage.get("minimum_damage", 0)) > 0:
		var forecast_load := {"expected": stage.expected_load, "minimum_damage": stage.minimum_damage}
		var pressure := DungeonExplorationBalance.resource_pressure(forecast_load, state)
		return maxf(float(pressure.pressure), 1.0 - float(stage.conditional_completion_probability))
	var pressure := DungeonExplorationBalance.resource_pressure(estimate, state)
	var failure := 1.0 - float(estimate.victories) / float(estimate.samples)
	return maxf(float(pressure.pressure), failure)


func _cost_at(trap_id: String, cell: Vector2i, hidden: bool) -> float:
	var estimate: Dictionary = _estimates.get([trap_id, hidden], {})
	if estimate.is_empty():
		return _rules.unsupported_trap_cost
	var state := _state_at(cell)
	var cost := _rules.effect_cost(estimate.crossing, state)
	for option in estimate.disarm_options:
		cost = minf(cost, _rules.effect_cost(option.expected, state))
	return maxf(cost, _rules.minimum_trap_cost)


func geometry() -> DungeonTrapGeometry:
	return _geometry


func parameters() -> DungeonTrapParameters:
	return _parameters


func history_distance() -> int:
	return maxi(_rules.neighborhood_distance, int(_settings.trap_min_distance))


func trap_entries() -> Dictionary:
	return _traps.duplicate(true)


func estimated_cost(trap_id: String, cell: Vector2i) -> float:
	var trap := TrapCatalog.definition(trap_id)
	return _cost_at(trap_id, cell, trap.hidden_by_default) if trap != null else -1.0


func forecast() -> Dictionary:
	return _forecast.duplicate(true)


func estimate_type(trap_id: String, hidden: bool = true) -> Dictionary:
	return _estimates.get([trap_id, hidden], {}).duplicate(true)


func summary() -> Dictionary:
	return {"target_count": _target, "existing_count": _existing_count, "reserved_count": _reserved_count,
		"remaining_count": maxi(_target - _existing_count - _reserved_count, 0), "budget": _total_budget, "combat_cost": _total_combat,
		"trap_cost": _total_traps, "remaining_budget": maxf(_total_budget - _total_combat - _total_traps, 0.0),
		"over_budget": maxf(_total_combat + _total_traps - _total_budget, 0.0)}


func region_budget(cells: Array[Vector2i]) -> Dictionary:
	return _with_remaining(_region_totals(cells))


func route_budgets_at(cell: Vector2i, axis: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for route_id in _routes_by_cell.get(cell, []):
		if not _route_crosses_edge(_route_paths[route_id], cell, axis):
			continue
		var totals := _with_remaining(_routes[route_id])
		totals["route_id"] = route_id
		result.append(totals)
	return result


func _with_remaining(totals: Dictionary) -> Dictionary:
	var result := totals.duplicate()
	result["remaining_budget"] = minf(maxf(float(result.budget) - float(result.combat_cost) - float(result.trap_cost), 0.0), summary().remaining_budget)
	return result


static func _route_crosses_edge(route: Array, cell: Vector2i, axis: String) -> bool:
	if axis.is_empty():
		return true
	var other := cell + DungeonMap.edge_direction(axis)
	for index in range(1, route.size()):
		if (route[index - 1] == cell and route[index] == other) or (route[index - 1] == other and route[index] == cell):
			return true
	return false


func _region_totals(cells: Array[Vector2i], route_only: bool = false) -> Dictionary:
	var seen := {}
	var area_count := 0
	var combat_cost := 0.0
	var trap_cost := 0.0
	var trap_count := 0
	var encounter_count := 0
	var enemy_count := 0
	for cell in cells:
		if seen.has(cell):
			continue
		seen[cell] = true
		area_count += int(_area.has(cell))
		for encounter in _encounters.get(cell, []):
			combat_cost += float(encounter.cost)
			encounter_count += 1
			enemy_count += int(encounter.enemy_count)
		for entry in _traps.get(cell, []):
			if route_only and not _route_crosses_edge(cells, cell, entry.get("edge_axis", "")):
				continue
			trap_cost += float(entry.cost)
			trap_count += 1
	var reference := maxf(_rules.local_reference, area_count * float(_settings.density) * _rules.reference_per_trap) if not cells.is_empty() else 0.0
	var budget := _parameters.danger_budget(reference)
	return {"budget": budget, "combat_cost": combat_cost, "trap_cost": trap_cost, "trap_count": trap_count,
		"encounter_count": encounter_count, "enemy_count": enemy_count}


func evaluate(trap_id: String, cell: Vector2i, allow_monster_combination: bool = false, cancellation: GenerationCancellation = null, axis: String = "") -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return {"ok": false, "reason": "cancelled"}
	if not axis.is_empty() and not _geometry.supports_axis(cell, axis, trap_id):
		return {"ok": false, "reason": "invalid_position"}
	if axis.is_empty():
		axis = _trap_axis(trap_id, cell) if TrapCatalog.has(trap_id) else ""
	if not _geometry.can_place(trap_id, cell) or is_trapped(cell, axis) or _safe_cells.has(cell):
		return {"ok": false, "reason": "invalid_position"}
	var definition := TrapCatalog.definition(trap_id)
	if not _estimates.has([trap_id, definition.hidden_by_default]):
		return {"ok": false, "reason": "forecast_unavailable"}
	var global := summary()
	if global.remaining_count <= 0:
		return {"ok": false, "reason": "count_limit"}
	if _state_at(cell).is_empty():
		return {"ok": false, "reason": "forecast_unreachable"}
	var radius := maxi(_rules.neighborhood_distance, maxi(int(_settings.trap_min_distance), int(_settings.safe_after_combat_distance)))
	var distances := _geometry.route_distances(cell, radius, cancellation)
	if distances.is_empty():
		return {"ok": false, "reason": "cancelled"}
	var local_cells: Array[Vector2i] = []
	for nearby in distances:
		var distance: int = distances[nearby]
		if distance <= _rules.neighborhood_distance:
			local_cells.append(nearby)
		if distance < int(_settings.trap_min_distance) and _traps.has(nearby):
			return {"ok": false, "reason": "trap_spacing"}
		if distance <= int(_settings.safe_after_combat_distance):
			for encounter in _encounters.get(nearby, []):
				if float(encounter.pressure) >= _rules.heavy_combat_threshold:
					return {"ok": false, "reason": "heavy_combat_buffer"}
				if not allow_monster_combination or float(_settings.monster_combination_probability) <= 0.0:
					return {"ok": false, "reason": "combat_buffer"}
	var local := region_budget(local_cells)
	var cost := _cost_at(trap_id, cell, TrapCatalog.definition(trap_id).hidden_by_default)
	var routes := route_budgets_at(cell, (axis if not axis.is_empty() else _trap_axis(trap_id, cell)))
	var reason := ""
	if cost > float(local.remaining_budget):
		reason = "danger_budget"
	elif routes.any(func(route: Dictionary) -> bool: return cost > float(route.remaining_budget)):
		reason = "route_budget"
	return {"ok": reason.is_empty(), "reason": reason, "cost": cost,
		"local": local, "global": global, "routes": routes, "depth": _geometry.cell_info(cell).depth}


func _trap_axis(trap_id: String, cell: Vector2i) -> String:
	return _geometry.edge_axis_at(cell) if TrapCatalog.definition(trap_id).placement == "edge" else ""


func reserve(trap_id: String, cell: Vector2i, allow_monster_combination: bool = false, cancellation: GenerationCancellation = null, axis: String = "") -> Dictionary:
	var result := evaluate(trap_id, cell, allow_monster_combination, cancellation, axis)
	if GenerationCancellation.requested(cancellation):
		return {"ok": false, "reason": "cancelled"}
	if result.ok:
		if not _traps.has(cell):
			_traps[cell] = []
		_traps[cell].append({"trap_id": trap_id, "cost": result.cost, "existing": false, "edge_axis": (axis if not axis.is_empty() else _trap_axis(trap_id, cell))})
		_total_traps += float(result.cost)
		_reserved_count += 1
		for route_id in _routes_by_cell.get(cell, []):
			if not _route_crosses_edge(_route_paths[route_id], cell, (axis if not axis.is_empty() else _trap_axis(trap_id, cell))):
				continue
			_routes[route_id].trap_cost += float(result.cost)
			_routes[route_id].trap_count += 1
	return result


func is_trapped(cell: Vector2i, axis: String = "") -> bool:
	for entry: Dictionary in _traps.get(cell, []):
		if axis.is_empty() or entry.get("edge_axis", "").is_empty() or entry.edge_axis == axis:
			return true
	return false


func is_safe_reserved(cell: Vector2i) -> bool:
	return _safe_cells.has(cell)


func reserve_safe_approach(cell: Vector2i) -> bool:
	if _traps.has(cell) or _safe_cells.has(cell) or _geometry.position_info(cell).is_empty():
		return false
	_safe_cells[cell] = true
	return true


func evaluate_group(placements: Array[Dictionary], allow_monster_combination: bool = false, cancellation: GenerationCancellation = null) -> Dictionary:
	return _check_group(placements, allow_monster_combination, false, cancellation)


func reserve_group(placements: Array[Dictionary], allow_monster_combination: bool = false, cancellation: GenerationCancellation = null) -> Dictionary:
	return _check_group(placements, allow_monster_combination, true, cancellation)


func _check_group(placements: Array[Dictionary], allow_monster_combination: bool, commit: bool, cancellation: GenerationCancellation) -> Dictionary:
	var before_total := _total_traps
	var before_count := _reserved_count
	var before_routes := _routes.duplicate(true)
	var accepted: Array[Vector2i] = []
	var result := {"ok": true, "cost": 0.0, "reason": ""}
	if placements.is_empty():
		return {"ok": false, "reason": "empty_group"}
	for placement in placements:
		if not placement.get("trap_id") is String or not placement.get("cell") is Vector2i:
			result = {"ok": false, "reason": "invalid_placement"}
			break
		var evaluated := reserve(placement.trap_id, placement.cell, allow_monster_combination, cancellation, placement.get("edge_axis", ""))
		if not evaluated.ok:
			result = evaluated
			break
		accepted.append(placement.cell)
		result.cost += float(evaluated.cost)
	if GenerationCancellation.requested(cancellation):
		result = {"ok": false, "reason": "cancelled"}
	if not commit or not result.ok:
		for cell in accepted:
			_traps[cell].pop_back()
			if _traps[cell].is_empty():
				_traps.erase(cell)
		_total_traps = before_total
		_reserved_count = before_count
		_routes.assign(before_routes)
	return result


func diagnostic_summary() -> Dictionary:
	var types := {}
	var occupied_area := 0
	for cell: Vector2i in _traps:
		occupied_area += int(_area.has(cell))
		for entry: Dictionary in _traps[cell]:
			types[entry.trap_id] = int(types.get(entry.trap_id, 0)) + 1
	var routes: Array[Dictionary] = []
	for i in range(_route_paths.size()):
		var path: Array = _route_paths[i]
		var lengths: Array[int] = []
		var coordinates: Array = []
		var current := 0
		for cell: Vector2i in path:
			coordinates.append([cell.x, cell.y])
			if _traps.has(cell) or _encounters.has(cell):
				if current > 0:
					lengths.append(current)
				current = 0
			else:
				current += 1
		if current > 0:
			lengths.append(current)
		var totals := _routes[i].duplicate(true)
		totals["cells"] = coordinates
		totals["quiet_segment_lengths"] = lengths
		totals["combined_cost"] = float(totals.combat_cost) + float(totals.trap_cost)
		routes.append(totals)
	return {"eligible_cells": _area.size(), "trapped_eligible_cells": occupied_area,
		"density": float(occupied_area) / float(_area.size()) if not _area.is_empty() else 0.0,
		"all_type_counts": types, "routes": routes}

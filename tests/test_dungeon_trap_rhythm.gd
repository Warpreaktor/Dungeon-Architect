extends SceneTree


func _initialize() -> void:
	_test_limits_and_replay()
	_test_existing_and_safe()
	_test_progression()
	_test_generated_profiles()
	_test_monster_combinations()
	_test_graph_separation()
	_test_cancel_and_disabled()
	print("Dungeon trap rhythm: OK")
	quit()


func _map() -> DungeonMap:
	var map := DungeonMap.create_blank(64, 18)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 63):
		map.set_terrain(x, 5, "floor")
	for x in [9, 21, 33, 45, 57]:
		for y in range(6, 14):
			map.set_terrain(x, y, "floor")
		map.set_terrain(x + 1, 13, "floor")
		assert(map.place_entity("chest", x + 1, 13, {}, "reward_%d" % x))
	for x in [14, 26, 38, 50, 60]:
		assert(map.place_entity("door", x, 5, {"lock_id": LockCatalog.UNLOCKED}, "door_%d" % x))
	assert(map.place_entity("player_spawn", 1, 5))
	assert(map.place_entity("stairs_down", 62, 5))
	return map


func _parameters(overrides: Dictionary = {}) -> DungeonTrapParameters:
	var settings := {"density": 0.25, "entrance_protection_distance": 2, "trap_min_distance": 3, "reward_guard_probability": 0.4, "door_guard_probability": 0.4}
	settings.merge(overrides, true)
	var result := DungeonTrapParameters.prepare("sapper_nightmare", settings)
	assert(result.ok, str(result))
	return result.parameters


func _budget(map: DungeonMap, parameters: DungeonTrapParameters) -> DungeonTrapBudget:
	var rules := DungeonTrapBudget.RULES.duplicate() as DungeonTrapBudgetRules
	rules.reference_per_trap = 10.0
	rules.local_reference = 10.0
	return DungeonTrapBudget.create(map, parameters, 13, null, DungeonHeroForecast.PROFILE, [], [], null, rules)


func _run(map: DungeonMap, parameters: DungeonTrapParameters, seed_value: int, default_budget: bool = false) -> Dictionary:
	var budget := DungeonTrapBudget.create(map, parameters, seed_value) if default_budget else _budget(map, parameters)
	assert(budget != null)
	var rhythm := DungeonTrapRhythm.create(budget, seed_value)
	assert(rhythm != null)
	var results: Array[Dictionary] = []
	var counts := {}
	var depth_sum := 0.0
	var cost_sum := 0.0
	var complexity_sum := 0.0
	var bins := [{"count": 0, "cost": 0.0, "complexity": 0.0}, {"count": 0, "cost": 0.0, "complexity": 0.0}]
	var placed := 0
	var used := {}
	var history: Dictionary = budget.trap_entries()
	while true:
		var resolved := rhythm.next_pattern()
		if resolved.is_empty():
			break
		assert(results.size() <= budget.geometry().position_cells().size())
		results.append(resolved)
		counts[resolved.pattern_id] = int(counts.get(resolved.pattern_id, 0)) + 1
		for placement in resolved.placements:
			assert(not used.has(placement.cell))
			used[placement.cell] = true
			assert(budget.geometry().can_place(placement.trap_id, placement.cell))
			assert(budget.is_trapped(placement.cell))
			depth_sum += float(budget.geometry().cell_info(placement.cell).depth)
			complexity_sum += DungeonTrapPatternCatalog.definition(resolved.pattern_id).complexity
			cost_sum += budget.estimated_cost(placement.trap_id, placement.cell)
			var bin: Dictionary = bins[int(float(budget.geometry().cell_info(placement.cell).depth) >= 0.65)]
			bin.count += 1
			bin.cost += budget.estimated_cost(placement.trap_id, placement.cell)
			bin.complexity += DungeonTrapPatternCatalog.definition(resolved.pattern_id).complexity
			placed += 1
		for cell in resolved.safe_cells:
			assert(budget.is_safe_reserved(cell))
			assert(not used.has(cell))
			used[cell] = true
		_assert_local_history(resolved, results, history, budget)
	assert(budget.summary().reserved_count == placed)
	assert(placed <= budget.summary().target_count)
	assert(rhythm.next_pattern().is_empty())
	var guards := rhythm.guard_summary()
	assert(guards.guarded_rewards.size() <= maxi(guards.reward_limit, _existing_guard_count(map, false)))
	assert(guards.guarded_doors.size() <= maxi(guards.door_limit, _existing_guard_count(map, true)))
	for id in guards.safe_rewards:
		assert(id not in guards.guarded_rewards)
	var copy := map.copy_for_population()
	for resolved in results:
		for placement in resolved.placements:
			if placement.has("edge_axis"):
				assert(copy.place_edge_trap(placement.trap_id, placement.cell, placement.cell + DungeonMap.edge_direction(placement.edge_axis)))
			elif placement.door_id.is_empty():
				assert(copy.place_entity("trap", placement.cell.x, placement.cell.y, {"trap_id": placement.trap_id}))
			else:
				assert(copy.attach_door_trap(placement.door_id, placement.trap_id))
	for target in budget.geometry().targets():
		if not DungeonTrapPatterns.is_reward_target(target):
			continue
		var approaches := budget.geometry().approach_cells(target.id)
		assert(approaches.complete)
		var guarded := false
		for cell in approaches.cells:
			guarded = guarded or _has_trap(copy, cell)
		assert(guarded == (target.id in guards.guarded_rewards))
		if target.id in guards.safe_rewards:
			assert(not guarded)
	for cell in budget.geometry().reachable_doors():
		assert(_has_trap(copy, cell) == (budget.geometry().reachable_doors()[cell] in guards.guarded_doors))
	return {"results": results, "guards": guards, "count": placed, "depth_sum": depth_sum, "cost_sum": cost_sum, "complexity_sum": complexity_sum, "counts": counts, "bins": bins}


func _has_trap(map: DungeonMap, cell: Vector2i) -> bool:
	for entity in map.entities_at(cell.x, cell.y):
		if TrapCatalog.from_entity(entity) != null or TrapCatalog.from_door(entity) != null:
			return true
	return false


func _existing_guard_count(map: DungeonMap, doors: bool) -> int:
	var result := 0
	for entity in map.entities:
		if doors and entity.type == "door" and not DungeonMap.door_trap_id(entity).is_empty():
			result += 1
		if not doors and entity.type == "trap":
			result += 1
	return result


func _distances(geometry: DungeonTrapGeometry, cell: Vector2i, radius: int) -> Dictionary:
	var distances := {cell: 0}
	var pending: Array[Vector2i] = [cell]
	var head := 0
	while head < pending.size():
		var at := pending[head]
		head += 1
		if int(distances[at]) >= radius:
			continue
		for neighbor in geometry.route_neighbors(at):
			if not distances.has(neighbor):
				distances[neighbor] = int(distances[at]) + 1
				pending.append(neighbor)
	return distances


func _assert_local_history(resolved: Dictionary, results: Array[Dictionary], existing: Dictionary, budget: DungeonTrapBudget) -> void:
	var settings: Dictionary = budget.parameters().to_dict().settings
	var seen_patterns := {}
	for cell in resolved.cells:
		var distances := _distances(budget.geometry(), cell, budget.history_distance())
		for i in range(results.size() - 1):
			var prior := results[i]
			if prior.pattern_id == resolved.pattern_id and prior.cells.any(func(at: Vector2i) -> bool: return distances.has(at)):
				seen_patterns[i] = true
		for placement in resolved.placements:
			if placement.cell != cell:
				continue
			var type_count := 0
			for at in distances:
				for entry in existing.get(at, []):
					type_count += int(entry.trap_id == placement.trap_id)
			for prior in results:
				for other in prior.placements:
					if other.trap_id == placement.trap_id and distances.has(other.cell):
						type_count += 1
			assert(type_count <= int(settings.max_consecutive_type_repeats))
	assert(seen_patterns.size() < int(settings.max_consecutive_pattern_repeats))


func _test_limits_and_replay() -> void:
	var map := _map()
	var original := JSON.stringify(map.to_dict())
	var params := _parameters({"max_consecutive_pattern_repeats": 1, "max_consecutive_type_repeats": 2})
	var first := _run(map, params, 31)
	assert(first == _run(map, params, 31))
	assert(first.results != _run(map, params, 32).results)
	assert(first.count > 0 and first.counts.size() >= 3, str(first.counts))
	assert(first.guards.guarded_rewards.size() < 5 and first.guards.guarded_doors.size() < 5)
	assert(JSON.stringify(map.to_dict()) == original)
	var restricted := _run(map, _parameters({"reward_guard_probability": 0.0, "door_guard_probability": 0.0}), 4)
	assert(restricted.guards.guarded_rewards.is_empty() and restricted.guards.guarded_doors.is_empty())
	print("replay count: ", first.count, ", patterns: ", first.counts)


func _test_existing_and_safe() -> void:
	var map := _map()
	assert(map.attach_door_trap("door_14", "door_crossbow"))
	assert(map.place_entity("trap", 9, 13, {"trap_id": "spikes"}))
	var original := JSON.stringify(map.to_dict())
	var params := _parameters({"reward_guard_probability": 0.0, "door_guard_probability": 0.0})
	var result := _run(map, params, 7)
	assert(result.guards.guarded_rewards == ["reward_9"])
	assert(result.guards.guarded_doors == ["door_14"])
	assert(JSON.stringify(map.to_dict()) == original)
	assert("reward_9" not in result.guards.safe_rewards)
	params = _parameters({"reward_guard_probability": 1.0, "door_guard_probability": 1.0, "pattern_weights": {"safe_approach": 10.0, "reward_approach": 1.0, "door": 1.0, "corridor_single": 1.0}})
	result = _run(map, params, 13)
	assert(not result.guards.safe_rewards.is_empty())
	assert(result.guards.guarded_rewards.size() < 5 and result.guards.guarded_doors.size() < 5)


func _test_progression() -> void:
	var map := _map()
	var totals := {}
	for mode in ["uniform", "progressive"]:
		var placed := 0
		var depth := 0.0
		var cost := 0.0
		var complexity := 0.0
		var bins := [{"count": 0, "cost": 0.0, "complexity": 0.0}, {"count": 0, "cost": 0.0, "complexity": 0.0}]
		for seed_value in range(16):
			var result := _run(map, _parameters({"distribution_id": mode, "max_traps": 8}), seed_value)
			placed += int(result.count)
			depth += float(result.depth_sum)
			cost += float(result.cost_sum)
			complexity += float(result.complexity_sum)
			for i in range(2):
				for key in bins[i]:
					bins[i][key] += result.bins[i][key]
			if mode == "progressive":
				var geometry := DungeonTrapGeometry.analyze(map, _parameters({"distribution_id": mode}))
				for resolved in result.results:
					for placement in resolved.placements:
						var distribution := DungeonDistributionCatalog.definition(mode)
						var depth_at := float(geometry.cell_info(placement.cell).depth)
						assert(depth_at >= distribution.trap_quiet_depth)
						assert(DungeonTrapPatternCatalog.definition(resolved.pattern_id).complexity <= distribution.quality_ceiling(depth_at))
		assert(placed > 0)
		totals[mode] = {"count": placed, "depth": depth / placed, "cost": cost / placed, "complexity": complexity / placed, "bins": bins}
		print(mode, ": ", totals[mode])
	assert(totals.progressive.count == totals.uniform.count)
	assert(totals.progressive.depth > totals.uniform.depth, str(totals))
	var early: Dictionary = totals.progressive.bins[0]
	var late: Dictionary = totals.progressive.bins[1]
	assert(late.count > early.count and early.count > 0)
	assert(late.complexity / late.count > early.complexity / early.count)
	assert(late.cost / late.count > early.cost / early.count)


func _test_generated_profiles() -> void:
	var runs := 0
	var totals := {}
	var patterns := {}
	for layout in DungeonGenerationCatalog.list_ids():
		var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), layout, "42", false)
		assert(prepared.ok)
		var generated := DungeonGenerationService.generate(prepared.parameters)
		assert(generated.ok)
		var map: DungeonMap = generated.draft.map_data
		var geometry := DungeonTrapGeometry.analyze(map, _parameters())
		var cells := geometry.candidates("spikes")
		for i in [3, 5, 7]:
			if cells.size() > 10:
				var at := cells[cells.size() * i / 10]
				assert(map.place_entity("chest", at.x, at.y, {}, "test_reward_%d" % i))
		var original := JSON.stringify(map.to_dict())
		for profile_id in DungeonTrapCatalog.list_ids():
			for mode in DungeonDistributionCatalog.list_ids():
				var params: DungeonTrapParameters = DungeonTrapParameters.prepare(profile_id, {"distribution_id": mode}).parameters
				var result := _run(map, params, runs + 1, true)
				totals[profile_id] = int(totals.get(profile_id, 0)) + int(result.count)
				if profile_id == "sapper_nightmare":
					for id in result.counts:
						patterns[id] = true
				runs += 1
				assert(JSON.stringify(map.to_dict()) == original)
	assert(runs > 0 and patterns.size() >= 3, str(patterns))
	var previous := 0
	for id in DungeonTrapCatalog.list_ids():
		assert(int(totals[id]) > previous)
		previous = int(totals[id])
	print("generated profile runs: ", runs, ", counts: ", totals, ", high profile patterns: ", patterns.keys())


func _test_monster_combinations() -> void:
	var map := _map()
	assert(map.place_entity("monster", 34, 5, {"monster_id": "skeleton"}, "encounter"))
	var overrides := {"pattern_weights": {"monster_approach": 1.0, "retreat_route": 1.0}, "monster_combination_probability": 0.0}
	assert(_run(map, _parameters(overrides), 8).count == 0)
	overrides.monster_combination_probability = 1.0
	var result := _run(map, _parameters(overrides), 8)
	assert(result.count > 0)
	for resolved in result.results:
		assert(resolved.target_id == "encounter" and resolved.allow_monster_combination)


func _test_graph_separation() -> void:
	var map := DungeonMap.create_blank(24, 10)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 23):
		map.set_terrain(x, 3, "floor")
		map.set_terrain(x, 5, "floor")
	map.set_terrain(22, 4, "floor")
	assert(map.place_entity("player_spawn", 1, 3))
	assert(map.place_entity("stairs_down", 1, 5))
	var params := _parameters({"density": 1.0, "trap_min_distance": 1, "pattern_weights": {"corridor_single": 1.0}, "trap_weights": {"spikes": 1.0}, "max_consecutive_pattern_repeats": 1, "max_consecutive_type_repeats": 1})
	var found := false
	for seed_value in range(6):
		var result := _run(map, params, seed_value)
		for first in result.results:
			for second in result.results:
				if first.cells[0].y != second.cells[0].y and absi(first.cells[0].x - second.cells[0].x) <= 2:
					found = true
	assert(found)


func _test_cancel_and_disabled() -> void:
	var map := _map()
	var budget := _budget(map, _parameters())
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	assert(DungeonTrapRhythm.create(budget, 3, cancellation) == null)
	var rhythm := DungeonTrapRhythm.create(budget, 3)
	var before := budget.summary()
	assert(rhythm.next_pattern(cancellation).is_empty())
	assert(budget.summary() == before)
	seed(771)
	var expected := randi()
	seed(771)
	assert(not rhythm.next_pattern().is_empty())
	assert(randi() == expected)
	var disabled := _budget(map, _parameters({"enabled": false}))
	assert(DungeonTrapRhythm.create(disabled, 3).next_pattern().is_empty())

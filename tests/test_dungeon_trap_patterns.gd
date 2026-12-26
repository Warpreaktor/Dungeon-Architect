extends SceneTree


func _initialize() -> void:
	_test_catalog()
	_test_patterns()
	_test_reward_approaches()
	_test_group_atomicity()
	_test_generated_candidates()
	print("Dungeon trap patterns: OK")
	quit()


func _parameters(overrides: Dictionary = {}) -> DungeonTrapParameters:
	var settings := {"density": 0.3, "entrance_protection_distance": 1, "trap_min_distance": 3, "trap_weights": {"saws": 1.0, "spikes": 1.0, "door_crossbow": 1.0}}
	settings.merge(overrides, true)
	var prepared := DungeonTrapParameters.prepare("sapper_nightmare", settings)
	assert(prepared.ok, str(prepared))
	return prepared.parameters


func _corridor() -> DungeonMap:
	var map := DungeonMap.create_blank(64, 12)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 63):
		map.set_terrain(x, 5, "floor")
	assert(map.place_entity("player_spawn", 1, 5))
	assert(map.place_entity("stairs_down", 62, 5))
	return map


func _budget(map: DungeonMap, parameters: DungeonTrapParameters) -> DungeonTrapBudget:
	var rules := DungeonTrapBudget.RULES.duplicate() as DungeonTrapBudgetRules
	rules.reference_per_trap = 10.0
	rules.local_reference = 10.0
	var combat := DungeonCombatLoad.RULES.duplicate() as DungeonCombatLoadRules
	combat.samples = 2
	return DungeonTrapBudget.create(map, parameters, 13, null, DungeonHeroForecast.PROFILE, [], [], null, rules, combat)


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	return rng


func _find(candidates: Array[Dictionary], cell: Vector2i, target_id: String = "") -> Dictionary:
	for candidate in candidates:
		if candidate.cells[0] == cell and candidate.target_id == target_id:
			return candidate
	return {}


func _test_catalog() -> void:
	assert(DungeonTrapPatternCatalog.list_ids() == ["corner", "corridor_single", "door", "double_trap", "edge_single", "monster_approach", "retreat_route", "reward_approach", "safe_approach"])
	for id in DungeonTrapCatalog.list_ids():
		var profile := DungeonTrapCatalog.definition(id)
		for pattern_id in profile.settings().pattern_weights:
			assert(DungeonTrapPatternCatalog.definition(pattern_id).is_valid())
	assert(not DungeonTrapParameters.prepare("sapper_nightmare", {"pattern_weights": {"unknown": 1.0}}).ok)
	assert(_parameters({"pattern_weights": {"safe_approach": 1.0}}).trap_target(1000) == 0)
	var invalid := DungeonTrapPatternCatalog.definition("double_trap").duplicate() as DungeonTrapPattern
	invalid.pair_min_distance = invalid.pair_max_distance + 1
	assert(not invalid.is_valid())
	invalid = DungeonTrapPatternCatalog.definition("safe_approach").duplicate() as DungeonTrapPattern
	invalid.anchor_kind = "cell"
	assert(not invalid.is_valid())


func _test_patterns() -> void:
	var map := _corridor()
	for y in range(6, 10):
		map.set_terrain(12, y, "floor")
	map.set_terrain(13, 9, "floor")
	assert(map.place_entity("door", 21, 5, {"lock_id": LockCatalog.UNLOCKED}, "door"))
	assert(map.place_entity("monster", 35, 5, {"monster_id": "skeleton"}, "encounter"))
	assert(map.place_entity("chest", 46, 5, {"variant": "weapon_rack"}, "rack"))
	assert(map.place_entity("trap", 55, 5, {"trap_id": "spikes"}, "author"))
	var original := JSON.stringify(map.to_dict())
	var parameters := _parameters()
	var budget := _budget(map, parameters)
	assert(budget != null)
	var patterns := DungeonTrapPatterns.create(budget.geometry(), parameters)
	assert(patterns != null)
	for id in parameters.allowed_pattern_ids():
		var candidates := patterns.candidates(id)
		assert(not candidates.is_empty(), id)
		assert(candidates == patterns.candidates(id))
		for candidate in candidates:
			for cell in candidate.cells:
				assert(not budget.geometry().position_info(cell).is_empty())
				assert(cell != Vector2i(55, 5) and cell != Vector2i(1, 5))
		print(id, ": ", candidates.size())
	var door := patterns.resolve(_find(patterns.candidates("door"), Vector2i(21, 5)), budget, _rng())
	assert(not door.is_empty() and door.placements == [{"trap_id": "door_crossbow", "cell": Vector2i(21, 5), "door_id": "door"}])
	assert(not _find(patterns.candidates("corner"), Vector2i(12, 9)).is_empty())
	var encounter := patterns.resolve(_find(patterns.candidates("monster_approach"), Vector2i(34, 5), "encounter"), budget, _rng())
	assert(not encounter.is_empty() and encounter.allow_monster_combination)
	assert(not _find(patterns.candidates("retreat_route"), Vector2i(33, 5), "encounter").is_empty())
	assert(_find(patterns.candidates("retreat_route"), Vector2i(36, 5), "encounter").is_empty())
	var reward := patterns.resolve(_find(patterns.candidates("reward_approach"), Vector2i(45, 5), "rack"), budget, _rng())
	assert(not reward.is_empty() and reward.approach_requirement == DungeonTrapGeometry.ApproachRequirement.REQUIRED)
	var forged := reward.duplicate(true)
	forged.cells[0] = Vector2i(12, 5)
	assert(patterns.resolve(forged, budget, _rng()).is_empty())
	assert(not patterns.reserve(forged, budget).ok)
	var safe := patterns.resolve(_find(patterns.candidates("safe_approach"), Vector2i(45, 5), "rack"), budget, _rng())
	assert(not safe.is_empty() and safe.placements.is_empty() and safe.cost == 0.0)
	var before := budget.summary()
	assert(patterns.reserve(safe, budget).ok)
	assert(budget.summary() == before and budget.is_safe_reserved(Vector2i(45, 5)))
	assert(not patterns.reserve(reward, budget).ok)
	assert(patterns.resolve(_find(patterns.candidates("reward_approach"), Vector2i(45, 5), "rack"), budget, _rng()).is_empty())
	assert(patterns.reserve(door, budget).ok)
	assert(budget.summary().reserved_count == 1)
	assert(JSON.stringify(map.to_dict()) == original)
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	assert(patterns.candidates("double_trap", cancel).is_empty())
	assert(patterns.resolve(door, budget, _rng(), cancel).is_empty())
	var low_parameters: DungeonTrapParameters = DungeonTrapParameters.prepare("creaking_floorboards").parameters
	var low := DungeonTrapPatterns.create(DungeonTrapGeometry.analyze(map, low_parameters), low_parameters)
	assert(low.candidates("double_trap").is_empty())


func _test_reward_approaches() -> void:
	var map := _corridor()
	for x in range(25, 30):
		map.set_terrain(x, 6, "floor")
	assert(map.place_entity("chest", 27, 5, {}, "chest"))
	var parameters := _parameters()
	var budget := _budget(map, parameters)
	var patterns := DungeonTrapPatterns.create(budget.geometry(), parameters)
	var candidate := _find(patterns.candidates("reward_approach"), Vector2i(26, 5), "chest")
	assert(not candidate.is_empty())
	var resolved := patterns.resolve(candidate, budget, _rng())
	assert(not resolved.is_empty() and resolved.approach_requirement == DungeonTrapGeometry.ApproachRequirement.AVOIDABLE)
	assert(map.place_entity("trap", 26, 5, {"trap_id": "spikes"}))
	budget = _budget(map, parameters)
	patterns = DungeonTrapPatterns.create(budget.geometry(), parameters)
	assert(_find(patterns.candidates("safe_approach"), Vector2i(26, 5), "chest").is_empty())


func _test_group_atomicity() -> void:
	var map := _corridor()
	var parameters := _parameters()
	var budget := _budget(map, parameters)
	var patterns := DungeonTrapPatterns.create(budget.geometry(), parameters)
	var candidate := _find(patterns.candidates("double_trap"), Vector2i(12, 5))
	assert(not candidate.is_empty())
	var before := budget.summary()
	var routes := budget.route_budgets_at(Vector2i(12, 5))
	var resolved := patterns.resolve(candidate, budget, _rng())
	assert(not resolved.is_empty() and resolved.placements.size() == 2)
	assert(resolved == patterns.resolve(candidate, budget, _rng()))
	assert(budget.summary() == before and budget.route_budgets_at(Vector2i(12, 5)) == routes)
	assert(is_equal_approx(resolved.cost, float(budget.evaluate("spikes", resolved.cells[0]).cost) + float(budget.evaluate("spikes", resolved.cells[1]).cost)))
	var bad: Array[Dictionary] = [{"trap_id": "spikes", "cell": Vector2i(12, 5)}, {"trap_id": "spikes", "cell": Vector2i(13, 5)}]
	assert(not budget.reserve_group(bad).ok)
	assert(budget.summary() == before and budget.route_budgets_at(Vector2i(12, 5)) == routes and not budget.is_trapped(Vector2i(12, 5)))
	assert(patterns.reserve(resolved, budget).ok)
	assert(budget.summary().reserved_count == 2 and is_equal_approx(budget.summary().trap_cost, resolved.cost))
	parameters = _parameters({"max_traps": 1})
	budget = _budget(map, parameters)
	patterns = DungeonTrapPatterns.create(budget.geometry(), parameters)
	assert(patterns.resolve(_find(patterns.candidates("double_trap"), Vector2i(12, 5)), budget, _rng()).is_empty())
	assert(budget.summary().reserved_count == 0)


func _test_generated_candidates() -> void:
	var count := 0
	for profile_id in DungeonGenerationCatalog.list_ids():
		for seed_value in ["42", "12345"]:
			var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, seed_value, false)
			assert(prepared.ok)
			var generated := DungeonGenerationService.generate(prepared.parameters)
			assert(generated.ok)
			var map: DungeonMap = generated.draft.map_data
			var parameters: DungeonTrapParameters = DungeonTrapParameters.prepare("sapper_nightmare").parameters
			var initial := DungeonTrapGeometry.analyze(map, parameters)
			var cells := initial.candidates("spikes")
			if cells.size() > 2:
				var at := cells[floori(cells.size() / 2.0)]
				assert(map.place_entity("chest", at.x, at.y, {}, "test_reward"))
			var snapshot := JSON.stringify(map.to_dict())
			var budget := DungeonTrapBudget.create(map, parameters, 123)
			assert(budget != null)
			var patterns := DungeonTrapPatterns.create(budget.geometry(), parameters)
			for id in parameters.allowed_pattern_ids():
				var proposals := patterns.candidates(id)
				var resolved := {}
				for candidate in proposals.slice(0, 8):
					resolved = patterns.resolve(candidate, budget, _rng())
					if not resolved.is_empty():
						break
				if resolved.is_empty():
					continue
				var copy := map.copy_for_population()
				for placement in resolved.placements:
					if placement.has("edge_axis"):
						assert(copy.place_edge_trap(placement.trap_id, placement.cell, placement.cell + DungeonMap.edge_direction(placement.edge_axis)))
					elif placement.door_id.is_empty():
						assert(copy.place_entity("trap", placement.cell.x, placement.cell.y, {"trap_id": placement.trap_id}))
					else:
						assert(copy.attach_door_trap(placement.door_id, placement.trap_id))
				count += 1
			assert(JSON.stringify(map.to_dict()) == snapshot)
	assert(count > 0)
	print("Resolved patterns on generated maps: ", count)

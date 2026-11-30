extends SceneTree


func _initialize() -> void:
	_test_pressure()
	_test_routes_and_rewards()
	_test_difficulty_budget()
	_test_generated_rewards()
	_test_keys_and_invalid()
	_test_empty_and_linear()
	print("Dungeon exploration balance: OK")
	quit()


func _test_pressure() -> void:
	var load := {"minimum_damage": 100.0, "expected": {"enemy_hp_damage": 50.0, "incoming_raw_damage": 40.0, "health_restore_needed": 20.0, "energy_restore_needed": 10.0, "durability_loss": 5.0}}
	var initial := {"health": 20.0, "healing_reserve": 10.0, "energy": 5.0, "durability": 20.0}
	var pressure := DungeonExplorationBalance.resource_pressure(load, initial)
	assert(pressure.damage == 0.5 and is_equal_approx(pressure.health, 0.4))
	for key in load.expected:
		load.expected[key] *= 100.0
	load.minimum_damage *= 100.0
	for key in initial:
		initial[key] *= 100.0
	assert(DungeonExplorationBalance.resource_pressure(load, initial) == pressure)
	assert(DungeonExplorationBalance.resource_pressure(load, {}).pressure == 1.0)
	assert(DungeonExplorationBalance.resource_pressure({}, {}).pressure == 0.0)


func _map() -> DungeonMap:
	var map := DungeonMap.create_blank(12, 8)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 11):
		assert(map.set_terrain(x, 4, "floor"))
	for y in range(1, 4):
		assert(map.set_terrain(5, y, "floor"))
	for y in range(5, 7):
		assert(map.set_terrain(6, y, "floor"))
	assert(map.place_entity("player_spawn", 1, 4))
	assert(map.place_entity("stairs_down", 10, 4, {}, "exit"))
	return map


func _parameters(overrides: Dictionary = {}) -> DungeonTreasureParameters:
	var result := DungeonTreasureParameters.prepare("stashes", overrides)
	assert(result.ok)
	return result.parameters


func _hero_profile() -> DungeonHeroForecastProfile:
	var profile := DungeonHeroForecast.PROFILE.duplicate(true) as DungeonHeroForecastProfile
	profile.starting_rewards = [{"item_id": "sword", "quantity": 1}]
	profile.use_combat_buffs = false
	return profile


func _test_routes_and_rewards() -> void:
	var map := _map()
	assert(map.place_entity("monster", 3, 4, {"monster_id": "skeleton"}, "first"))
	assert(map.place_population_monster(["skeleton", "skeleton"], Vector2i(8, 4), "second"))
	assert(map.place_entity("chest", 5, 1, {}, "branch_a"))
	assert(map.set_chest_contents("branch_a", ["greatsword", "potion_health_small"], 0, false, true, {"greatsword": 1, "potion_health_small": 5}))
	assert(map.place_entity("chest", 6, 6, {}, "branch_b"))
	assert(map.set_chest_contents("branch_b", ["greatsword", "potion_health_small"], 0, false, false, {"greatsword": 1, "potion_health_small": 5}))
	var before := map.to_dict().duplicate(true)
	var rules := DungeonCombatLoad.RULES.duplicate() as DungeonCombatLoadRules
	rules.samples = 12
	var parameters := _parameters({"budget_multiplier": 0.0})
	var cells: Array[Vector2i] = []
	var result := DungeonExplorationBalance.plan(map, cells, parameters, "inferno", 19, null, _hero_profile(), rules)
	assert(result.ok, str(result))
	assert(result.comparisons.size() == 3 and result.load.minimum_damage > 0)
	assert(result.comparisons[0].detour_cell == DungeonProgression.NO_CELL)
	var direct: Dictionary = result.comparisons[0]
	for comparison in result.comparisons.slice(1):
		assert(comparison.detour_cell in [Vector2i(5, 1), Vector2i(6, 6)])
		assert(comparison.route.size() > direct.route.size())
		assert(DungeonReachability.route_is_traversable(map, comparison.route))
		assert(comparison.completion_probability >= direct.completion_probability)
		var second_stage: Dictionary = comparison.forecast.stages.filter(func(stage: Dictionary) -> bool: return stage.cell == Vector2i(8, 4)).front()
		assert(second_stage.prepared.heroes.volcha.equipment.main_hand.greatsword == 1.0)
		assert(second_stage.consumed.get("potion_health_small", 0.0) > 0.0)
	print("Direct completion: ", direct.completion_probability, "; detours: ", result.comparisons[1].completion_probability, " / ", result.comparisons[2].completion_probability)
	assert(map.to_dict() == before)
	assert(result == DungeonExplorationBalance.plan(map, cells, parameters, "inferno", 19, null, _hero_profile(), rules))


func _test_difficulty_budget() -> void:
	var map := _map()
	var cells: Array[Vector2i] = [Vector2i(3, 4), Vector2i(4, 4), Vector2i(5, 4), Vector2i(5, 1), Vector2i(5, 2), Vector2i(6, 6), Vector2i(6, 5), Vector2i(8, 4), Vector2i(9, 4)]
	var parameters := _parameters({"category_weights": {"consumable": 1.0}, "budget_multiplier": 2.0})
	var rules := DungeonCombatLoad.RULES.duplicate() as DungeonCombatLoadRules
	rules.samples = 2
	var light := DungeonExplorationBalance.plan(map, cells, parameters, "rustles", 7, null, _hero_profile(), rules)
	assert(light.ok, str(light))
	var heavy := DungeonExplorationBalance.plan(map, cells, parameters, "inferno", 7, null, _hero_profile(), rules)
	assert(heavy.ok, str(heavy))
	assert(light.reference_budget == heavy.reference_budget)
	assert(light.load_multiplier == 1.0 and heavy.load_multiplier == 1.0)
	assert(light.plan.budget == heavy.plan.budget and heavy.branch_budget_fraction > light.branch_budget_fraction)
	assert(heavy.branch_value > light.branch_value, str([light.branch_value, heavy.branch_value]))
	for result in [light, heavy]:
		assert(result.branch_value <= result.plan.available * result.branch_budget_fraction)
		assert(result.main_value <= result.plan.available * (1.0 - result.branch_budget_fraction))
	var fractions := DungeonExplorationBalance.RULES.duplicate(true) as DungeonExplorationBalanceRules
	for fraction in [0.0, 1.0]:
		fractions.branch_budget_fractions["inferno"] = fraction
		var extreme := DungeonExplorationBalance.plan(map, cells, parameters, "inferno", 7, null, _hero_profile(), rules, null, fractions)
		assert(extreme.ok)
		assert(extreme.branch_value == 0.0 if fraction == 0.0 else extreme.main_value == 0.0)
	print("Branch values, rustles / inferno: ", light.branch_value, " / ", heavy.branch_value)
	assert(map.place_entity("monster", 7, 4, {"monster_id": "skeleton"}, "threat"))
	var loaded := DungeonExplorationBalance.plan(map, cells, parameters, "inferno", 7, null, _hero_profile(), rules)
	assert(loaded.ok and loaded.load_multiplier > 1.0 and loaded.reference_budget > heavy.reference_budget)
	assert(loaded.plan.allocated <= loaded.plan.available)
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	assert(DungeonExplorationBalance.plan(map, cells, parameters, "inferno", 7, null, _hero_profile(), rules, cancel).error == "cancelled")


func _test_generated_rewards() -> void:
	var map := _map()
	assert(map.place_entity("monster", 3, 4, {"monster_id": "skeleton"}, "first"))
	assert(map.place_population_monster(["skeleton", "skeleton", "skeleton"], Vector2i(8, 4), "second"))
	var cells: Array[Vector2i] = [Vector2i(4, 4), Vector2i(5, 1), Vector2i(5, 2), Vector2i(6, 6), Vector2i(6, 5), Vector2i(9, 4)]
	var parameters := _parameters({"category_weights": {"consumable": 1.0}, "budget_multiplier": 2.0})
	var rules := DungeonCombatLoad.RULES.duplicate() as DungeonCombatLoadRules
	rules.samples = 8
	var improved := 0
	var gain := 0.0
	var before := map.to_dict().duplicate(true)
	for seed_value in range(8):
		var result := DungeonExplorationBalance.plan(map, cells, parameters, "inferno", seed_value, null, _hero_profile(), rules)
		assert(result.ok, str(result))
		assert(result.comparisons.size() > 1 and result.branch_value > 0.0)
		gain += result.best_exploration_gain
		if result.best_exploration_gain > 0.0:
			improved += 1
		assert(result.plan.allocated <= result.plan.available)
		for slot in result.plan.allocations:
			assert(slot.value <= slot.budget and DungeonRewardValue.evaluate_rewards(slot.rewards).value == slot.value)
	print("Generated rewards: improved seeds ", improved, "/8; average best gain: ", gain / 8.0)
	assert(improved > 0 and map.to_dict() == before)


func _test_keys_and_invalid() -> void:
	var map := _map()
	assert(map.place_entity("door", 7, 4, {"lock_id": "key"}, "lock"))
	assert(map.place_entity("key", 5, 1, {}, "key"))
	var result := DungeonExplorationBalance.plan(map, [], _parameters(), "restless", 5)
	assert(result.ok, str(result))
	assert(result.direct_route_requires_key_detour and not result.comparisons.is_empty())
	for comparison in result.comparisons:
		assert(DungeonReachability.route_is_traversable(map, comparison.route))
	var source := GameSession.create_forecast_party(["volcha"])
	assert(source._receive_item("key", 1) == 1)
	var source_before := source.party_state_snapshot()
	var with_key := DungeonExplorationBalance.plan(map, [], _parameters(), "restless", 5, source)
	assert(with_key.ok and not with_key.direct_route_requires_key_detour)
	assert(source.party_state_snapshot() == source_before)
	assert(not DungeonExplorationBalance.plan(map, [Vector2i.ZERO], _parameters(), "inferno", 5).ok)
	assert(not DungeonExplorationBalance.plan(map, [], _parameters(), "unknown", 5).ok)


func _test_empty_and_linear() -> void:
	var map := DungeonMap.create_blank(8, 3)
	for row in map.terrain:
		row.fill("wall")
	var empty := DungeonExplorationBalance.plan(map, [], _parameters(), "inferno", 6)
	assert(empty.ok and empty.plan.allocated == 0.0 and empty.comparisons.is_empty())
	for x in range(1, 7):
		assert(map.set_terrain(x, 1, "floor"))
	var cells: Array[Vector2i] = [Vector2i(3, 1), Vector2i(5, 1)]
	var linear := DungeonExplorationBalance.plan(map, cells, _parameters(), "inferno", 6)
	assert(linear.ok and not linear.exploration_gain_available and linear.branch_value == 0.0)
	assert(linear.comparisons.size() == 1 and linear.comparisons[0].completion_probability == 1.0)
	var total := 0.0
	for slot in linear.plan.allocations:
		total += slot.value
	assert(total == linear.main_value and linear.main_value <= linear.plan.available)

extends SceneTree


func _initialize() -> void:
	_test_danger()
	_test_budget()
	_test_forecast()
	_test_global_limit()
	_test_limits_and_combinations()
	print("Dungeon trap budget: OK")
	quit()


func _test_danger() -> void:
	var baseline := DungeonHeroForecast.prepare_baseline(null, DungeonHeroForecast.PROFILE)
	var spikes := TrapCatalog.definition("spikes")
	var slab := TrapCatalog.definition("stone_slab")
	var crossbow := TrapCatalog.definition("door_crossbow")
	var before := DungeonHeroForecast.snapshot(baseline)
	var spike_estimate := DungeonTrapDanger.estimate(spikes, baseline, true)
	var slab_estimate := DungeonTrapDanger.estimate(slab, baseline, true)
	assert(not spike_estimate.is_empty() and not slab_estimate.is_empty())
	assert(spike_estimate.members[0].failure.periodic_hp_loss > 0.0)
	assert(slab_estimate.members[0].failure.periodic_hp_loss == 0.0)
	assert(slab_estimate.crossing.hp_loss > spike_estimate.crossing.hp_loss)
	assert(spike_estimate.crossing.durability_loss == 0.0)
	assert(DungeonHeroForecast.snapshot(baseline) == before)
	var equipped := baseline.copy_for_forecast()
	assert(equipped._receive_item("armor_leather_vest", 1) == 1)
	if EquipmentSlotRules.equipped_item_id(equipped.hero, "body") != "armor_leather_vest":
		assert(equipped.equip_item("armor_leather_vest"))
	var equipped_before := DungeonHeroForecast.snapshot(equipped)
	var armored := DungeonTrapDanger.estimate(slab, equipped, true)
	assert(armored.members[0].failure.direct_hp_loss <= slab_estimate.members[0].failure.direct_hp_loss)
	assert(armored.crossing.durability_loss == 0.0 and DungeonHeroForecast.snapshot(equipped) == equipped_before)
	var known := DungeonTrapDanger.estimate(spikes, baseline, false)
	assert(known.detected and not known.disarm_options.is_empty())
	assert(known.best_disarm_probability == spikes.check_probability(baseline.hero, true))
	assert(spike_estimate.detected == spikes.can_detect(baseline.hero))
	var successes := 0
	for roll in range(1, spikes.check_die_sides + 1):
		successes += int(spikes.check_roll(baseline.hero, roll, true))
	assert(is_equal_approx(float(successes) / spikes.check_die_sides, known.best_disarm_probability))
	var party := GameSession.create_forecast_party(["varg", "greb", "luma", "burolom"])
	assert(party != null)
	var floor_estimate := DungeonTrapDanger.estimate(spikes, party, true)
	var door_estimate := DungeonTrapDanger.estimate(crossbow, party, true)
	assert(floor_estimate.targets == 4 and door_estimate.targets == 1)
	assert(is_equal_approx(door_estimate.crossing.hp_loss, door_estimate.members[0].failure.hp_loss * (1.0 - door_estimate.members[0].avoid_probability)))
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	assert(DungeonTrapDanger.estimate(spikes, party, true, cancel).is_empty())
	print("Trap risk: spikes=", spike_estimate.crossing, "; slab=", slab_estimate.crossing, "; four heroes=", floor_estimate.crossing)


func _map() -> DungeonMap:
	var map := DungeonMap.create_blank(64, 5)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 63):
		map.set_terrain(x, 2, "floor")
	assert(map.place_entity("player_spawn", 1, 2))
	assert(map.place_entity("stairs_down", 62, 2))
	return map


func _params(overrides: Dictionary = {}) -> DungeonTrapParameters:
	var settings := {"density": 0.2, "entrance_protection_distance": 1, "trap_min_distance": 3}
	settings.merge(overrides, true)
	var result := DungeonTrapParameters.prepare("sapper_nightmare", settings)
	assert(result.ok)
	return result.parameters


func _test_budget() -> void:
	var map := _map()
	var parameters := _params()
	var empty := DungeonTrapBudget.create(map, parameters, 99)
	assert(empty != null and empty.summary().remaining_count > 0)
	var area: Array[Vector2i] = []
	for x in range(17, 34):
		area.append(Vector2i(x, 2))
	var before_region := empty.region_budget(area)
	var at := Vector2i(25, 2)
	assert(empty.evaluate("spikes", at).ok)
	assert(empty.evaluate("stone_slab", at).cost > empty.evaluate("spikes", at).cost)
	assert(map.place_population_monster(["skeleton", "skeleton"], Vector2i(26, 2), "group"))
	assert(map.place_entity("trap", 16, 2, {"trap_id": "spikes"}, "author"))
	assert(map.place_entity("door", 40, 2, {"lock_id": LockCatalog.UNLOCKED}, "door"))
	assert(map.attach_door_trap("door", "door_crossbow"))
	var original := JSON.stringify(map.to_dict())
	var dense := DungeonTrapBudget.create(map, parameters, 99)
	assert(dense != null)
	var after_region := dense.region_budget(area)
	assert(after_region.enemy_count == 2 and after_region.encounter_count == 1)
	assert(after_region.combat_cost > 0.0 and after_region.remaining_budget < before_region.remaining_budget)
	assert(dense.summary().existing_count == 2 and dense.summary().trap_cost > 0.0)
	assert(not dense.evaluate("spikes", Vector2i(17, 2)).ok)
	assert(dense.evaluate("spikes", at).reason == "combat_buffer")
	assert(dense.evaluate("spikes", at, true).ok)
	assert(not dense.evaluate("door_crossbow", Vector2i(40, 2)).ok)
	var route_before := dense.route_budgets_at(Vector2i(7, 2))[0]
	var reserved := dense.reserve("spikes", Vector2i(7, 2))
	assert(reserved.ok, str(reserved))
	assert(dense.summary().reserved_count == 1 and dense.summary().existing_count == 2)
	var route_after := dense.route_budgets_at(Vector2i(7, 2))[0]
	assert(route_after.trap_count == route_before.trap_count + 1)
	assert(is_equal_approx(route_after.trap_cost - route_before.trap_cost, reserved.cost))
	assert(not dense.reserve("spikes", Vector2i(7, 2)).ok)
	assert(not dense.reserve("spikes", Vector2i(8, 2)).ok)
	assert(dense.summary().reserved_count == 1)
	assert(JSON.stringify(map.to_dict()) == original)
	var repeat := DungeonTrapBudget.create(map, parameters, 99)
	assert(repeat.summary().existing_count == 2 and repeat.forecast() == dense.forecast())
	var disabled := DungeonTrapBudget.create(map, _params({"enabled": false}), 99)
	assert(disabled != null and disabled.summary().remaining_count == 0 and disabled.summary().existing_count == 2)
	var capped := DungeonTrapBudget.create(map, _params({"max_traps": 1}), 99)
	assert(capped != null and capped.summary().remaining_count == 0 and capped.summary().existing_count == 2)
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	assert(DungeonTrapBudget.create(map, parameters, 99, null, DungeonHeroForecast.PROFILE, [], [], cancel) == null)
	print("Region risk before=", before_region, " after=", after_region)


func _test_forecast() -> void:
	var map := _map()
	var profile := DungeonHeroForecast.PROFILE.duplicate(true) as DungeonHeroForecastProfile
	profile.starting_rewards = [{"item_id": "armor_canvas_jacket", "quantity": 1}]
	assert(map.place_entity("chest", 10, 2, {}, "reward"))
	assert(map.set_chest_contents("reward", ["potion_health_small"], 5, false, false, {"potion_health_small": 4}))
	var budget := DungeonTrapBudget.create(map, _params(), 71, null, profile)
	assert(budget != null and not budget.forecast().is_empty())
	assert(budget.forecast().stages.any(func(stage: Dictionary) -> bool: return stage.cell == Vector2i(10, 2) and stage.after.get("healing_reserve", 0.0) > 0.0))
	assert(budget._state_at(Vector2i(11, 2)).healing_reserve > budget._state_at(Vector2i(9, 2)).healing_reserve)


func _test_limits_and_combinations() -> void:
	var map := _map()
	var combat_rules := DungeonCombatLoad.RULES.duplicate() as DungeonCombatLoadRules
	combat_rules.samples = 2
	var previous_count := -1
	var previous_budget := -1.0
	for id in DungeonTrapCatalog.list_ids():
		var parameters: DungeonTrapParameters = DungeonTrapParameters.prepare(id).parameters
		var budget := DungeonTrapBudget.create(map, parameters, 13, null, DungeonHeroForecast.PROFILE, [], [], null, DungeonTrapBudget.RULES, combat_rules)
		assert(budget != null)
		var summary := budget.summary()
		assert(summary.target_count >= previous_count and summary.budget >= previous_budget)
		previous_count = summary.target_count
		previous_budget = summary.budget
	var insufficient := DungeonTrapBudget.RULES.duplicate() as DungeonTrapBudgetRules
	insufficient.reference_per_trap = 0.001
	var low := DungeonTrapBudget.create(map, _params(), 13, null, DungeonHeroForecast.PROFILE, [], [], null, insufficient, combat_rules)
	assert(low.summary().remaining_count > 0)
	assert(low.evaluate("spikes", Vector2i(8, 2)).reason == "danger_budget")
	assert(low.summary().reserved_count == 0)
	assert(map.place_entity("monster", 30, 2, {"monster_id": "kadavr"}, "heavy"))
	var dense := DungeonTrapBudget.create(map, _params(), 13, null, DungeonHeroForecast.PROFILE, [], [], null, DungeonTrapBudget.RULES, combat_rules)
	assert(dense != null)
	var heavy := dense.evaluate("spikes", Vector2i(29, 2), true)
	assert(heavy.reason == "heavy_combat_buffer", str(heavy))
	assert(not dense.evaluate("spikes", Vector2i(31, 2), true).ok)
	assert(dense.evaluate("spikes", Vector2i(8, 2)).ok)
	var source := GameSession.create_forecast_party(["varg", "greb"])
	var before := source.party_state_snapshot()
	var floor_before := source.floor_state_snapshot()
	var random_before := source.trap_random.state
	var party_budget := DungeonTrapBudget.create(map, _params(), 13, source, DungeonHeroForecast.PROFILE, [], [], null, DungeonTrapBudget.RULES, combat_rules)
	assert(party_budget != null and party_budget.estimate_type("spikes").targets == 2)
	assert(source.party_state_snapshot() == before and source.floor_state_snapshot() == floor_before and source.trap_random.state == random_before)


func _test_global_limit() -> void:
	var map := _map()
	var rules := DungeonTrapBudget.RULES.duplicate() as DungeonTrapBudgetRules
	rules.reference_per_trap = 0.001
	var budget := DungeonTrapBudget.create(map, _params(), 71, null, DungeonHeroForecast.PROFILE, [], [], null, rules)
	assert(budget != null and budget.summary().remaining_count > 0)
	var result := budget.evaluate("spikes", Vector2i(12, 2))
	assert(not result.ok and result.reason == "danger_budget")
	assert(result.cost > result.global.remaining_budget and result.cost <= result.local.budget and result.local.remaining_budget == result.global.remaining_budget)
	assert(not budget.reserve("spikes", Vector2i(12, 2)).ok)
	assert(budget.summary().reserved_count == 0)

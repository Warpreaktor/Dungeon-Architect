extends SceneTree


func _initialize() -> void:
	_test_progression()
	_test_existing()
	_test_forecast()
	_test_route_difficulty()
	_test_invalid()
	print("Dungeon reward budget: OK")
	quit()


func _map() -> DungeonMap:
	var map := DungeonMap.create_blank(24, 5)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 23):
		assert(map.set_terrain(x, 2, "floor"))
	assert(map.place_entity("player_spawn", 1, 2))
	return map


func _cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(2, 23, 2):
		cells.append(Vector2i(x, 2))
	return cells


func _parameters(overrides: Dictionary = {}) -> DungeonTreasureParameters:
	var result := DungeonTreasureParameters.prepare("stashes", overrides)
	assert(result.ok)
	return result.parameters


func _context() -> Dictionary:
	var reference: float = DungeonRewardValue.evaluate_item(ItemCatalog.get_item("greatsword")).value
	return {"reference_budget": reference * 24.0, "reference_ceiling": reference * 3.0}


func _check(result: Dictionary, parameters: DungeonTreasureParameters) -> void:
	assert(result.ok, str(result))
	var total := 0.0
	var seen := {}
	var quantities: Dictionary = result.existing_quantities.duplicate()
	for allocation in result.allocations:
		var assessed := DungeonRewardValue.evaluate_rewards(allocation.rewards)
		assert(assessed.valid and assessed.resolved and assessed.value == allocation.value)
		assert(assessed.value <= allocation.budget)
		for entry in assessed.entries:
			assert(parameters.allows_item(entry.item_id) and entry.excluded_quantity == 0)
			quantities[entry.item_id] = float(quantities.get(entry.item_id, 0.0)) + entry.quantity
			for unit in entry.units:
				assert(unit.assessment.value <= allocation.unit_ceiling)
		for reward in allocation.rewards:
			for instance in reward.get("instances", []):
				assert(not seen.has(instance.instance_id))
				seen[instance.instance_id] = true
		if not allocation.rewards.is_empty():
			assert(not DungeonRewardSourceCatalog.compatible_sources(allocation.rewards).is_empty())
		total += allocation.value
	assert(is_equal_approx(total, result.allocated))
	assert(total <= result.available or is_equal_approx(total, result.available))
	assert(is_equal_approx(result.allocated + result.unspent, result.available))
	for id in quantities:
		var limit := parameters.item_limit(id)
		if limit > 0 and result.existing_quantities.get(id, 0.0) <= limit:
			assert(quantities[id] <= limit)


func _test_progression() -> void:
	var map := _map()
	var before := map.to_dict().duplicate(true)
	var cells := _cells()
	var parameters := _parameters({"category_weights": {"equipment": 1.0}, "item_limits": {"sword": 1}})
	var early := 0.0
	var late := 0.0
	var magical := 0
	var early_count := 0
	var late_count := 0
	var bundles := 0
	for seed_value in range(32):
		var result := DungeonRewardBudget.plan(map, cells, parameters, _context(), seed_value)
		_check(result, parameters)
		for allocation in result.allocations:
			if allocation.depth < 0.4:
				early += allocation.value
				early_count += 1
			elif allocation.depth > 0.6:
				late += allocation.value
				late_count += 1
			if allocation.rewards.size() > 1:
				bundles += 1
			for reward in allocation.rewards:
				for instance in reward.get("instances", []):
					if instance.rarity > ItemInstance.Rarity.COMMON:
						magical += 1
		assert(result.allocations.front().unit_ceiling < result.allocations.back().unit_ceiling)
		if seed_value == 0:
			var reversed := cells.duplicate()
			reversed.reverse()
			assert(result == DungeonRewardBudget.plan(map, reversed, parameters, _context(), seed_value))
	assert(late / late_count > early / early_count and magical > 0 and bundles > 0)
	assert(map.to_dict() == before)
	print("Mean early / late value, 32 seeds: ", early / early_count, " / ", late / late_count, "; magic instances: ", magical, "; bundles: ", bundles)


func _test_existing() -> void:
	var map := _map()
	assert(map.place_entity("chest", 3, 2, {}, "fixed"))
	assert(map.set_chest_contents("fixed", ["key", "gold"], 20, false))
	assert(map.place_entity("chest", 5, 2, {"variant": "weapon_rack"}, "random"))
	map.set_chest_contents("random", [], 0, true)
	assert(map.place_entity("gold", 7, 2, {}, "loose"))
	var existing_gold := 20 + ItemCatalog.quantity_for_entity(map.entities_at(7, 2)[0])
	var parameters := _parameters({"category_weights": {"currency": 1.0}, "item_limits": {"gold": existing_gold + 1}})
	var context := _context()
	var result := DungeonRewardBudget.plan(map, _cells(), parameters, context, 5)
	_check(result, parameters)
	assert(result.reserved_fixed == DungeonRewardValue.evaluate_item(ItemCatalog.get_item("gold")).value * existing_gold)
	assert(result.reserved_random > 0.0 and result.existing_quantities.gold == float(existing_gold))
	assert(result.existing_quantities.key == 1.0)
	assert(result.allocated <= DungeonRewardValue.evaluate_item(ItemCatalog.get_item("gold")).value * 1)
	context.reference_budget = 0.0
	var over := DungeonRewardBudget.plan(map, _cells(), parameters, context, 5)
	assert(over.ok and over.allocated == 0.0 and over.existing_over_budget > 0.0)
	assert(over.reserved_fixed == result.reserved_fixed and over.reserved_random == result.reserved_random)


func _test_forecast() -> void:
	var map := _map()
	assert(map.place_entity("monster", 19, 2, {"monster_id": "skeleton"}, "enemy"))
	var route: Array[Vector2i] = []
	for x in range(1, 23):
		route.append(Vector2i(x, 2))
	var stages := DungeonHeroForecast.stages_for_route(map, route)
	var forecast := DungeonHeroForecast.forecast(map, stages)
	assert(not forecast.is_empty())
	var before := forecast.duplicate(true)
	var context := _context()
	context.forecast = forecast
	var parameters := _parameters()
	var result := DungeonRewardBudget.plan(map, _cells(), parameters, context, 19)
	_check(result, parameters)
	assert(result.allocations.front().need.pressure > 0.0)
	assert(result.allocations.back().need.pressure == 0.0)
	assert(forecast == before)
	var scaled := forecast.duplicate(true)
	for stage in scaled.stages:
		for key in ["health", "healing_reserve", "energy", "durability"]:
			if stage.before.has(key):
				stage.before[key] *= 100
		for key in ["health_restore_needed", "energy_restore_needed", "durability_loss"]:
			stage.expected_load[key] *= 100
	for key in ["health", "healing_reserve", "energy", "durability"]:
		scaled.initial[key] *= 100
	context.forecast = scaled
	var scaled_result := DungeonRewardBudget.plan(map, _cells(), parameters, context, 19)
	assert(scaled_result.ok)
	for index in range(result.allocations.size()):
		assert(is_equal_approx(scaled_result.allocations[index].need.pressure, result.allocations[index].need.pressure))
		assert(scaled_result.allocations[index].rewards == result.allocations[index].rewards)
	context.erase("forecast")
	var baseline := DungeonRewardBudget.plan(map, _cells(), parameters, context, 19)
	assert(baseline.ok and baseline.budget == result.budget and baseline.allocations.front().need.pressure == 0.0)


func _test_route_difficulty() -> void:
	var map := DungeonMap.create_blank(15, 7)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 14):
		assert(map.set_terrain(x, 3, "floor"))
	assert(map.place_entity("player_spawn", 7, 3))
	assert(map.place_entity("monster", 9, 3, {"monster_id": "skeleton"}, "guard"))
	var cells: Array[Vector2i] = [Vector2i(3, 3), Vector2i(11, 3)]
	var result := DungeonRewardBudget.plan(map, cells, _parameters(), _context(), 12)
	assert(result.ok)
	assert(result.allocations[0].cell == cells[0] and result.allocations[1].cell == cells[1])
	assert(result.allocations[0].depth == result.allocations[1].depth)
	assert(result.allocations[0].unit_ceiling < result.allocations[1].unit_ceiling)


func _test_invalid() -> void:
	var map := _map()
	var params := _parameters()
	assert(not DungeonRewardBudget.plan(map, [Vector2i.ZERO], params, _context(), 0).ok)
	assert(not DungeonRewardBudget.plan(map, [Vector2i(2, 2), Vector2i(2, 2)], params, _context(), 0).ok)
	assert(not DungeonRewardBudget.plan(map, _cells(), params, {"reference_budget": NAN, "reference_ceiling": 2.0}, 0).ok)
	var cancelled := GenerationCancellation.new()
	cancelled.cancel()
	assert(DungeonRewardBudget.plan(map, _cells(), params, _context(), 0, cancelled).error == "cancelled")
	var none := DungeonRewardBudget.plan(map, [], params, _context(), 0)
	assert(none.ok and none.allocations.is_empty() and none.allocated == 0.0)
	var zero := _context()
	zero.reference_ceiling = 0.0
	var blocked := DungeonRewardBudget.plan(map, _cells(), params, zero, 0)
	assert(blocked.ok and blocked.allocated == 0.0)

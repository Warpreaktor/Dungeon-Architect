extends SceneTree


func _initialize() -> void:
	DungeonTrapGenerationService.prepare()
	_test_replay()
	_test_doors()
	_test_id_collision()
	_test_party_and_worker()
	_test_empty_and_invalid()
	_test_generated_maps()
	print("Dungeon trap generation service: OK")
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
	assert(map.place_entity("trap", 17, 5, {"trap_id": "spikes"}, "author_trap"))
	assert(map.attach_door_trap("door_26", "door_crossbow"))
	return map


func _parameters(overrides: Dictionary = {}) -> DungeonTrapParameters:
	var settings := {"density": 0.3, "entrance_protection_distance": 2, "trap_min_distance": 3, "max_traps": 10}
	settings.merge(overrides, true)
	var result := DungeonTrapParameters.prepare("sapper_nightmare", settings)
	assert(result.ok, str(result))
	return result.parameters


func _test_replay() -> void:
	var map := _map()
	var parameters := _parameters()
	var entry_cells: Array[Vector2i] = [Vector2i(12, 5)]
	var reserved: Array[Vector2i] = [Vector2i(30, 5), Vector2i(32, 5)]
	var original := JSON.stringify(map.to_dict())
	seed(12345)
	var expected_random := randi()
	seed(12345)
	var result := DungeonTrapGenerationService.generate(map, parameters, -41, null, DungeonHeroForecast.PROFILE, entry_cells, reserved)
	assert(result.ok, str(result))
	assert(randi() == expected_random, "Generation changed global RNG")
	var draft: Dictionary = result.draft
	assert(draft.placed_count > 0 and draft.placed_count <= 8)
	assert(draft.budget.existing_count == 2)
	assert(draft.floor_traps.size() + draft.door_traps.size() == draft.placed_count)
	assert(draft.placed_count == _sum(draft.type_counts) and draft.placed_count == _sum(draft.area_counts))
	assert(draft.patterns.size() == _sum(draft.pattern_counts))
	assert(result == DungeonTrapGenerationService.generate(map, parameters, -41, null, DungeonHeroForecast.PROFILE, entry_cells, reserved))
	var detailed := DungeonTrapGenerationService.generate(map, parameters, -41, null, DungeonHeroForecast.PROFILE, entry_cells, reserved, null, false, true)
	assert(detailed.ok and detailed.draft == draft)
	assert(detailed.diagnostics.accepted_candidates == draft.patterns.size())
	assert(_sum(detailed.diagnostics.all_type_counts) == draft.budget.existing_count + draft.placed_count)
	assert(DungeonTrapGenerationService.validate_draft(map, parameters, draft, null, DungeonHeroForecast.PROFILE, entry_cells, reserved).ok)
	var other := DungeonTrapGenerationService.generate(map, parameters, 42, null, DungeonHeroForecast.PROFILE, entry_cells, reserved)
	assert(other.ok and other.draft.patterns != draft.patterns)
	for placement in draft.floor_traps + draft.door_traps:
		assert(placement.cell not in reserved and placement.cell not in entry_cells)
		assert(placement.cell != Vector2i(17, 5) and placement.door_id != "door_26")
	assert(JSON.stringify(map.to_dict()) == original)
	var forged := draft.duplicate(true)
	forged.placed_count += 1
	assert(not DungeonTrapGenerationService.validate_draft(map, parameters, forged, null, DungeonHeroForecast.PROFILE, entry_cells, reserved).ok)
	forged = draft.duplicate(true)
	if not forged.floor_traps.is_empty():
		forged.floor_traps[0].cell = Vector2i(1, 5)
	else:
		forged.door_traps[0].door_id = "door_26"
	assert(not DungeonTrapGenerationService.validate_draft(map, parameters, forged, null, DungeonHeroForecast.PROFILE, entry_cells, reserved).ok)
	assert(not DungeonTrapGenerationService.validate_draft(map, parameters, draft).ok)
	assert(map.place_entity("monster", 31, 5, {"monster_id": "skeleton"}, "new_monster"))
	assert(DungeonTrapGenerationService.validate_draft(map, parameters, draft, null, DungeonHeroForecast.PROFILE, entry_cells, reserved).error == "stale_map")
	print("Replay: ", draft.placed_count, " traps, ", draft.pattern_counts)


func _test_doors() -> void:
	var map := _map()
	var parameters := _parameters({"density": 1.0, "trap_weights": {"door_crossbow": 1.0}, "pattern_weights": {"door": 1.0}, "door_guard_probability": 1.0, "distribution_id": "uniform"})
	var result := DungeonTrapGenerationService.generate(map, parameters, 77)
	assert(result.ok, str(result))
	var draft: Dictionary = result.draft
	assert(draft.floor_traps.is_empty() and not draft.door_traps.is_empty())
	var copy := map.copy_for_population()
	for placement in draft.door_traps:
		assert(placement.door_id != "door_26")
		assert(copy.attach_door_trap(placement.door_id, placement.trap_id))
	assert(DungeonTrapGenerationService.validate_draft(map, parameters, draft).ok)
	var forged := draft.duplicate(true)
	forged.door_traps.append(forged.door_traps[0].duplicate(true))
	assert(not DungeonTrapGenerationService.validate_draft(map, parameters, forged).ok)
	assert(DungeonMap.door_trap_id(map.entities_at(26, 5)[0]) == "door_crossbow")
	print("Door traps: ", draft.door_traps.size())


func _test_id_collision() -> void:
	var map := _map()
	var seed_value := 5
	var occupied_id := "trap_%016x_0" % seed_value
	assert(map.place_entity("chest", 11, 5, {}, occupied_id))
	var parameters := _parameters({"trap_weights": {"spikes": 1.0}, "pattern_weights": {"corridor_single": 1.0}})
	var result := DungeonTrapGenerationService.generate(map, parameters, seed_value)
	assert(result.ok and not result.draft.floor_traps.is_empty(), str(result))
	var ids := {}
	for placement in result.draft.floor_traps:
		assert(not map.has_entity_id(placement.id) and not ids.has(placement.id))
		ids[placement.id] = true
	var forged: Dictionary = result.draft.duplicate(true)
	forged.floor_traps[0].id = occupied_id
	assert(not DungeonTrapGenerationService.validate_draft(map, parameters, forged).ok)
	forged = result.draft.duplicate(true)
	forged.floor_traps[0].trap_id = SlidingPlates.TRIGGER
	assert(not DungeonTrapGenerationService.validate_draft(map, parameters, forged).ok)
	assert(DungeonTrapGenerationService.validate_draft(map, parameters, result.draft).ok)


func _test_party_and_worker() -> void:
	var map := _map()
	assert(map.place_population_monster(["skeleton", "skeleton"], Vector2i(35, 5), "group"))
	assert(map.set_chest_contents("reward_9", ["potion_health_small", "gold"], 10))
	var parameters := _parameters({"max_traps": 12})
	var source := GameSession.create_forecast_party(["varg", "greb"])
	assert(source != null)
	assert(source._receive_item("armor_canvas_jacket", 1) == 1)
	var party_before := source.party_state_snapshot()
	var floor_before := source.floor_state_snapshot()
	var random_before := source.trap_random.state
	var map_before := JSON.stringify(map.to_dict())
	var seed_value := -9223372036854775807 - 1
	seed(12345)
	var expected_random := randi()
	seed(12345)
	var result := DungeonTrapGenerationService.generate(map, parameters, seed_value, source)
	assert(result.ok and result.draft.budget.combat_cost > 0.0, str(result))
	assert(randi() == expected_random)
	assert(DungeonTrapGenerationService.validate_draft(map, parameters, result.draft, source).ok)
	var thread := Thread.new()
	var token := GenerationCancellation.new()
	var cells: Array[Vector2i] = []
	assert(thread.start(DungeonTrapGenerationService.generate.bind(map.copy_for_population(), parameters, seed_value, source, DungeonHeroForecast.PROFILE, cells, cells, token)) == OK)
	var threaded: Dictionary = thread.wait_to_finish()
	assert(threaded == result, str(threaded.get("error", "different_draft")))
	assert(thread.start(DungeonTrapGenerationService.generate.bind(map.copy_for_population(), parameters, 78, source, DungeonHeroForecast.PROFILE, cells, cells, token)) == OK)
	token.cancel()
	var cancelled: Dictionary = thread.wait_to_finish()
	assert(not cancelled.ok and cancelled.error == "cancelled" and not cancelled.has("draft"))
	assert(source.party_state_snapshot() == party_before and source.floor_state_snapshot() == floor_before and source.trap_random.state == random_before)
	assert(JSON.stringify(map.to_dict()) == map_before)
	print("Party and worker: ", result.draft.placed_count, " traps; combat cost=", result.draft.budget.combat_cost)


func _test_empty_and_invalid() -> void:
	var map := _map()
	for overrides in [{"enabled": false}, {"max_traps": 0}, {"max_traps": 1}, {"trap_weights": {}}, {"pattern_weights": {}}]:
		var parameters := _parameters(overrides)
		var result := DungeonTrapGenerationService.generate(map, parameters, 0)
		assert(result.ok and result.draft.placed_count == 0, str(result))
		assert(DungeonTrapGenerationService.validate_draft(map, parameters, result.draft).ok)
	var empty := DungeonMap.create_blank(8, 8)
	for row in empty.terrain:
		row.fill("wall")
	var result := DungeonTrapGenerationService.generate(empty, _parameters(), 0)
	assert(result.ok and result.draft.placed_count == 0, str(result))
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	result = DungeonTrapGenerationService.generate(map, _parameters(), 0, null, DungeonHeroForecast.PROFILE, [], [], cancel)
	assert(not result.ok and result.error == "cancelled" and not result.has("draft"))
	assert(not DungeonTrapGenerationService.generate(null, _parameters(), 0).ok)
	assert(not DungeonTrapGenerationService.generate(map, null, 0).ok)
	assert(not DungeonTrapGenerationService.generate(map, _parameters(), 0, null, DungeonHeroForecast.PROFILE, [Vector2i(0, 0)]).ok)
	assert(not DungeonTrapGenerationService.generate(map, _parameters(), 0, null, DungeonHeroForecast.PROFILE, [], [Vector2i(-1, -1)]).ok)


func _test_generated_maps() -> void:
	var total := 0
	for profile_id in DungeonGenerationCatalog.list_ids():
		var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, "42", false)
		assert(prepared.ok)
		var generated := DungeonGenerationService.generate(prepared.parameters)
		assert(generated.ok)
		var map: DungeonMap = generated.draft.map_data
		var original := JSON.stringify(map.to_dict())
		for trap_profile in DungeonTrapCatalog.list_ids():
			var parameters: DungeonTrapParameters = DungeonTrapParameters.prepare(trap_profile).parameters
			var result := DungeonTrapGenerationService.generate(map, parameters, 123)
			assert(result.ok, str(result))
			total += int(result.draft.placed_count)
			assert(JSON.stringify(map.to_dict()) == original)
	print("Generated maps: ", total, " traps")


func _sum(counts: Dictionary) -> int:
	var total := 0
	for count in counts.values():
		total += int(count)
	return total

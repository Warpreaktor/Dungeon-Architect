extends SceneTree


func _initialize() -> void:
	_test_target()
	_test_replacement()
	_test_capacity()
	_test_geometry_constraints()
	_test_profiles()
	_test_encounter_budget()
	print("Dungeon population budget: OK")
	quit()


func _parameters(overrides: Dictionary = {}, profile: String = "restless") -> DungeonPopulationParameters:
	var settings := {"entrance_protection_distance": 0, "encounter_density": -1.0}
	settings.merge(overrides, true)
	var prepared := DungeonPopulationParameters.prepare(profile, settings)
	assert(prepared["ok"])
	return prepared["parameters"]


func _map(width: int = 12, height: int = 12) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(width, height)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	return dungeon


func _test_target() -> void:
	var dungeon := _map()
	var parameters := _parameters({"density": 0.1})
	var result := DungeonPopulationBudget.calculate(dungeon, parameters)
	assert(result["ok"] and result["area_count"] == 99)
	assert(result["target_count"] == 9 and result["new_count"] == 9)
	assert(dungeon.place_entity("monster", 2, 2, {"monster_id": "skeleton"}, "manual_party"))
	assert(dungeon.set_monster_party("manual_party", ["skeleton", "hunter", "skeleton"]))
	assert(dungeon.place_population_monster(["skeleton", "hunter"], Vector2i(3, 3)))
	result = DungeonPopulationBudget.calculate(dungeon, parameters)
	assert(result["area_count"] == 99 and result["candidate_count"] == 97)
	assert(result["retained_count"] == 5 and result["new_count"] == 4)
	assert(result["retained_by_type"] == {"skeleton": 3, "hunter": 2})
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters({"max_monsters": 3, "density": 1.0}))["new_count"] == 0)
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters({}, "rustles"))["new_count"] == 0)
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters({"density": 0.0}))["new_count"] == 0)
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters({"max_monsters": 0}))["new_count"] == 0)
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters({"density": 1.0, "max_monsters": 8}))["new_count"] == 3)
	for index in range(4):
		assert(dungeon.place_population_monster(["skeleton"], Vector2i(4 + index, 4)))
	assert(DungeonPopulationBudget.calculate(dungeon, parameters)["new_count"] == 0)


func _test_replacement() -> void:
	var dungeon := _map()
	assert(dungeon.place_entity("monster", 2, 2, {"monster_id": "kadavr"}, "boss"))
	assert(dungeon.place_population_monster(["skeleton", "hunter"], Vector2i(3, 3), "replace"))
	assert(dungeon.place_population_monster(["hunter"], Vector2i(4, 4), "protected"))
	assert(dungeon.move_existing("monster", "protected", Vector2i(4, 4), Vector2i(5, 5)))
	var parameters := _parameters({"density": 0.1})
	var before := JSON.stringify(dungeon.to_dict())
	seed(931)
	var expected := randi()
	seed(931)
	var result := DungeonPopulationBudget.calculate(dungeon, parameters, true)
	assert(randi() == expected)
	assert(result["ok"] and result["area_count"] == 99 and result["candidate_count"] == 97)
	assert(result["retained_count"] == 2 and result["replaced_count"] == 2)
	assert(result["replace_ids"] == ["replace"] and result["new_count"] == 7)
	assert(result["geometry"].is_candidate(Vector2i(3, 3)))
	assert(not result["geometry"].is_candidate(Vector2i(2, 2)))
	assert(not result["geometry"].is_candidate(Vector2i(5, 5)))
	assert(JSON.stringify(dungeon.to_dict()) == before)
	var append := DungeonPopulationBudget.calculate(dungeon, parameters)
	assert(append["retained_count"] == 4 and append["new_count"] == 5)
	assert(append["replace_ids"].is_empty() and append["replaced_count"] == 0)
	var excess := DungeonPopulationBudget.calculate(dungeon, _parameters({"max_monsters": 1}), true)
	assert(excess["ok"] and excess["retained_count"] == 2 and excess["new_count"] == 0 and excess["replace_ids"] == ["replace"])
	assert(not append["geometry"].is_candidate(Vector2i(3, 3)))
	assert(dungeon.set_monster_wander_forbidden(Vector2i(6, 6), true))
	assert(not DungeonPopulationBudget.calculate(dungeon, parameters, true)["geometry"].is_candidate(Vector2i(6, 6)))
	assert(dungeon.place_entity("chest", 3, 3, {}, "reward"))
	assert(DungeonPopulationBudget.calculate(dungeon, parameters, true)["geometry"].is_candidate(Vector2i(3, 3)))
	assert(dungeon.set_chest_contents("reward", ["key"]))
	assert(not DungeonPopulationBudget.calculate(dungeon, parameters, true)["geometry"].is_candidate(Vector2i(3, 3)))
	var copy := dungeon.copy_without_editor_population()
	assert(copy.set_terrain(10, 10, "wall"))
	assert(dungeon.get_terrain(10, 10) == "floor")
	assert(copy.set_monster_type("protected", "skeleton"))
	assert(DungeonPopulationBudget.calculate(dungeon, parameters, true)["retained_by_type"] == {"kadavr": 1, "hunter": 1})


func _test_capacity() -> void:
	var dungeon := _map(5, 5)
	var settings := {"density": 1.0, "max_group_size": 4, "group_probability": 1.0, "monster_weights": {"skeleton": 1, "kadavr": 1}}
	var result := DungeonPopulationBudget.calculate(dungeon, _parameters(settings))
	assert(result["candidate_count"] == 8 and result["capacity"] == 32 and result["new_count"] == 8)
	settings["monster_weights"] = {"kadavr": 1}
	result = DungeonPopulationBudget.calculate(dungeon, _parameters(settings))
	assert(result["capacity"] == 8)
	settings["monster_weights"] = {"skeleton": 1, "kadavr": 1}
	settings["monster_limits"] = {"skeleton": 5, "kadavr": 20}
	result = DungeonPopulationBudget.calculate(dungeon, _parameters(settings))
	assert(result["capacity"] == 11)
	assert(dungeon.place_entity("monster", 2, 2, {"monster_id": "skeleton"}, "manual_party"))
	assert(dungeon.set_monster_party("manual_party", ["skeleton", "skeleton", "skeleton"]))
	settings["monster_limits"] = {"skeleton": 4, "kadavr": 2}
	result = DungeonPopulationBudget.calculate(dungeon, _parameters(settings))
	assert(result["capacity"] == 3 and result["new_count"] == 3)
	settings["monster_weights"] = {"skeleton": 1}
	settings["monster_limits"] = {"skeleton": 2}
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters(settings))["new_count"] == 0)
	settings["monster_weights"] = {}
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters(settings))["capacity"] == 0)
	settings["monster_weights"] = {"skeleton": 1}
	settings["monster_limits"] = {}
	settings["group_probability"] = 0.0
	assert(DungeonPopulationBudget.calculate(dungeon, _parameters(settings))["capacity"] == 7)
	settings["group_probability"] = 1.0
	var corridor := _map(10, 3)
	result = DungeonPopulationBudget.calculate(corridor, _parameters(settings))
	assert(result["capacity"] == result["candidate_count"])


func _test_geometry_constraints() -> void:
	var dungeon := _map(5, 5)
	var parameters := _parameters({"density": 1.0})
	for y in range(1, 4):
		for x in range(1, 4):
			if Vector2i(x, y) != Vector2i(1, 1):
				assert(dungeon.place_population_monster(["skeleton"], Vector2i(x, y)))
	var result := DungeonPopulationBudget.calculate(dungeon, parameters)
	assert(result["ok"] and result["new_count"] == 0 and result["candidate_count"] == 0)
	result = DungeonPopulationBudget.calculate(dungeon, parameters, true)
	assert(result["ok"] and result["new_count"] == 8 and result["replaced_count"] == 8)
	var tiny := _map(3, 3)
	result = DungeonPopulationBudget.calculate(tiny, parameters)
	assert(result["ok"] and result["area_count"] == 0 and result["new_count"] == 0)
	var isolated := _map(8, 8)
	for y in range(1, 7):
		assert(isolated.set_terrain(4, y, "wall"))
	assert(isolated.place_entity("monster", 5, 5, {"monster_id": "hunter"}))
	result = DungeonPopulationBudget.calculate(isolated, parameters)
	assert(result["area_count"] == 17 and result["retained_count"] == 1 and result["new_count"] == 16)
	var alternate := DungeonPopulationBudget.calculate(isolated, parameters, false, [Vector2i(6, 6)], [Vector2i(5, 4)])
	assert(alternate["area_count"] == 27 and alternate["new_count"] == 26, str(alternate))
	var incomplete := _map(9, 9)
	for x in range(2, 6):
		for y in range(2, 5):
			assert(incomplete.place_entity("door", x, y, {"lock_id": "key"}))
	assert(not DungeonPopulationBudget.calculate(incomplete, parameters, false, [], [], {"key": 12})["ok"])
	assert(not DungeonPopulationBudget.calculate(null, parameters)["ok"])
	assert(not DungeonPopulationBudget.calculate(dungeon, null)["ok"])


func _test_profiles() -> void:
	var dungeon := _map(35, 35)
	var previous := -1
	for profile_id in DungeonPopulationCatalog.list_ids():
		var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare(profile_id, {"entrance_protection_distance": 0})["parameters"]
		var budget := DungeonPopulationBudget.calculate(dungeon, parameters)
		assert(budget["ok"] and budget["new_count"] <= budget["target_count"])
		assert(budget["target_count"] > previous)
		previous = budget["target_count"]
		var expected := floori(budget["area_count"] * parameters.to_dict()["settings"]["density"])
		assert(budget["target_count"] == expected)


func _test_encounter_budget() -> void:
	var arena := _map()
	var corridor := _map(102, 3)
	var parameters := _parameters({"density": 1.0, "encounter_density": 0.1, "room_area_weight": 0.5, "group_probability": 1.0, "max_group_size": 3, "encounter_min_distance": 0, "monster_weights": {"skeleton": 1.0}})
	var room_budget := DungeonPopulationBudget.calculate(arena, parameters)
	var route_budget := DungeonPopulationBudget.calculate(corridor, parameters)
	assert(room_budget["area_count"] == route_budget["area_count"])
	assert(room_budget["room_cells"] == 99 and route_budget["route_cells"] == 99)
	assert(room_budget["target_encounters"] == 5 and route_budget["target_encounters"] == 10)
	assert(room_budget["new_count"] == 15 and route_budget["new_count"] == 10)
	var result := DungeonPopulationService.generate(arena, parameters, 42)
	assert(result["ok"] and result["draft"]["encounters"].size() == 5)
	assert(result["draft"]["placed_count"] > 5 and result["draft"]["placed_count"] <= 15)
	assert(DungeonPopulationService.validate_draft(arena, parameters, result["draft"])["ok"])
	var unlimited := _parameters({"density": 1.0, "group_probability": 0.0, "encounter_min_distance": 0, "monster_weights": {"skeleton": 1.0}})
	var forged: Dictionary = DungeonPopulationService.generate(arena, unlimited, 42)["draft"]
	forged["encounters"].resize(6)
	forged["planned_count"] = room_budget["new_count"]
	forged["placed_count"] = 6
	assert(DungeonPopulationService.validate_draft(arena, parameters, forged)["error"] == "exceeded_encounter_budget")
	assert(arena.place_entity("monster", 2, 2, {"monster_id": "skeleton"}, "manual"))
	assert(arena.set_monster_party("manual", ["skeleton", "skeleton", "skeleton"]))
	assert(arena.place_population_monster(["skeleton"], Vector2i(3, 3), "auto"))
	var append := DungeonPopulationBudget.calculate(arena, parameters)
	var replace := DungeonPopulationBudget.calculate(arena, parameters, true)
	assert(append["retained_encounters"] == 2 and append["new_encounters"] == 3)
	assert(replace["retained_encounters"] == 1 and replace["new_encounters"] == 4)
	assert(DungeonPopulationBudget.calculate(arena, _parameters({"density": 1.0, "encounter_density": 0.0}))["new_count"] == 0)

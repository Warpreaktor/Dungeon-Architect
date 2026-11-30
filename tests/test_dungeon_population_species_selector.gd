extends SceneTree


func _initialize() -> void:
	_test_weights()
	_test_limits()
	_test_permissions()
	_test_context()
	_test_budget()
	print("Dungeon population species selector: OK")
	quit()


func _parameters(overrides: Dictionary = {}) -> DungeonPopulationParameters:
	var prepared := DungeonPopulationParameters.prepare("restless", overrides)
	assert(prepared["ok"], str(prepared))
	return prepared["parameters"]


func _test_weights() -> void:
	var first := _parameters({"monster_weights": {"skeleton": 1, "hunter": 3, "kadavr": 0}})
	var second := _parameters({"monster_weights": {"hunter": 3, "skeleton": 1}})
	var draws := {"skeleton": 0, "hunter": 0}
	seed(82)
	var expected := randi()
	seed(82)
	for seed_value in range(400):
		var a := DungeonPopulationSpeciesSelector.create(first, seed_value)
		var b := DungeonPopulationSpeciesSelector.create(second, seed_value)
		for index in range(25):
			var encounter := a.draw_encounter(DungeonPopulationGeometry.ROOM)
			assert(encounter == b.draw_encounter(DungeonPopulationGeometry.ROOM))
			assert(encounter.size() == 1 and draws.has(encounter[0]))
			draws[encounter[0]] += 1
	assert(randi() == expected)
	var ratio := float(draws["hunter"]) / 10000.0
	assert(absf(ratio - 0.75) < 0.025, str(draws))
	print("Weighted draws: ", draws)


func _test_limits() -> void:
	var parameters := _parameters({"monster_weights": {"skeleton": 9, "hunter": 1}, "monster_limits": {"skeleton": 3, "hunter": 2}, "max_group_size": 4, "group_probability": 1.0})
	var retained := {"skeleton": 2, "hunter": 1}
	var selector := DungeonPopulationSpeciesSelector.create(parameters, 42, retained)
	var party := selector.draw_encounter(DungeonPopulationGeometry.ROOM, 4)
	assert(party.size() == 2 and party.has("skeleton") and party.has("hunter"))
	assert(selector.counts() == {"skeleton": 3, "hunter": 2})
	assert(retained == {"skeleton": 2, "hunter": 1})
	assert(selector.available_weights(DungeonPopulationGeometry.ROOM).is_empty())
	assert(selector.draw_encounter(DungeonPopulationGeometry.ROOM, 4).is_empty())
	var counts := selector.counts()
	counts["skeleton"] = 0
	assert(selector.counts()["skeleton"] == 3)
	var exceeded := DungeonPopulationSpeciesSelector.create(parameters, 42, {"skeleton": 8, "hunter": 2})
	assert(exceeded.draw_encounter(DungeonPopulationGeometry.ROOM).is_empty())
	assert(exceeded.counts()["skeleton"] == 8)
	assert(DungeonPopulationSpeciesSelector.create(_parameters({"monster_weights": {}}), 1).draw_encounter(DungeonPopulationGeometry.ROOM).is_empty())


func _test_permissions() -> void:
	var standard := DungeonPopulationSpeciesSelector.create(_parameters(), 42)
	for id in ["kadavr", "rabbit_symbiont", "lost_spirit", "rabbit_cadaver"]:
		assert(not standard.available_weights(DungeonPopulationGeometry.ROOM).has(id))
	for id in ["kadavr", "rabbit_symbiont", "lost_spirit"]:
		var explicit := DungeonPopulationSpeciesSelector.create(_parameters({"monster_weights": {id: 1}, "group_probability": 1.0, "max_group_size": 4}), 42)
		var expected_size := 1 if MonsterCatalog.is_exclusive_encounter(MonsterCatalog.definition(id)) else 4
		var party := explicit.draw_encounter(DungeonPopulationGeometry.ROOM, 4)
		assert(party.size() == expected_size and party[0] == id)
	assert(not DungeonPopulationParameters.prepare("restless", {"monster_weights": {"rabbit_cadaver": 1}})["ok"])
	assert(not DungeonPopulationParameters.prepare("restless", {"monster_weights": {"unknown": 1}})["ok"])
	var mixed := DungeonPopulationSpeciesSelector.create(_parameters({"monster_weights": {"skeleton": 1, "kadavr": 1, "rabbit_symbiont": 1}, "group_probability": 1.0, "max_group_size": 4}), 42)
	for index in range(200):
		var party := mixed.draw_encounter(DungeonPopulationGeometry.ROOM, 4)
		var definitions: Array[MonsterDefinition] = []
		for id in party:
			definitions.append(MonsterCatalog.definition(id))
		assert(MonsterCatalog.valid_encounter(definitions))


func _test_context() -> void:
	var skeleton := MonsterCatalog.definition("skeleton")
	var hunter := MonsterCatalog.definition("hunter")
	var old_kinds := skeleton.population_cell_kinds.duplicate()
	var old_group := hunter.population_can_group
	skeleton.population_cell_kinds = [DungeonPopulationGeometry.CORRIDOR]
	hunter.population_can_group = false
	var parameters := _parameters({"monster_weights": {"skeleton": 1, "hunter": 1}, "group_probability": 1.0, "max_group_size": 4})
	var selector := DungeonPopulationSpeciesSelector.create(parameters, -99)
	assert(selector.available_weights(DungeonPopulationGeometry.ROOM) == {"hunter": 1.0})
	assert(selector.draw_encounter(DungeonPopulationGeometry.ROOM, 4) == ["hunter"])
	assert(selector.draw_encounter("wall", 4).is_empty())
	assert(selector.draw_encounter(DungeonPopulationGeometry.ROOM, 0).is_empty())
	assert(selector.available_weights(DungeonPopulationGeometry.CORRIDOR).size() == 2)
	assert(selector.draw_encounter(DungeonPopulationGeometry.CORRIDOR, 4).size() == 1)
	skeleton.population_cell_kinds = old_kinds
	hunter.population_can_group = old_group
	var no_group := DungeonPopulationSpeciesSelector.create(_parameters({"group_probability": 0.0, "max_group_size": 4}), 1)
	assert(no_group.draw_encounter(DungeonPopulationGeometry.ROOM, 4).size() == 1)
	var capped := DungeonPopulationSpeciesSelector.create(_parameters({"group_probability": 1.0, "max_group_size": 2}), 1)
	assert(capped.draw_encounter(DungeonPopulationGeometry.ROOM, 4).size() == 2)


func _test_budget() -> void:
	var dungeon := DungeonMap.create_blank(5, 5)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var skeleton := MonsterCatalog.definition("skeleton")
	var old_kinds := skeleton.population_cell_kinds.duplicate()
	var old_group := skeleton.population_can_group
	var parameters := _parameters({"monster_weights": {"skeleton": 1}, "density": 1.0, "entrance_protection_distance": 0, "group_probability": 1.0, "max_group_size": 4})
	skeleton.population_cell_kinds = [DungeonPopulationGeometry.CORRIDOR]
	assert(DungeonPopulationBudget.calculate(dungeon, parameters)["capacity"] == 0)
	skeleton.population_cell_kinds = []
	skeleton.population_can_group = false
	assert(DungeonPopulationBudget.calculate(dungeon, parameters)["capacity"] == 8)
	skeleton.population_can_group = old_group
	skeleton.population_cell_kinds = old_kinds
	assert(DungeonPopulationBudget.calculate(dungeon, parameters)["capacity"] == 32)

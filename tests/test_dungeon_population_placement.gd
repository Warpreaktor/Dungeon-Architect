extends SceneTree


func _initialize() -> void:
	_test_profiles()
	_test_corridor_profiles()
	_test_open_arena()
	_test_routes()
	_test_portals()
	_test_replacement_and_limits()
	_test_exhaustion()
	_test_large()
	print("Dungeon population placement: OK")
	quit()


func _parameters(overrides: Dictionary = {}, profile: String = "inferno") -> DungeonPopulationParameters:
	var settings := overrides.duplicate(true)
	if settings.has("density"):
		settings.merge({"encounter_density": -1.0})
	var result := DungeonPopulationParameters.prepare(profile, settings)
	assert(result["ok"], str(result))
	return result["parameters"]


func _plan(dungeon: DungeonMap, parameters: DungeonPopulationParameters, value: int, replace: bool = false, reserved: Array[Vector2i] = []) -> Dictionary:
	var budget := DungeonPopulationBudget.calculate(dungeon, parameters, replace, [], reserved)
	assert(budget["ok"])
	var before := JSON.stringify(dungeon.to_dict())
	var result := DungeonPopulationPlacement.place(budget, parameters, value)
	assert(result["ok"])
	assert(result == DungeonPopulationPlacement.place(budget, parameters, value))
	assert(before == JSON.stringify(dungeon.to_dict()))
	var geometry: DungeonPopulationGeometry = budget["geometry"]
	var count := 0
	var occupied := {}
	for encounter: Dictionary in result["encounters"]:
		var cell: Vector2i = encounter["cell"]
		var party: Array[String] = encounter["party"]
		assert(geometry.is_candidate(cell) and not occupied.has(cell))
		assert(DungeonMap.valid_monster_party(party))
		assert(party.size() <= parameters.to_dict()["settings"]["max_group_size"])
		if party.size() > 1:
			assert(geometry.cell_info(cell)["kind"] == DungeonPopulationGeometry.ROOM)
			assert(geometry.cell_info(cell)["width"] > 1)
		occupied[cell] = true
		count += party.size()
	assert(count == result["placed_count"] and count <= budget["new_count"])
	return result


func _test_profiles() -> void:
	var dungeon := DungeonMap.create_blank(35, 35)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var previous := -1
	var previous_groups := -1
	seed(812)
	var expected := randi()
	seed(812)
	for profile in DungeonPopulationCatalog.list_ids():
		var parameters := _parameters({"monster_weights": {"skeleton": 1}}, profile)
		var result := _plan(dungeon, parameters, 119)
		var groups := 0
		for encounter: Dictionary in result["encounters"]:
			groups += int(encounter["party"].size() > 1)
		assert(result["placed_count"] > previous, str(result))
		assert(groups > previous_groups)
		if profile == "rustles":
			assert(groups == 0)
		previous = result["placed_count"]
		previous_groups = groups
		print(profile, ": ", previous, " monsters, ", groups, " groups")
	assert(randi() == expected)


func _test_corridor_profiles() -> void:
	var dungeon := DungeonMap.create_blank(32, 32)
	for row in dungeon.terrain:
		row.fill("wall")
	for band in range(5):
		var y := 4 + band * 6
		for x in range(2, 30):
			assert(dungeon.set_terrain(x, y, "floor"))
		if band < 4:
			var edge := 29 if band % 2 == 0 else 2
			for offset in range(1, 6):
				assert(dungeon.set_terrain(edge, y + offset, "floor"))
	assert(dungeon.place_entity("player_spawn", 2, 4))
	assert(dungeon.place_entity("stairs_down", 29, 28))
	for value in [42, 119, -9]:
		var previous := 0
		for profile in DungeonPopulationCatalog.list_ids():
			var parameters := _parameters({}, profile)
			var result := _plan(dungeon, parameters, value)
			var count: int = result["encounters"].size()
			assert(count > previous, "%s %d: %d after %d" % [profile, value, count, previous])
			for encounter: Dictionary in result["encounters"]:
				assert(encounter["party"].size() == 1)
			previous = count
			print("Corridor ", value, " ", profile, ": ", count, " encounters")


func _test_open_arena() -> void:
	var arena := DungeonMap.create_blank(32, 32)
	for row in arena.terrain:
		row.fill("floor")
	var snapshot := arena.to_dict().duplicate(true)
	var previous := 0
	for profile in DungeonPopulationCatalog.list_ids():
		var parameters := _parameters({}, profile)
		var result := DungeonPopulationService.generate(arena, parameters, 42)
		assert(result["ok"] and result["draft"]["encounters"].size() > previous)
		assert(DungeonPopulationService.validate_draft(arena, parameters, result["draft"])["ok"])
		assert(result == DungeonPopulationService.generate(arena, parameters, 42))
		assert(arena.to_dict() == snapshot)
		previous = result["draft"]["encounters"].size()
		print("Open arena ", profile, ": ", previous, " encounters, ", result["draft"]["placed_count"], " monsters")
	assert(arena.place_entity("player_spawn", 15, 15))
	var parameters := _parameters()
	var result := DungeonPopulationService.generate(arena, parameters, 42)
	assert(result["ok"] and result["draft"]["placed_count"] > 0)
	var distance: int = parameters.to_dict()["settings"]["entrance_protection_distance"]
	for encounter: Dictionary in result["draft"]["encounters"]:
		var cell: Vector2i = encounter["cell"]
		assert(absi(cell.x - 15) + absi(cell.y - 15) > distance)


func _test_routes() -> void:
	var dungeon := DungeonMap.create_blank(12, 9)
	for row in dungeon.terrain:
		row.fill("wall")
	for x in range(1, 11):
		assert(dungeon.set_terrain(x, 2, "floor"))
		assert(dungeon.set_terrain(x, 4, "floor"))
	assert(dungeon.set_terrain(10, 3, "floor"))
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("monster", 2, 2, {"monster_id": "skeleton"}))
	var parameters := _parameters({"density": 1.0, "entrance_protection_distance": 0, "encounter_min_distance": 4, "group_probability": 1.0, "monster_weights": {"skeleton": 1}})
	var result := _plan(dungeon, parameters, 25)
	var indices: Array[int] = [1]
	for encounter: Dictionary in result["encounters"]:
		var cell: Vector2i = encounter["cell"]
		var index := cell.x - 1 if cell.y == 2 else (10 if cell.y == 3 else 11 + 10 - cell.x)
		for other in indices:
			assert(absi(other - index) >= 4)
		indices.append(index)
		assert(encounter["party"].size() == 1)
	assert(indices.size() > 3)
	var geometry := DungeonPopulationBudget.calculate(dungeon, parameters)["geometry"] as DungeonPopulationGeometry
	assert(not geometry.route_neighbors(Vector2i(2, 2)).has(Vector2i(2, 4)))
	var zero := _parameters({"density": 1.0, "entrance_protection_distance": 0, "encounter_min_distance": 0, "monster_weights": {"skeleton": 1}})
	result = _plan(dungeon, zero, 25)
	var occupied: Array[Vector2i] = [Vector2i(2, 2)]
	for encounter: Dictionary in result["encounters"]:
		var cell: Vector2i = encounter["cell"]
		for other in occupied:
			assert(absi(cell.x - other.x) + absi(cell.y - other.y) > 1)
		occupied.append(cell)


func _test_portals() -> void:
	var dungeon := DungeonMap.create_blank(16, 9)
	for row in dungeon.terrain:
		row.fill("wall")
	for origin in [Vector2i(1, 1), Vector2i(10, 1)]:
		for y in range(origin.y, origin.y + 5):
			for x in range(origin.x, origin.x + 5):
				assert(dungeon.set_terrain(x, y, "floor"))
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("portal_local", 3, 3, {"color": "blue"}))
	assert(dungeon.place_entity("portal_local", 12, 3, {"color": "blue"}))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var parameters := _parameters({"density": 1.0, "entrance_protection_distance": 0, "encounter_min_distance": 4, "group_probability": 0.0, "monster_weights": {"skeleton": 1}})
	var result := _plan(dungeon, parameters, 92)
	var second_room := false
	for encounter: Dictionary in result["encounters"]:
		var cell: Vector2i = encounter["cell"]
		if cell.x >= 10:
			second_room = true
			assert(absi(cell.x - 12) + absi(cell.y - 3) + 2 >= 4)
	assert(second_room)


func _test_replacement_and_limits() -> void:
	var dungeon := DungeonMap.create_blank(12, 12)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("monster", 4, 4, {"monster_id": "skeleton"}))
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(8, 8)))
	var parameters := _parameters({"density": 1.0, "entrance_protection_distance": 0, "encounter_min_distance": 3, "group_probability": 1.0, "monster_weights": {"skeleton": 1}, "monster_limits": {"skeleton": 5}})
	var reserved: Array[Vector2i] = [Vector2i(5, 5)]
	var retained := _plan(dungeon, parameters, 19, false, reserved)
	var replaced := _plan(dungeon, parameters, 19, true, reserved)
	assert(retained["placed_count"] == 3 and replaced["placed_count"] == 4)
	for encounter: Dictionary in retained["encounters"]:
		var cell: Vector2i = encounter["cell"]
		for other in [Vector2i(4, 4), Vector2i(8, 8)]:
			assert(absi(cell.x - other.x) + absi(cell.y - other.y) >= 3)
	var copy := dungeon.copy_without_editor_population()
	for encounter: Dictionary in replaced["encounters"]:
		assert(encounter["cell"] != Vector2i(5, 5))
		assert(copy.place_population_monster(encounter["party"], encounter["cell"]))


func _test_exhaustion() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var parameters := _parameters({"density": 1.0, "entrance_protection_distance": 0, "encounter_min_distance": DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE, "group_probability": 0.0, "monster_weights": {"skeleton": 1}})
	var result := _plan(dungeon, parameters, 0)
	assert(result["placed_count"] == 1 and result["planned_count"] > 1)
	assert(dungeon.place_entity("monster", 2, 2, {"monster_id": "skeleton"}))
	assert(_plan(dungeon, parameters, 0)["placed_count"] == 0)
	assert(_plan(dungeon, _parameters({"monster_weights": {}}), 0)["placed_count"] == 0)
	assert(not DungeonPopulationPlacement.place({}, parameters, 0)["ok"])


func _test_large() -> void:
	var dungeon := DungeonMap.create_blank(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("stairs_down", dungeon.width - 2, dungeon.height - 2))
	var parameters := _parameters({"density": 1.0, "entrance_protection_distance": 0, "encounter_min_distance": DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE, "group_probability": 0.0, "monster_weights": {"skeleton": 1}})
	var budget := DungeonPopulationBudget.calculate(dungeon, parameters)
	var start := Time.get_ticks_msec()
	var result := DungeonPopulationPlacement.place(budget, parameters, -10)
	assert(result["ok"] and result["placed_count"] == 1)
	print("Maximum open map placement: ", Time.get_ticks_msec() - start, " ms")

extends SceneTree


func _initialize() -> void:
	_test_winding_and_branches()
	_test_portals()
	_test_keys_and_secrets()
	_test_exclusive_door_shortcut()
	_test_alternative_entries()
	_test_arena_and_empty()
	_test_cancel_and_limit()
	_test_generated()
	_test_large()
	print("Dungeon progression: OK")
	quit()


func _walls(w: int, h: int) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(w, h)
	for row in dungeon.terrain:
		row.fill("wall")
	return dungeon


func _floor(dungeon: DungeonMap, area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			dungeon.set_terrain(x, y, "floor")


func _test_winding_and_branches() -> void:
	var dungeon := _walls(12, 10)
	_floor(dungeon, Rect2i(1, 1, 8, 1))
	_floor(dungeon, Rect2i(8, 2, 1, 6))
	_floor(dungeon, Rect2i(2, 7, 6, 1))
	_floor(dungeon, Rect2i(4, 2, 1, 4))
	_floor(dungeon, Rect2i(10, 4, 1, 2))
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("stairs_down", 4, 5))
	var before := JSON.stringify(dungeon.to_dict())
	var model := DungeonProgression.analyze(dungeon)
	assert(model.is_complete())
	assert(model.distance_at(Vector2i(2, 7)) == 19)
	assert(model.maximum_distance() == 19)
	assert(model.deepest_cells() == [Vector2i(2, 7)])
	assert(is_equal_approx(model.depth_at(Vector2i(4, 5)), 7.0 / 19.0))
	assert(model.depth_at(Vector2i(1, 1)) == 0.0)
	assert(model.depth_at(Vector2i(2, 7)) == 1.0)
	assert(model.cells_at_depth(1.0) == model.deepest_cells())
	assert(model.depth_at(Vector2i(10, 4)) == -1.0)
	assert(model.reachable_exits() == [Vector2i(4, 5)])
	assert(model.main_routes()[0].size() == 8)
	assert(model.is_main_route(Vector2i(4, 3)))
	assert(model.branch_cells().has(Vector2i(2, 7)))
	assert(not model.branch_cells().has(Vector2i(4, 3)))
	assert(JSON.stringify(dungeon.to_dict()) == before)
	var again := DungeonProgression.analyze(dungeon)
	assert(again.main_routes() == model.main_routes())
	assert(again.reachable_cells() == model.reachable_cells())
	var detached := model.main_routes()
	detached[0].clear()
	assert(model.main_routes()[0].size() == 8)


func _test_portals() -> void:
	var dungeon := _walls(18, 8)
	_floor(dungeon, Rect2i(1, 2, 16, 1))
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("portal_local", 2, 2, {"color": "blue"}))
	assert(dungeon.place_entity("portal_local", 15, 2, {"color": "blue"}))
	assert(dungeon.place_entity("stairs_down", 16, 2))
	var model := DungeonProgression.analyze(dungeon)
	assert(model.is_complete())
	assert(model.distance_at(Vector2i(16, 2)) == 3)
	assert(model.maximum_distance() > 3)
	assert(model.main_routes()[0] == [Vector2i(1, 2), Vector2i(2, 2), Vector2i(15, 2), Vector2i(16, 2)])
	assert(not model.deepest_cells().has(Vector2i(16, 2)))
	assert(dungeon.place_entity("monster", 15, 2, {"monster_id": "skeleton"}))
	model = DungeonProgression.analyze(dungeon)
	assert(model.distance_at(Vector2i(16, 2)) == 15)
	assert(model.is_conditional(Vector2i(16, 2)))


func _test_keys_and_secrets() -> void:
	var dungeon := _walls(12, 7)
	_floor(dungeon, Rect2i(1, 3, 10, 1))
	_floor(dungeon, Rect2i(2, 1, 1, 2))
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity("door", 4, 3, {"lock_id": "key"}))
	assert(dungeon.place_entity("door", 7, 3, {"secret": true}))
	assert(dungeon.place_entity("stairs_down", 9, 3))
	var model := DungeonProgression.analyze(dungeon)
	assert(not model.is_reachable(Vector2i(5, 3)))
	assert(dungeon.place_entity("key", 2, 1))
	model = DungeonProgression.analyze(dungeon)
	assert(model.distance_at(Vector2i(5, 3)) == 4)
	assert(not model.is_conditional(Vector2i(5, 3)))
	assert(model.is_conditional(Vector2i(8, 3)))
	assert(model.distance_at(Vector2i(9, 3)) == 8)
	assert(not model.is_reachable(Vector2i(10, 3)))
	var keys := {"key": 1}
	assert(DungeonProgression.analyze(dungeon, [], keys).is_complete())
	assert(keys == {"key": 1})


func _test_exclusive_door_shortcut() -> void:
	var dungeon := _walls(10, 8)
	_floor(dungeon, Rect2i(1, 2, 8, 1))
	_floor(dungeon, Rect2i(1, 3, 1, 3))
	_floor(dungeon, Rect2i(8, 3, 1, 3))
	_floor(dungeon, Rect2i(1, 6, 8, 1))
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("door", 3, 2, {"lock_id": "key"}))
	assert(dungeon.place_entity("door", 6, 2, {"lock_id": "key"}))
	assert(dungeon.place_entity("portal", 8, 2, {"target_map_id": "next"}))
	var model := DungeonProgression.analyze(dungeon, [], {"key": 1})
	assert(model.is_complete())
	assert(model.is_reachable(Vector2i(3, 2)))
	assert(model.is_reachable(Vector2i(6, 2)))
	assert(model.distance_at(Vector2i(8, 2)) == 15)
	assert(model.main_routes()[0].size() == 16)
	var parameters := DungeonPopulationParameters.prepare("restless", {"entrance_protection_distance": 0})["parameters"] as DungeonPopulationParameters
	var geometry := DungeonPopulationGeometry.analyze(dungeon, parameters, [], [], {"key": 1})
	assert(geometry.cell_info(Vector2i(8, 2))["entrance_distance"] == model.distance_at(Vector2i(8, 2)))
	assert(DungeonProgression.analyze(dungeon, [], {"key": 2}).distance_at(Vector2i(8, 2)) == 7)


func _test_alternative_entries() -> void:
	var dungeon := DungeonMap.create_blank(12, 5)
	assert(dungeon.place_entity("player_spawn", 1, 2))
	var model := DungeonProgression.analyze(dungeon, [Vector2i(10, 2), Vector2i(1, 2), Vector2i(10, 2)])
	assert(model.entrances() == [Vector2i(1, 2), Vector2i(10, 2)])
	assert(model.distance_at(Vector2i(9, 2)) == 1)
	assert(model.distance_at(Vector2i(2, 2)) == 1)
	assert(model.main_routes().size() == 2)
	model = DungeonProgression.analyze(dungeon, [Vector2i(10, 2)])
	assert(model.distance_at(Vector2i(1, 2)) == 9)
	assert(not DungeonProgression.analyze(dungeon, [Vector2i(0, 0)]).is_complete())


func _test_arena_and_empty() -> void:
	var arena := DungeonMap.create_blank(12, 12)
	var before := JSON.stringify(arena.to_dict())
	var model := DungeonProgression.analyze(arena)
	assert(model.is_complete() and model.has_synthetic_entrance())
	assert(model.reachable_cells().size() == 100)
	assert(model.maximum_distance() == 18)
	assert(model.main_routes()[0].size() == 19)
	assert(JSON.stringify(arena.to_dict()) == before)
	model = DungeonProgression.analyze(_walls(4, 4))
	assert(model.is_complete() and model.reachable_cells().is_empty())
	assert(model.deepest_cells().is_empty() and model.main_routes().is_empty())
	var tiny := DungeonMap.create_blank(1, 1)
	assert(tiny.place_entity("player_spawn", 0, 0))
	model = DungeonProgression.analyze(tiny)
	assert(model.is_complete() and model.depth_at(Vector2i.ZERO) == 0.0)
	assert(model.main_routes() == [[Vector2i.ZERO]])


func _test_cancel_and_limit() -> void:
	var dungeon := DungeonMap.create_blank(9, 9)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	var model := DungeonProgression.analyze(dungeon, [], {}, cancellation)
	assert(not model.is_complete() and model.reachable_cells().is_empty())
	for x in range(2, 6):
		for y in range(2, 5):
			assert(dungeon.place_entity("door", x, y, {"lock_id": "key"}))
	model = DungeonProgression.analyze(dungeon, [], {"key": 12})
	assert(not model.is_complete() and model.reachable_cells().is_empty())


func _test_generated() -> void:
	var checked := 0
	for profile_id in DungeonGenerationCatalog.list_ids():
		for dense in [false, true]:
			for seed_value in ["42", "12345"]:
				var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, seed_value, dense)
				assert(prepared["ok"])
				var generated := DungeonGenerationService.generate(prepared["parameters"])
				assert(generated["ok"])
				var dungeon: DungeonMap = generated["draft"].map_data
				var before := JSON.stringify(dungeon.to_dict())
				var model := DungeonProgression.analyze(dungeon)
				assert(model.is_complete())
				assert(model.reachable_exits().has(dungeon.find_entity_position("stairs_down")))
				assert(not model.deepest_cells().is_empty() and model.maximum_distance() > 0)
				var route: Array = model.main_routes()[0]
				assert(route.front() == dungeon.find_entity_position("player_spawn"))
				assert(route.back() == dungeon.find_entity_position("stairs_down"))
				assert(route.size() - 1 == model.distance_at(route.back()))
				var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare("restless")["parameters"]
				var geometry := DungeonPopulationGeometry.analyze(dungeon, parameters)
				for cell in model.reachable_cells():
					assert(geometry.cell_info(cell)["entrance_distance"] == model.distance_at(cell))
				assert(JSON.stringify(dungeon.to_dict()) == before)
				checked += 1
	print("Progression generated maps: %d" % checked)


func _test_large() -> void:
	var dungeon := DungeonMap.create_blank(256, 256)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var start := Time.get_ticks_msec()
	var model := DungeonProgression.analyze(dungeon)
	print("Progression 256x256: %d ms" % (Time.get_ticks_msec() - start))
	assert(model.is_complete())
	assert(model.reachable_cells().size() == 254 * 254)
	assert(model.maximum_distance() == 506)

extends SceneTree


func _initialize() -> void:
	_test_geometry()
	_test_entrances_and_portals()
	_test_doors()
	_test_reservations()
	_test_incomplete()
	_test_generated()
	_test_large()
	print("Dungeon population geometry: OK")
	quit()


func _parameters(distance: int = 0) -> DungeonPopulationParameters:
	var result := DungeonPopulationParameters.prepare("restless", {"entrance_protection_distance": distance})
	assert(result["ok"])
	return result["parameters"]


func _walls(width: int, height: int) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(width, height)
	for row in dungeon.terrain:
		row.fill("wall")
	return dungeon


func _floor(dungeon: DungeonMap, area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			dungeon.set_terrain(x, y, "floor")


func _test_geometry() -> void:
	var dungeon := _walls(17, 11)
	_floor(dungeon, Rect2i(1, 1, 4, 4))
	_floor(dungeon, Rect2i(5, 2, 6, 1))
	_floor(dungeon, Rect2i(11, 1, 4, 4))
	_floor(dungeon, Rect2i(7, 3, 1, 4))
	_floor(dungeon, Rect2i(11, 7, 3, 3))
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 13, 3))
	var initial := JSON.stringify(dungeon.to_dict())
	var geometry := DungeonPopulationGeometry.analyze(dungeon, _parameters())
	assert(geometry.is_complete())
	assert(geometry.components().size() == 2)
	assert(geometry.rooms().size() == 3)
	assert(geometry.cell_info(Vector2i(2, 3))["kind"] == DungeonPopulationGeometry.ROOM)
	assert(geometry.cell_info(Vector2i(2, 3))["width"] == 4)
	assert(geometry.cell_info(Vector2i(6, 2))["kind"] == DungeonPopulationGeometry.CORRIDOR)
	assert(geometry.cell_info(Vector2i(6, 2))["width"] == 1)
	assert(geometry.cell_info(Vector2i(7, 2))["kind"] == DungeonPopulationGeometry.JUNCTION)
	assert(geometry.cell_info(Vector2i(7, 6))["kind"] == DungeonPopulationGeometry.DEAD_END)
	assert(geometry.cell_info(Vector2i(6, 2))["mandatory_route"])
	assert(geometry.is_candidate(Vector2i(6, 2)))
	assert(not DungeonPopulationPlacement.supports_group_at(geometry, Vector2i(6, 2)))
	assert(geometry.is_candidate(Vector2i(7, 3)))
	assert(geometry.is_candidate(Vector2i(7, 6)))
	assert(not geometry.is_candidate(Vector2i(12, 8)))
	assert(geometry.cell_info(Vector2i(12, 8))["reachable"] == false)
	assert(geometry.cell_info(Vector2i(0, 0)).is_empty())
	assert(JSON.stringify(dungeon.to_dict()) == initial)
	var stable := DungeonPopulationGeometry.analyze(dungeon, _parameters())
	assert(stable.candidates() == geometry.candidates())
	assert(stable.area_cells() == geometry.area_cells())
	var detached := geometry.cell_info(Vector2i(7, 6))
	detached.clear()
	assert(geometry.is_candidate(Vector2i(7, 6)))
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(7, 6)))
	var occupied := DungeonPopulationGeometry.analyze(dungeon, _parameters())
	assert(occupied.area_cells() == geometry.area_cells())
	assert(occupied.cell_info(Vector2i(7, 6))["occupied"])
	assert(not occupied.is_candidate(Vector2i(7, 6)))
	var no_spawn := DungeonMap.create_blank(6, 6)
	assert(DungeonPopulationGeometry.analyze(no_spawn, _parameters()).candidates().is_empty())
	assert(DungeonPopulationGeometry.analyze(no_spawn, _parameters(), [Vector2i(2, 2)]).is_candidate(Vector2i(3, 3)))


func _test_entrances_and_portals() -> void:
	var dungeon := _walls(17, 10)
	_floor(dungeon, Rect2i(1, 1, 4, 4))
	_floor(dungeon, Rect2i(6, 1, 4, 4))
	_floor(dungeon, Rect2i(11, 1, 4, 4))
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("portal_local", 2, 1, {"color": "blue"}))
	assert(dungeon.place_entity("portal_local", 7, 1, {"color": "blue"}))
	var geometry := DungeonPopulationGeometry.analyze(dungeon, _parameters(3), [Vector2i(12, 2)])
	assert(geometry.entrances() == [Vector2i(1, 1), Vector2i(12, 2)])
	assert(geometry.cell_info(Vector2i(7, 2))["entrance_distance"] == 3)
	assert(not geometry.is_candidate(Vector2i(7, 2)))
	assert(geometry.is_candidate(Vector2i(9, 4)))
	assert(not geometry.is_candidate(Vector2i(7, 1)))
	assert(not geometry.is_candidate(Vector2i(12, 2)))
	assert(geometry.cell_info(Vector2i(14, 4))["entrance_distance"] == 4)
	assert(geometry.is_candidate(Vector2i(14, 4)))
	assert(DungeonPopulationGeometry.analyze(dungeon, _parameters()).cell_info(Vector2i(14, 4))["reachable"] == false)
	assert(dungeon.place_entity("monster", 7, 1, {"monster_id": "skeleton"}))
	geometry = DungeonPopulationGeometry.analyze(dungeon, _parameters())
	assert(not geometry.cell_info(Vector2i(9, 4))["reachable"])

	var winding := _walls(8, 8)
	_floor(winding, Rect2i(1, 1, 5, 1))
	_floor(winding, Rect2i(5, 2, 1, 3))
	_floor(winding, Rect2i(2, 4, 3, 1))
	assert(winding.place_entity("player_spawn", 1, 1))
	geometry = DungeonPopulationGeometry.analyze(winding, _parameters(5))
	assert(geometry.cell_info(Vector2i(2, 4))["entrance_distance"] == 10)
	assert(geometry.is_candidate(Vector2i(2, 4)))


func _test_doors() -> void:
	var dungeon := _walls(16, 8)
	_floor(dungeon, Rect2i(1, 1, 4, 5))
	_floor(dungeon, Rect2i(5, 3, 2, 1))
	_floor(dungeon, Rect2i(7, 1, 3, 5))
	_floor(dungeon, Rect2i(10, 3, 2, 1))
	_floor(dungeon, Rect2i(12, 1, 3, 5))
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("door", 5, 3, {"lock_id": "key"}))
	assert(dungeon.place_entity("door", 10, 3, {"secret": true}))
	var geometry := DungeonPopulationGeometry.analyze(dungeon, _parameters())
	assert(not geometry.cell_info(Vector2i(8, 2))["reachable"])
	assert(not geometry.cell_info(Vector2i(13, 2))["reachable"])
	var alternate := DungeonPopulationGeometry.analyze(dungeon, _parameters(), [Vector2i(7, 1)])
	assert(alternate.is_candidate(Vector2i(8, 2)))
	assert(not alternate.is_candidate(Vector2i(7, 1)))
	assert(dungeon.place_entity("key", 3, 2))
	geometry = DungeonPopulationGeometry.analyze(dungeon, _parameters())
	assert(geometry.is_candidate(Vector2i(8, 2)))
	assert(not geometry.cell_info(Vector2i(8, 2))["conditional"])
	assert(geometry.is_candidate(Vector2i(13, 2)))
	assert(geometry.cell_info(Vector2i(13, 2))["conditional"])
	assert(not geometry.is_candidate(Vector2i(5, 3)))
	assert(not geometry.is_candidate(Vector2i(10, 3)))

	var corridor := _walls(10, 5)
	_floor(corridor, Rect2i(1, 2, 8, 1))
	assert(corridor.place_entity("player_spawn", 1, 2))
	assert(corridor.place_entity("door", 3, 2, {"lock_id": "key"}))
	assert(corridor.place_entity("door", 5, 2, {"lock_id": "key"}))
	var keys := {"key": 1}
	geometry = DungeonPopulationGeometry.analyze(corridor, _parameters(), [], [], keys)
	assert(geometry.cell_info(Vector2i(4, 2))["reachable"])
	assert(not geometry.cell_info(Vector2i(6, 2))["reachable"])
	assert(keys == {"key": 1})
	assert(corridor.place_entity("key", 4, 2))
	geometry = DungeonPopulationGeometry.analyze(corridor, _parameters(), [], [], keys)
	assert(geometry.is_candidate(Vector2i(8, 2)))
	assert(corridor.place_entity("stairs_down", 6, 2))
	geometry = DungeonPopulationGeometry.analyze(corridor, _parameters(), [], [], keys)
	assert(not geometry.cell_info(Vector2i(8, 2))["reachable"])
	assert(not geometry.is_candidate(Vector2i(5, 2)))
	assert(DungeonReachability.analyze_from(corridor, Vector2i(1, 2), Vector2i(-1, -1), keys)["possible"].has(Vector2i(8, 2)))

	var exit_key := _walls(9, 7)
	_floor(exit_key, Rect2i(1, 3, 7, 1))
	_floor(exit_key, Rect2i(2, 4, 1, 2))
	assert(exit_key.place_entity("player_spawn", 1, 3))
	assert(exit_key.place_entity("stairs_down", 2, 5))
	assert(exit_key.place_entity("key", 2, 5))
	assert(exit_key.place_entity("door", 4, 3))
	geometry = DungeonPopulationGeometry.analyze(exit_key, _parameters())
	assert(not geometry.cell_info(Vector2i(7, 3))["reachable"])
	assert(DungeonReachability.analyze(exit_key)["possible"].has(Vector2i(7, 3)))


func _test_reservations() -> void:
	var dungeon := DungeonMap.create_blank(12, 12)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("stairs_down", 10, 10))
	assert(dungeon.place_entity("portal", 8, 8))
	assert(dungeon.place_entity("trap", 4, 4))
	assert(dungeon.place_entity("trigger", 5, 5))
	assert(dungeon.place_entity("chest", 6, 6))
	assert(dungeon.place_entity("monster", 7, 7, {"monster_id": "kadavr"}))
	assert(dungeon.place_entity(SlidingPlates.TRIGGER, 2, 2))
	assert(dungeon.set_terrain(3, 8, "wall"))
	assert(dungeon.cycle_sliding_plates_mark(Vector2i(3, 8)).is_empty())
	assert(dungeon.sliding_plates_reserves(Vector2i(4, 8)))
	assert(dungeon.set_monster_wander_forbidden(Vector2i(5, 8), true))
	var snapshot := JSON.stringify(dungeon.to_dict())
	var geometry := DungeonPopulationGeometry.analyze(dungeon, _parameters(), [], [Vector2i(6, 8)])
	for entity in dungeon.entities:
		assert(geometry.is_candidate(Vector2i(entity["x"], entity["y"])) == DungeonRewardSourceCatalog.can_share_with_monster(entity))
	for cell in [Vector2i(4, 8), Vector2i(5, 8), Vector2i(6, 8)]:
		assert(geometry.cell_info(cell)["reserved"] and not geometry.is_candidate(cell))
	assert(geometry.area_cells().has(Vector2i(7, 7)))
	assert(geometry.area_cells().has(Vector2i(6, 6)))
	assert(JSON.stringify(dungeon.to_dict()) == snapshot and not dungeon.sliding_plates_is_shifted())


func _test_incomplete() -> void:
	var dungeon := DungeonMap.create_blank(9, 9)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	for x in range(2, 6):
		for y in range(2, 5):
			assert(dungeon.place_entity("door", x, y, {"lock_id": "key"}))
	var geometry := DungeonPopulationGeometry.analyze(dungeon, _parameters(), [], [], {"key": 12})
	assert(not geometry.is_complete())
	assert(geometry.candidates().is_empty() and geometry.area_cells().is_empty())

	var tiny := DungeonMap.create_blank(1, 1)
	assert(tiny.place_entity("player_spawn", 0, 0))
	geometry = DungeonPopulationGeometry.analyze(tiny, _parameters())
	assert(geometry.is_complete() and geometry.candidates().is_empty())


func _test_generated() -> void:
	var count := 0
	for profile_id in DungeonGenerationCatalog.list_ids():
		for dense in [false, true]:
			for seed_value in ["42", "12345", "98765"]:
				var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, seed_value, dense)
				assert(prepared["ok"])
				var generated := DungeonGenerationService.generate(prepared["parameters"])
				assert(generated["ok"])
				var dungeon: DungeonMap = generated["draft"].map_data
				var snapshot := JSON.stringify(dungeon.to_dict())
				for population_id in DungeonPopulationCatalog.list_ids():
					var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare(population_id)["parameters"]
					var geometry := DungeonPopulationGeometry.analyze(dungeon, parameters)
					assert(geometry.is_complete())
					assert(not geometry.candidates().is_empty())
					var seen := {}
					for cell in geometry.candidates():
						assert(not seen.has(cell))
						seen[cell] = true
						assert(dungeon.get_terrain(cell.x, cell.y) == "floor")
						assert(dungeon.can_place_population_monster_at(cell))
						var info := geometry.cell_info(cell)
						assert(info["reachable"] and not info["reserved"])
						assert(info["entrance_distance"] > int(parameters.to_dict()["settings"]["entrance_protection_distance"]))
					count += 1
				assert(JSON.stringify(dungeon.to_dict()) == snapshot)
	print("Population geometry generated map/profile cases: ", count)


func _test_large() -> void:
	var dungeon := DungeonMap.create_blank(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("stairs_down", dungeon.width - 2, dungeon.height - 2))
	var start := Time.get_ticks_msec()
	var geometry := DungeonPopulationGeometry.analyze(dungeon, _parameters())
	assert(geometry.is_complete())
	assert(geometry.components().size() == 1 and geometry.rooms().size() == 1)
	assert(geometry.candidates().size() == (dungeon.width - 2) * (dungeon.height - 2) - 2)
	print("Population geometry maximum open map: ", Time.get_ticks_msec() - start, " ms")

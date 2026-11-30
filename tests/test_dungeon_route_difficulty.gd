extends SceneTree


func _initialize() -> void:
	_test_equal_distances()
	_test_detour()
	_test_guarded_key_and_exclusive_doors()
	_test_alternative_guarded_keys()
	_test_portal_and_alternative_entries()
	_test_traps_and_secret()
	_test_bond_and_snapshot()
	_test_empty_and_cancel()
	_test_generated_population()
	_test_large()
	print("Dungeon route difficulty: OK")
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


func _test_equal_distances() -> void:
	var dungeon := _walls(15, 7)
	_floor(dungeon, Rect2i(1, 3, 13, 1))
	assert(dungeon.place_entity("player_spawn", 7, 3))
	assert(dungeon.place_entity("monster", 4, 3, {"monster_id": "skeleton"}, "weak"))
	assert(dungeon.place_population_monster(["skeleton", "skeleton"], Vector2i(10, 3), "group"))
	var before := dungeon.to_dict()
	var model := DungeonRouteDifficulty.analyze(dungeon)
	assert(model.is_complete())
	var left := Vector2i(1, 3)
	var right := Vector2i(13, 3)
	assert(model.depth_at(left) == model.depth_at(right))
	assert(model.difficulty_at(left) > 0)
	assert(model.difficulty_at(right) == 2 * model.difficulty_at(left))
	assert(model.route_info(right)["encounters"] == 1)
	assert(model.route_info(right)["combat_required"])
	assert(model.encounter_requirement(right, "group") == DungeonRouteDifficulty.EncounterRequirement.REQUIRED)
	assert(model.encounter_requirement(right, "weak") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)
	assert(model.goal_candidates(1, 0.9) == [right])
	assert(model.relative_difficulty_at(right) == 1.0)
	assert(model.goal_candidates(0).is_empty())
	assert(model.difficulty_at(Vector2i(0, 0)) == -1)
	assert(model.route_info(Vector2i(0, 0)).is_empty())
	assert(dungeon.to_dict() == before)


func _test_detour() -> void:
	var dungeon := _walls(12, 8)
	_floor(dungeon, Rect2i(1, 2, 10, 1))
	_floor(dungeon, Rect2i(1, 3, 1, 3))
	_floor(dungeon, Rect2i(10, 3, 1, 3))
	_floor(dungeon, Rect2i(1, 5, 10, 1))
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("monster", 5, 2, {"monster_id": "kadavr"}, "strong"))
	var target := Vector2i(10, 2)
	var model := DungeonRouteDifficulty.analyze(dungeon)
	assert(model.is_complete())
	assert(model.route_info(target)["distance"] == 9)
	assert(model.route_info(target)["steps"] == 15)
	assert(model.difficulty_at(target) == 0)
	assert(not model.route_info(target)["combat_required"])
	assert(model.encounter_requirement(target, "strong") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)
	assert(model.encounter_requirement(Vector2i(5, 2), "strong") == DungeonRouteDifficulty.EncounterRequirement.REQUIRED)
	assert(dungeon.place_entity("monster", 5, 5, {"monster_id": "skeleton"}, "weak"))
	model = DungeonRouteDifficulty.analyze(dungeon)
	assert(model.difficulty_at(target) == model.encounter_difficulty("weak"))
	assert(model.encounter_difficulty("strong") > model.encounter_difficulty("weak"))
	assert(model.route_info(target)["combat_required"])
	assert(model.encounter_requirement(target, "strong") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)
	assert(model.encounter_requirement(target, "weak") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)


func _test_guarded_key_and_exclusive_doors() -> void:
	var dungeon := _walls(12, 8)
	_floor(dungeon, Rect2i(1, 3, 10, 1))
	_floor(dungeon, Rect2i(2, 1, 1, 2))
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity("door", 5, 3, {"lock_id": "key"}))
	assert(dungeon.place_entity("monster", 2, 1, {"monster_id": "skeleton"}, "guard"))
	assert(dungeon.set_monster_loot("guard", ["key"]))
	var target := Vector2i(10, 3)
	var model := DungeonRouteDifficulty.analyze(dungeon)
	assert(model.is_complete() and model.is_reachable(target))
	assert(model.route_info(target)["combat_required"])
	assert(model.encounter_requirement(target, "guard") == DungeonRouteDifficulty.EncounterRequirement.REQUIRED)
	assert(model.difficulty_at(target) >= model.encounter_difficulty("guard"))
	assert(model.route_info(target)["required_encounter_floor"] == model.encounter_difficulty("guard"))
	model = DungeonRouteDifficulty.analyze(dungeon, [], {"key": 1})
	assert(not model.route_info(target)["combat_required"])
	assert(model.encounter_requirement(target, "guard") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)

	dungeon = _walls(10, 8)
	_floor(dungeon, Rect2i(1, 2, 8, 1))
	_floor(dungeon, Rect2i(1, 3, 1, 3))
	_floor(dungeon, Rect2i(8, 3, 1, 3))
	_floor(dungeon, Rect2i(1, 6, 8, 1))
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("door", 3, 2, {"lock_id": "key"}))
	assert(dungeon.place_entity("door", 6, 2, {"lock_id": "key"}))
	assert(dungeon.place_entity("monster", 5, 6, {"monster_id": "skeleton"}, "detour"))
	target = Vector2i(8, 2)
	model = DungeonRouteDifficulty.analyze(dungeon, [], {"key": 1})
	assert(model.is_complete() and model.route_info(target)["steps"] == 15)
	assert(model.encounter_requirement(target, "detour") == DungeonRouteDifficulty.EncounterRequirement.REQUIRED)
	model = DungeonRouteDifficulty.analyze(dungeon, [], {"key": 2})
	assert(model.route_info(target)["steps"] == 7)
	assert(not model.route_info(target)["combat_required"])


func _test_alternative_guarded_keys() -> void:
	var dungeon := _walls(12, 8)
	_floor(dungeon, Rect2i(1, 3, 10, 1))
	_floor(dungeon, Rect2i(2, 1, 1, 2))
	_floor(dungeon, Rect2i(3, 4, 1, 2))
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity("door", 5, 3, {"lock_id": "key"}))
	assert(dungeon.place_entity("monster", 2, 1, {"monster_id": "kadavr"}, "strong"))
	assert(dungeon.set_monster_loot("strong", ["key"]))
	assert(dungeon.place_entity("monster", 3, 5, {"monster_id": "skeleton"}, "weak"))
	assert(dungeon.set_monster_loot("weak", ["key"]))
	var target := Vector2i(10, 3)
	var model := DungeonRouteDifficulty.analyze(dungeon)
	assert(model.is_complete())
	assert(model.route_info(target)["required_encounter_floor"] == model.encounter_difficulty("weak"))
	assert(model.route_info(target)["combat_required"])
	assert(model.encounter_requirement(target, "strong") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)
	assert(model.encounter_requirement(target, "weak") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)


func _test_portal_and_alternative_entries() -> void:
	var dungeon := _walls(18, 8)
	_floor(dungeon, Rect2i(1, 2, 16, 1))
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("portal_local", 2, 2, {"color": "blue"}))
	assert(dungeon.place_entity("portal_local", 15, 2, {"color": "blue"}))
	assert(dungeon.place_entity("monster", 8, 2, {"monster_id": "skeleton"}, "middle"))
	assert(dungeon.place_entity("stairs_down", 16, 2))
	var target := Vector2i(16, 2)
	var model := DungeonRouteDifficulty.analyze(dungeon)
	assert(model.is_complete())
	assert(model.route_info(target)["steps"] == 3)
	assert(model.difficulty_at(target) == 0)
	assert(not model.is_reachable(Vector2i(17, 2)))
	assert(model.encounter_requirement(target, "middle") == DungeonRouteDifficulty.EncounterRequirement.AVOIDABLE)
	model = DungeonRouteDifficulty.analyze(dungeon, [Vector2i(7, 2), Vector2i(9, 2)])
	assert(model.route_info(Vector2i(10, 2))["steps"] == 1)
	assert(model.difficulty_at(Vector2i(10, 2)) == 0)


func _test_traps_and_secret() -> void:
	var dungeon := _walls(15, 7)
	_floor(dungeon, Rect2i(1, 3, 13, 1))
	assert(dungeon.place_entity("player_spawn", 7, 3))
	assert(dungeon.place_entity("trap", 4, 3, {"trap_id": "spikes"}))
	assert(dungeon.place_entity("door", 10, 3, {"lock_id": "unlocked"}, "door"))
	assert(dungeon.attach_door_trap("door", "door_crossbow"))
	assert(dungeon.place_entity("door", 12, 3, {"secret": true}))
	var model := DungeonRouteDifficulty.analyze(dungeon)
	assert(model.is_complete())
	assert(model.difficulty_at(Vector2i(1, 3)) > 0)
	assert(model.difficulty_at(Vector2i(10, 3)) > 0)
	assert(model.difficulty_at(Vector2i(13, 3)) > model.difficulty_at(Vector2i(11, 3)))
	assert(not model.route_info(Vector2i(13, 3))["combat_required"])


func _test_bond_and_snapshot() -> void:
	var dungeon := DungeonMap.create_blank(12, 5)
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("monster", 5, 2, {"monster_id": "rabbit_symbiont"}, "bond"))
	var rules := DungeonRouteDifficultyRules.new()
	rules.health_weight = 1
	var model := DungeonRouteDifficulty.analyze(dungeon, [], {}, null, rules)
	var definition := MonsterCatalog.get_monster("rabbit_symbiont")
	var companion := MonsterCatalog.get_monster(definition.battle_bond.companion_monster_id)
	assert(model.is_complete())
	assert(model.encounter_difficulty("bond") == definition.max_health + companion.max_health)
	assert(model.encounter_requirement(Vector2i(5, 2), "bond") == DungeonRouteDifficulty.EncounterRequirement.REQUIRED)
	dungeon.entities = []
	rules.health_weight = 0
	assert(model.encounter_difficulty("bond") == definition.max_health + companion.max_health)
	assert(model.encounter_requirement(Vector2i(5, 2), "bond") == DungeonRouteDifficulty.EncounterRequirement.REQUIRED)


func _test_empty_and_cancel() -> void:
	var model := DungeonRouteDifficulty.analyze(_walls(4, 4))
	assert(model.is_complete() and model.goal_candidates(10).is_empty())
	var arena := DungeonMap.create_blank(12, 12)
	model = DungeonRouteDifficulty.analyze(arena)
	assert(model.is_complete())
	assert(model.maximum_difficulty() == 0)
	assert(model.goal_candidates(1) == [Vector2i(10, 10)])
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	model = DungeonRouteDifficulty.analyze(arena, [], {}, cancellation)
	assert(not model.is_complete() and model.goal_candidates(1).is_empty())
	assert(not DungeonRouteDifficulty.analyze(arena, [Vector2i(0, 0)]).is_complete())
	var invalid := DungeonRouteDifficultyRules.new()
	invalid.health_weight = -1
	assert(not DungeonRouteDifficulty.analyze(arena, [], {}, null, invalid).is_complete())
	var locked := DungeonMap.create_blank(9, 9)
	assert(locked.place_entity("player_spawn", 1, 1))
	for x in range(2, 6):
		for y in range(2, 5):
			assert(locked.place_entity("door", x, y, {"lock_id": "key"}))
	model = DungeonRouteDifficulty.analyze(locked, [], {"key": 12})
	assert(not model.is_complete() and model.reachable_cells().is_empty())
	assert(model.route_info(Vector2i(1, 1)).is_empty())


func _test_generated_population() -> void:
	for profile_id in DungeonGenerationCatalog.list_ids():
		var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, "42")
		assert(prepared["ok"])
		var generated := DungeonGenerationService.generate(prepared["parameters"])
		assert(generated["ok"])
		var dungeon: DungeonMap = generated["draft"].map_data
		var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare("restless")["parameters"]
		var result := DungeonPopulationService.generate(dungeon, parameters, 42)
		assert(result["ok"])
		for encounter: Dictionary in result["draft"]["encounters"]:
			assert(dungeon.place_population_monster(encounter["party"], encounter["cell"], encounter["id"]))
		var before := dungeon.to_dict().duplicate(true)
		var model := DungeonRouteDifficulty.analyze(dungeon)
		var again := DungeonRouteDifficulty.analyze(dungeon)
		var progression := DungeonProgression.analyze(dungeon)
		assert(model.is_complete() and again.is_complete() and progression.is_complete())
		assert(model.reachable_cells() == progression.reachable_cells())
		assert(model.goal_candidates(10) == again.goal_candidates(10))
		for cell in model.reachable_cells():
			assert(model.route_info(cell) == again.route_info(cell))
			assert(model.depth_at(cell) == progression.depth_at(cell))
		assert(dungeon.to_dict() == before)


func _test_large() -> void:
	var arena := DungeonMap.create_blank(256, 256)
	assert(arena.place_entity("player_spawn", 1, 1))
	for y in range(10, 250, 10):
		assert(arena.place_entity("monster", 100, y, {"monster_id": "skeleton"}))
	var start := Time.get_ticks_msec()
	var model := DungeonRouteDifficulty.analyze(arena)
	print("Route difficulty 256x256: %d ms" % (Time.get_ticks_msec() - start))
	assert(model.is_complete())
	assert(model.route_info(Vector2i(254, 254))["steps"] == 506)
	assert(model.difficulty_at(Vector2i(254, 254)) == 0)
	assert(model.goal_candidates(10).size() == 10)

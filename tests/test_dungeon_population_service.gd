extends SceneTree


class CheckpointCancellation extends GenerationCancellation:
	var reached := Semaphore.new()
	var resume := Semaphore.new()
	var checks := 0

	func is_cancelled() -> bool:
		checks += 1
		if checks == 100:
			reached.post()
			resume.wait()
		return super.is_cancelled()


func _initialize() -> void:
	_test_reproducible_draft()
	_test_retained_and_replaced()
	_test_validation()
	_test_empty()
	_test_context()
	_test_cancellation()
	_test_large_map()
	print("Dungeon population service: OK")
	quit()


func _parameters(overrides: Dictionary = {}) -> DungeonPopulationParameters:
	var settings := {"density": 0.6, "encounter_density": -1.0, "entrance_protection_distance": 0, "encounter_min_distance": 3, "group_probability": 0.0, "monster_weights": {"skeleton": 1.0}}
	settings.merge(overrides, true)
	var prepared := DungeonPopulationParameters.prepare("inferno", settings)
	assert(prepared["ok"], str(prepared))
	return prepared["parameters"]


func _map() -> DungeonMap:
	var dungeon := DungeonMap.create_blank(17, 17)
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	return dungeon


func _test_reproducible_draft() -> void:
	var dungeon := _map()
	var parameters := _parameters({"group_probability": 1.0})
	var before := dungeon.to_dict().duplicate(true)
	var snapshot := dungeon.copy_for_population()
	seed(876)
	var expected_rng := randi()
	seed(876)
	var result := DungeonPopulationService.generate(snapshot, parameters, -9223372036854775807)
	assert(result["ok"], str(result))
	var draft: Dictionary = result["draft"]
	assert(draft["placed_count"] > 0 and draft["seed"] == -9223372036854775807)
	assert(draft["algorithm_version"] == DungeonPopulationService.ALGORITHM_VERSION)
	assert(result == DungeonPopulationService.generate(snapshot, parameters, -9223372036854775807))
	assert(draft["encounters"] != DungeonPopulationService.generate(snapshot, parameters, 921)["draft"]["encounters"])
	assert(DungeonPopulationService.validate_draft(snapshot, parameters, draft) == result["validation"])
	assert(randi() == expected_rng)
	assert(snapshot.to_dict() == before and dungeon.to_dict() == before)
	var copy := snapshot.copy_for_population()
	for encounter: Dictionary in draft["encounters"]:
		assert(copy.place_population_monster(encounter["party"], encounter["cell"], encounter["id"]))
	assert(dungeon.to_dict() == before and snapshot.to_dict() == before)
	copy.entities[0]["properties"]["probe"] = true
	assert(snapshot.to_dict() == before)
	var first: Dictionary = draft["encounters"][0]
	first["party"].clear()
	assert(DungeonPopulationService.generate(snapshot, parameters, -9223372036854775807)["draft"]["encounters"][0]["party"].size() > 0)


func _test_retained_and_replaced() -> void:
	var dungeon := _map()
	assert(dungeon.place_entity("monster", 4, 4, {"monster_id": "skeleton"}, "author"))
	assert(dungeon.place_population_monster(["skeleton", "skeleton"], Vector2i(8, 8), "population_000000000000002a_0"))
	assert(dungeon.place_entity("chest", 7, 7, {}, "population_000000000000002a_1"))
	var before := dungeon.to_dict().duplicate(true)
	var parameters := _parameters({"monster_limits": {"skeleton": 5}})
	var append := DungeonPopulationService.generate(dungeon, parameters, 42)
	var replace := DungeonPopulationService.generate(dungeon, parameters, 42, true)
	assert(append["ok"] and replace["ok"])
	assert(append["draft"]["retained_count"] == 3 and append["draft"]["placed_count"] == 2)
	assert(append["draft"]["replace_ids"].is_empty())
	assert(replace["draft"]["retained_count"] == 1 and replace["draft"]["placed_count"] == 4)
	assert(replace["draft"]["replace_ids"] == ["population_000000000000002a_0"])
	assert(replace["validation"]["replaced_count"] == 2)
	assert(not DungeonPopulationService.validate_draft(dungeon, parameters, replace["draft"])["ok"])
	for encounter: Dictionary in replace["draft"]["encounters"]:
		assert(not dungeon.has_entity_id(encounter["id"]))
	assert(dungeon.to_dict() == before)


func _test_validation() -> void:
	var dungeon := _map()
	var parameters := _parameters({"monster_limits": {"skeleton": 4}})
	var result := DungeonPopulationService.generate(dungeon, parameters, 47)
	assert(result["ok"] and result["draft"]["placed_count"] == 4)
	var draft: Dictionary = result["draft"]
	var changed := draft.duplicate(true)
	changed["encounters"][0]["cell"] = Vector2i(1, 1)
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_position")
	changed = draft.duplicate(true)
	changed["encounters"][1]["cell"] = changed["encounters"][0]["cell"]
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_position")
	var geometry := DungeonPopulationGeometry.analyze(dungeon, parameters)
	var first_cell: Vector2i = draft["encounters"][0]["cell"]
	for direction: Vector2i in DungeonPopulationGeometry.DIRECTIONS:
		if geometry.is_candidate(first_cell + direction):
			changed["encounters"][1]["cell"] = first_cell + direction
			assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_position")
			break
	changed = draft.duplicate(true)
	changed["encounters"][1]["id"] = changed["encounters"][0]["id"]
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "duplicate_or_invalid_id")
	changed = draft.duplicate(true)
	changed["encounters"][0]["id"] = "entry"
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "duplicate_or_invalid_id")
	for forbidden in ["unknown", "rabbit_symbiont"]:
		changed = draft.duplicate(true)
		changed["encounters"][0]["party"][0] = forbidden
		assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_species_or_group")
	changed = draft.duplicate(true)
	changed["encounters"][0]["party"].append("skeleton")
	assert(not DungeonPopulationService.validate_draft(dungeon, parameters, changed)["ok"])
	changed = draft.duplicate(true)
	changed["placed_count"] += 1
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_count")
	changed = draft.duplicate(true)
	changed["algorithm_version"] += 1
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_version_or_seed")
	changed = draft.duplicate(true)
	changed["replace_ids"] = ["entry"]
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_budget")
	changed = draft.duplicate(true)
	changed["encounters"][0]["party"] = [42]
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed)["error"] == "invalid_party")
	var cell: Vector2i = draft["encounters"][0]["cell"]
	assert(dungeon.place_entity("chest", cell.x, cell.y, {}, "reward"))
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, draft)["ok"])
	assert(dungeon.set_chest_contents("reward", ["key"]))
	assert(not DungeonPopulationService.validate_draft(dungeon, parameters, draft)["ok"])


func _test_empty() -> void:
	var dungeon := _map()
	var empty := DungeonPopulationService.generate(dungeon, _parameters({"density": 0.0}), 1)
	assert(empty["ok"] and empty["draft"]["encounters"].is_empty() and empty["validation"]["reason"] == "no_demand")
	empty = DungeonPopulationService.generate(dungeon, _parameters({"monster_weights": {}}), 1)
	assert(empty["ok"] and empty["draft"]["placed_count"] == 0 and empty["validation"]["reason"] == "no_capacity")
	var limited := DungeonPopulationService.generate(dungeon, _parameters({"encounter_min_distance": DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE}), 1)
	assert(limited["ok"] and limited["draft"]["placed_count"] == 1 and limited["validation"]["reason"] == "placement_limited")
	assert(not DungeonPopulationService.generate(null, _parameters(), 1)["ok"])
	assert(not DungeonPopulationService.generate(dungeon, null, 1)["ok"])
	var entities := dungeon.entities
	var duplicate: Dictionary = entities[0].duplicate(true)
	duplicate["x"] = 2
	entities.append(duplicate)
	dungeon.entities = entities
	assert(DungeonPopulationService.generate(dungeon, _parameters(), 1)["error"] == "invalid_source_ids")


func _test_context() -> void:
	var dungeon := DungeonMap.create_blank(13, 13)
	for y in range(13):
		assert(dungeon.get_terrain(6, y) == "wall" or dungeon.set_terrain(6, y, "wall"))
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var parameters := _parameters({"entrance_protection_distance": 2, "encounter_min_distance": 0, "density": 1.0})
	var entries: Array[Vector2i] = [Vector2i(8, 2)]
	var reserved: Array[Vector2i] = [Vector2i(9, 9)]
	var result := DungeonPopulationService.generate(dungeon, parameters, 47, false, entries, reserved)
	assert(result["ok"])
	var right := false
	for encounter: Dictionary in result["draft"]["encounters"]:
		var cell: Vector2i = encounter["cell"]
		assert(cell != reserved[0])
		if cell.x > 6:
			right = true
			assert(absi(cell.x - 8) + absi(cell.y - 2) > 2)
	assert(right)
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, result["draft"], false, entries, reserved)["ok"])
	assert(not DungeonPopulationService.validate_draft(dungeon, parameters, result["draft"])["ok"])
	assert(dungeon.set_terrain(6, 6, "floor"))
	assert(dungeon.place_entity("door", 6, 6, {"lock_id": "key"}))
	var keys := {"key": 1}
	result = DungeonPopulationService.generate(dungeon, parameters, 47, false, [], reserved, keys)
	assert(result["ok"] and keys == {"key": 1})
	right = false
	for encounter: Dictionary in result["draft"]["encounters"]:
		right = right or encounter["cell"].x > 6
	assert(right)
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, result["draft"], false, [], reserved, keys)["ok"])
	assert(not DungeonPopulationService.validate_draft(dungeon, parameters, result["draft"], false, [], reserved)["ok"])


func _test_cancellation() -> void:
	var dungeon := DungeonMap.create_blank(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var parameters := _parameters()
	var token := GenerationCancellation.new()
	token.cancel()
	var result := DungeonPopulationService.generate(dungeon, parameters, 9, false, [], [], {}, token)
	assert(not result["ok"] and result["error"] == "cancelled" and not result.has("draft"))
	var checkpoint := CheckpointCancellation.new()
	var worker := Thread.new()
	var cells: Array[Vector2i] = []
	assert(worker.start(DungeonPopulationService.generate.bind(dungeon.copy_for_population(), parameters, 9, false, cells, cells, {}, checkpoint)) == OK)
	checkpoint.reached.wait()
	checkpoint.cancel()
	checkpoint.resume.post()
	result = worker.wait_to_finish()
	assert(not result["ok"] and result["error"] == "cancelled" and not result.has("draft"))
	assert(dungeon.entities.size() == 1)
	var small := _map()
	assert(worker.start(DungeonPopulationService.generate.bind(small.copy_for_population(), parameters, 9)) == OK)
	result = worker.wait_to_finish()
	assert(result["ok"] and result == DungeonPopulationService.generate(small, parameters, 9))


func _test_large_map() -> void:
	var dungeon := DungeonMap.create_blank(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("stairs_down", dungeon.width - 2, dungeon.height - 2))
	var parameters := _parameters({"max_monsters": 12, "group_probability": 1.0})
	var started := Time.get_ticks_msec()
	var result := DungeonPopulationService.generate(dungeon, parameters, 9223372036854775807)
	assert(result["ok"] and result["draft"]["placed_count"] == 12)
	print("Maximum map population service: ", Time.get_ticks_msec() - started, " ms")

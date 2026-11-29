extends SceneTree


func _initialize() -> void:
	_test_limits()
	_test_retry()
	_test_validation()
	print("Dungeon generation validation: OK")
	quit()


func _test_limits() -> void:
	var profile := DungeonGenerationCatalog.definition("catacombs").duplicate() as DungeonGenerationProfile
	for limit in [0, -1, 33]:
		profile.max_attempts = limit
		assert(profile.validation_error() == "invalid_attempt_limit")
	var original := DungeonGenerationCatalog.definition("catacombs")
	var old_count := original.secret_area_count
	var old_limit := original.max_attempts
	original.secret_area_count = 2
	original.max_attempts = 3
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(12, 12), "catacombs", 42)["parameters"]
	original.secret_area_count = old_count
	original.max_attempts = old_limit
	var result := DungeonGenerationService.generate(parameters)
	assert(not result["ok"] and not result.has("draft"))
	assert(result["attempts"] == 3 and result["failures"].size() == 3)
	assert(result["error"] == "insufficient_graph_capacity" and result["seed"] == "42")
	assert(not result["message"].is_empty() and not result["validation"]["ok"])
	assert(result == DungeonGenerationService.generate(parameters))


func _test_retry() -> void:
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var old_length := profile.corridor_max_length
	var old_limit := profile.max_attempts
	profile.corridor_max_length = 3
	profile.max_attempts = 1
	var single: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", 4)["parameters"]
	profile.max_attempts = 8
	var repeated: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", 4)["parameters"]
	profile.corridor_max_length = old_length
	profile.max_attempts = old_limit
	var original := repeated.to_dict()
	var failure := DungeonGenerationService.generate(single)
	assert(not failure["ok"] and not failure.has("draft") and failure["attempts"] == 1)
	assert(failure["validation"]["error"] == "invalid_corridor_length")
	seed(19)
	var expected := randi()
	seed(19)
	var first := DungeonGenerationService.generate(repeated)
	var second := DungeonGenerationService.generate(repeated)
	assert(first["ok"] and second["ok"])
	assert(first["attempts"] == 7 and first["attempts"] == second["attempts"])
	assert(first["failures"].size() == 6 and first["failures"] == second["failures"])
	assert(first["seed"] == "4" and second["seed"] == "4")
	var draft: DungeonGenerationDraft = first["draft"]
	var other: DungeonGenerationDraft = second["draft"]
	assert(draft != other and draft.attempt_index == first["attempts"] - 1)
	assert(draft.map_data.to_dict() == other.map_data.to_dict() and draft.graph.to_dict() == other.graph.to_dict())
	assert(draft.parameters.to_dict() == original and repeated.to_dict() == original)
	assert(draft.create_rng().seed != repeated.create_rng().seed)
	assert(DungeonGenerationValidator.validate(draft)["ok"])
	assert(randi() == expected)
	print("Deterministic retry: success on attempt ", first["attempts"], "; single attempt rejected")


func _fresh() -> DungeonGenerationDraft:
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", 42)["parameters"]
	var result := DungeonGenerationService.generate(parameters)
	assert(result["ok"])
	return result["draft"]


func _expect(draft: DungeonGenerationDraft, error: String) -> void:
	var validation := DungeonGenerationValidator.validate(draft)
	assert(not validation["ok"] and validation["error"] == error, str(validation))
	assert(not validation["message"].is_empty())


func _test_validation() -> void:
	var draft := _fresh()
	var snapshot := draft.map_data.to_dict().duplicate(true)
	assert(DungeonGenerationValidator.validate(draft)["ok"])
	assert(draft.map_data.to_dict() == snapshot)
	draft.map_data.terrain[0][0] = "floor"
	_expect(draft, "invalid_map_geometry")
	draft = _fresh()
	draft.map_data.terrain[0].pop_back()
	_expect(draft, "invalid_map_geometry")
	draft = _fresh()
	draft.graph.transitions.remove_at(0)
	_expect(draft, "invalid_main_route")
	draft = _fresh()
	draft.graph.areas[0].erase("slot")
	_expect(draft, "invalid_area")
	draft = _fresh()
	var path := draft.corridor_paths[0]
	path.remove_at(1)
	draft.corridor_paths[0] = path
	_expect(draft, "invalid_corridor_geometry")
	draft = _fresh()
	var exit := draft.area_centers[draft.graph.exit_id]
	assert(draft.map_data.erase_at(exit.x, exit.y))
	_expect(draft, "invalid_generated_endpoints")
	draft = _fresh()
	assert(draft.map_data.set_exit_target("ent_generated_exit", "missing_map"))
	_expect(draft, "invalid_generated_endpoints")
	draft = _fresh()
	var gate: Vector2i = draft.secret_gates.values()[0]
	var door: Dictionary = draft.map_data.entities_at(gate.x, gate.y)[0]
	assert(draft.map_data.set_door_secret(door["id"], false))
	_expect(draft, "invalid_secret_gate")
	draft = _fresh()
	var found := false
	for entity in draft.map_data.entities:
		if entity["type"] == "door" and not DungeonMap.is_secret_door(entity):
			assert(draft.map_data.set_door_lock(entity["id"], "key_red"))
			found = true
			break
	assert(found)
	_expect(draft, "invalid_generated_door")
	draft = _fresh()
	var unexpected := Vector2i(-1, -1)
	for y in range(1, draft.map_data.height - 1):
		for x in range(1, draft.map_data.width - 1):
			var cell := Vector2i(x, y)
			if draft.map_data.get_terrain(x, y) != "wall":
				continue
			var in_room := false
			for room in draft.area_rooms:
				if room.has_point(cell):
					in_room = true
					break
			if not in_room:
				unexpected = cell
				break
		if unexpected.x >= 0:
			break
	assert(unexpected.x >= 0)
	assert(draft.map_data.set_terrain(unexpected.x, unexpected.y, "floor"))
	_expect(draft, "invalid_map_geometry")

extends SceneTree


func _initialize() -> void:
	_test_drafts()
	_test_independence()
	print("Dungeon generation draft: OK")
	quit()


func _test_drafts() -> void:
	assert(DungeonGenerationService.generate(null)["error"] == "invalid_parameters")
	assert(DungeonGenerationService.generate(DungeonGenerationParameters.new())["error"] == "invalid_parameters")
	for profile_id in DungeonGenerationCatalog.list_ids():
		var profile := DungeonGenerationCatalog.definition(profile_id)
		for size: Vector2i in [Vector2i(profile.minimum_size, profile.minimum_size), Vector2i(24, 36), Vector2i(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)]:
			var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(size, profile_id, "9007199254740993")["parameters"]
			var result := DungeonGenerationService.generate(parameters)
			assert(result["ok"] and result["seed"] == "9007199254740993")
			assert(not result["validation"]["ok"] and result["validation"]["error"] == "geometry_not_built")
			var draft: DungeonGenerationDraft = result["draft"]
			var dungeon := draft.map_data
			assert(dungeon.map_id.is_empty() and dungeon.display_name.is_empty())
			assert(dungeon.width == size.x and dungeon.height == size.y)
			assert(dungeon.entities.is_empty() and dungeon.metadata["theme"] == profile.theme)
			assert(draft.parameters.to_dict() == parameters.to_dict())
			assert(draft.graph != null and draft.graph.validation_error().is_empty())
			assert(dungeon.terrain.size() == size.y)
			for row: Array in dungeon.terrain:
				assert(row.size() == size.x and row.count("wall") == size.x)


func _test_independence() -> void:
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(24, 36), "burrows", -42)["parameters"]
	var original_metadata := parameters.to_dict()
	seed(123)
	var expected := randi()
	seed(123)
	var first_result := DungeonGenerationService.generate(parameters)
	var first: DungeonGenerationDraft = first_result["draft"]
	var second: DungeonGenerationDraft = DungeonGenerationService.generate(parameters)["draft"]
	assert(first != second and first.map_data != second.map_data)
	assert(first.graph != second.graph and first.graph.to_dict() == second.graph.to_dict())
	assert(first.map_data.to_dict() == second.map_data.to_dict())
	assert(first.parameters.create_rng().randi() == second.parameters.create_rng().randi())
	assert(first.map_data.set_terrain(2, 2, "floor"))
	assert(first.map_data.get_terrain(2, 3) == "wall")
	first.map_data.metadata["theme"] = "changed"
	assert(second.map_data.get_terrain(2, 2) == "wall" and second.map_data.entities.is_empty())
	assert(second.map_data.metadata["theme"] == original_metadata["settings"]["theme"])
	assert(parameters.to_dict() == original_metadata)
	assert(randi() == expected)
	assert(first.map_data.place_entity("player_spawn", 2, 2))
	assert(second.map_data.entities.is_empty())
	var reference: WeakRef = weakref(first)
	var map_reference: WeakRef = weakref(first.map_data)
	var graph_reference: WeakRef = weakref(first.graph)
	first = null
	first_result.clear()
	assert(reference.get_ref() == null and map_reference.get_ref() == null and graph_reference.get_ref() == null)
	var random_parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare()["parameters"]
	var random_result := DungeonGenerationService.generate(random_parameters)
	assert(random_result["seed"] == random_parameters.to_dict()["seed"])
	assert(DungeonGenerationService.generate(random_parameters)["seed"] == random_result["seed"])

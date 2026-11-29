extends SceneTree


func _initialize() -> void:
	_test_reproducibility()
	_test_extreme_sizes()
	_test_profile_effects()
	_test_secrets_and_failure()
	_test_validation()
	print("Dungeon generation graph: OK")
	quit()


func _prepare(size: Vector2i, profile_id: String, seed_value: Variant) -> DungeonGenerationParameters:
	return DungeonGenerationParameters.prepare(size, profile_id, seed_value)["parameters"]


func _build(parameters: DungeonGenerationParameters) -> DungeonGenerationGraph:
	var result := DungeonGenerationGraphBuilder.build(parameters)
	assert(result["ok"], str(result.get("error")))
	var graph: DungeonGenerationGraph = result["graph"]
	assert(graph.validation_error().is_empty())
	return graph


func _test_reproducibility() -> void:
	seed(123)
	var expected_global := randi()
	seed(123)
	for profile_id in DungeonGenerationCatalog.list_ids():
		var signatures := {}
		for seed_value in [0, -42, 1, 2, "9007199254740993", "-9223372036854775808", "9223372036854775807", null]:
			var parameters := _prepare(Vector2i(32, 48), profile_id, seed_value)
			var metadata := parameters.to_dict()
			var first := _build(parameters)
			var second := _build(_prepare(Vector2i(32, 48), profile_id, metadata["seed"]))
			assert(first != second and first.to_dict() == second.to_dict())
			signatures[str(first.to_dict())] = true
			assert(parameters.to_dict() == metadata)
			var snapshot := first.to_dict()
			snapshot["areas"][0]["kind"] = "secret"
			assert(first.areas[0]["kind"] != "secret")
		assert(signatures.size() >= 4)
	assert(randi() == expected_global)


func _test_extreme_sizes() -> void:
	for profile_id in DungeonGenerationCatalog.list_ids():
		var minimum := DungeonGenerationCatalog.definition(profile_id).minimum_size
		for size: Vector2i in [Vector2i(minimum, minimum), Vector2i(minimum, DungeonMap.MAX_SIZE), Vector2i(DungeonMap.MAX_SIZE, minimum), Vector2i(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)]:
			for seed_value in [0, 7, -1]:
				var graph := _build(_prepare(size, profile_id, seed_value))
				assert(graph.areas.size() <= graph.grid_size.x * graph.grid_size.y)
				assert(graph.main_route.size() == graph.grid_size.x + graph.grid_size.y - 1)
				assert(graph.entrance_id != graph.exit_id)


func _test_profile_effects() -> void:
	var cycles := {}
	var dead_ends := {}
	for profile_id in DungeonGenerationCatalog.list_ids():
		cycles[profile_id] = 0
		dead_ends[profile_id] = 0
		for seed_value in range(64):
			var graph := _build(_prepare(Vector2i(32, 32), profile_id, seed_value))
			cycles[profile_id] += graph.transitions.size() - graph.areas.size() + 1
			var degrees := PackedInt32Array()
			degrees.resize(graph.areas.size())
			for transition in graph.transitions:
				degrees[transition["from"]] += 1
				degrees[transition["to"]] += 1
			for area in graph.areas:
				if not area["required"] and degrees[area["id"]] == 1:
					dead_ends[profile_id] += 1
	assert(cycles["interweaving"] > cycles["catacombs"] and cycles["interweaving"] > cycles["burrows"])
	assert(dead_ends["burrows"] > dead_ends["catacombs"])
	print("Graph cycles (64 seeds): ", cycles, "; optional dead ends: ", dead_ends)


func _test_secrets_and_failure() -> void:
	assert(DungeonGenerationGraphBuilder.build(null)["error"] == "invalid_parameters")
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var old_count := profile.secret_area_count
	profile.secret_area_count = 2
	var parameters := _prepare(Vector2i(32, 32), "catacombs", 42)
	var impossible := _prepare(Vector2i(12, 12), "catacombs", 42)
	profile.secret_area_count = old_count
	var result := DungeonGenerationService.generate(parameters)
	assert(result["ok"] and not result["validation"]["ok"])
	var draft: DungeonGenerationDraft = result["draft"]
	var graph := draft.graph
	assert(graph.validation_error().is_empty())
	var secrets := 0
	for area in graph.areas:
		if area["kind"] == "secret":
			secrets += 1
			assert(not area["required"] and not graph.main_route.has(area["id"]))
			var links := 0
			for transition in graph.transitions:
				if transition["from"] == area["id"] or transition["to"] == area["id"]:
					links += 1
					assert(transition["kind"] == "secret")
			assert(links == 1)
	assert(secrets == 2)
	var failure := DungeonGenerationService.generate(impossible)
	assert(not failure["ok"] and failure["error"] == "insufficient_graph_capacity")
	assert(not failure.has("draft") and failure["seed"] == "42" and not failure["validation"]["ok"])
	assert(profile.secret_area_count == old_count)
	var second: DungeonGenerationDraft = DungeonGenerationService.generate(parameters)["draft"]
	assert(second.graph != graph and second.graph.to_dict() == graph.to_dict())
	graph.areas[0]["kind"] = "secret"
	assert(second.graph.areas[0]["kind"] != "secret")


func _test_validation() -> void:
	var parameters := _prepare(Vector2i(32, 32), "catacombs", 42)
	var graph := _build(parameters)
	graph.transitions.remove_at(0)
	assert(graph.validation_error() == "invalid_main_route")
	graph = _build(parameters)
	graph.transitions.append(graph.transitions[0].duplicate())
	assert(graph.validation_error() == "invalid_transition")
	graph = _build(parameters)
	graph.areas[0]["kind"] = "secret"
	assert(graph.validation_error() == "invalid_area_kind")
	graph = _build(parameters)
	graph.areas[0]["slot"] = Vector2i(-1, 0)
	assert(graph.validation_error() == "invalid_area")

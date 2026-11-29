extends SceneTree

const SEED_BASE := 9007199254740993
const DIMENSIONS := [Vector2i(12, 12), Vector2i(32, 32), Vector2i(64, 64), Vector2i(128, 128), Vector2i(256, 256), Vector2i(12, 256), Vector2i(256, 12)]
const SAMPLE_COUNTS := [12, 64, 16, 8, 3, 3, 3]
const STEPS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


func _initialize() -> void:
	var total := 0
	var accepted := 0
	var refused := 0
	for profile_id in DungeonGenerationCatalog.list_ids():
		var profile := DungeonGenerationCatalog.definition(profile_id)
		var resource_hash := FileAccess.get_sha256(profile.resource_path)
		var initial_settings := profile.settings_for(profile.default_size)
		for index in range(DIMENSIONS.size()):
			var size: Vector2i = DIMENSIONS[index]
			var times: Array[float] = []
			var max_attempts := 0
			var retained_delta := 0
			var successes := 0
			for sample in range(SAMPLE_COUNTS[index]):
				var value := SEED_BASE + sample * 7919
				if sample % 2 == 0:
					value = -value
				var prepared := DungeonGenerationParameters.prepare(size, profile_id, str(value))
				assert(prepared["ok"])
				var parameters: DungeonGenerationParameters = prepared["parameters"]
				var before := OS.get_static_memory_usage()
				var start := Time.get_ticks_usec()
				var result := DungeonGenerationService.generate(parameters)
				times.append((Time.get_ticks_usec() - start) / 1000.0)
				retained_delta = maxi(retained_delta, OS.get_static_memory_usage() - before)
				assert(result["attempts"] >= 1 and result["attempts"] <= profile.max_attempts)
				assert(result["seed"] == str(value))
				max_attempts = maxi(max_attempts, result["attempts"])
				total += 1
				if not result["ok"]:
					assert(not result.has("draft") and result["attempts"] == profile.max_attempts)
					assert(not result["message"].is_empty() and result["failures"].size() == result["attempts"])
					assert(result == DungeonGenerationService.generate(parameters))
					refused += 1
					continue
				accepted += 1
				successes += 1
				var draft: DungeonGenerationDraft = result["draft"]
				_check_cells(draft)
				if sample == 0 or result["attempts"] > 1:
					_check_round_trip(draft, result)
			assert(successes > 0, "No valid maps for %s %s" % [profile_id, size])
			times.sort()
			print("BENCH ", JSON.stringify({"profile": profile_id, "width": size.x, "height": size.y, "samples": times.size(), "successes": successes, "median_ms": (times[(times.size() - 1) >> 1] + times[times.size() >> 1]) / 2.0, "max_ms": times.back(), "max_attempts": max_attempts, "retained_bytes": retained_delta}))
		assert(profile.settings_for(profile.default_size) == initial_settings)
		assert(FileAccess.get_sha256(profile.resource_path) == resource_hash)
	print("Dungeon generation acceptance: OK (", total, " cases, ", accepted, " valid, ", refused, " refused); Godot static peak bytes: ", OS.get_static_memory_peak_usage())
	quit()


func _check_cells(draft: DungeonGenerationDraft) -> void:
	var dungeon := draft.map_data
	var graph := draft.graph
	var start := dungeon.find_entity_position("player_spawn")
	var finish := dungeon.find_entity_position("stairs_down")
	assert(start != finish and start == draft.area_centers[graph.entrance_id] and finish == draft.area_centers[graph.exit_id])
	var blocked := {}
	for entity in dungeon.entities:
		if entity["type"] == "door":
			assert(LockCatalog.required_key(entity) == LockCatalog.UNLOCKED)
			if DungeonMap.is_secret_door(entity):
				blocked[Vector2i(entity["x"], entity["y"])] = true
	var reached := _flood(dungeon, start, blocked, finish)
	assert(reached.has(finish))
	var open_reached := _flood(dungeon, start, {}, finish)
	for area in graph.areas:
		var cell := draft.area_centers[area["id"]]
		assert(reached.has(cell) != (area["kind"] == "secret"))
		assert(open_reached.has(cell))
	for x in range(dungeon.width):
		assert(dungeon.get_terrain(x, 0) == "wall" and dungeon.get_terrain(x, dungeon.height - 1) == "wall")
	for y in range(dungeon.height):
		assert(dungeon.get_terrain(0, y) == "wall" and dungeon.get_terrain(dungeon.width - 1, y) == "wall")


func _flood(dungeon: DungeonMap, start: Vector2i, blocked: Dictionary, finish: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		if cell == finish:
			continue
		for step in STEPS:
			var next: Vector2i = cell + step
			if next.x < 0 or next.y < 0 or next.x >= dungeon.width or next.y >= dungeon.height:
				continue
			if not seen.has(next) and not blocked.has(next) and dungeon.get_terrain(next.x, next.y) == "floor":
				seen[next] = true
				queue.append(next)
	return seen


func _check_round_trip(draft: DungeonGenerationDraft, original: Dictionary) -> void:
	var metadata := draft.parameters.to_dict()
	var raw := draft.map_data.to_dict().duplicate(true)
	raw["id"] = "map_acceptance"
	raw["name"] = "Проверка генерации"
	raw["metadata"][DungeonGenerationParameters.METADATA_KEY] = metadata
	var loaded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(raw)))
	assert(loaded != null and loaded.terrain == draft.map_data.terrain and loaded.entities == draft.map_data.entities)
	var restored := DungeonGenerationParameters.restore(loaded.metadata[DungeonGenerationParameters.METADATA_KEY])
	assert(restored["ok"])
	var repeated := DungeonGenerationService.generate(restored["parameters"])
	assert(repeated["ok"] and repeated["attempts"] == original["attempts"] and repeated["failures"] == original["failures"])
	var other: DungeonGenerationDraft = repeated["draft"]
	assert(other != draft and other.map_data.to_dict() == draft.map_data.to_dict() and other.graph.to_dict() == draft.graph.to_dict())

extends SceneTree


func _initialize() -> void:
	var count := 0
	for profile_id in DungeonGenerationCatalog.list_ids():
		for size: Vector2i in [Vector2i(12, 12), Vector2i(32, 32), Vector2i(24, 43), Vector2i(12, 256), Vector2i(256, 12), Vector2i(256, 256)]:
			var seeds := 64 if size == Vector2i(32, 32) else 3
			for seed_value in range(seeds):
				var draft := _generate(size, profile_id, seed_value)
				_check_geometry(draft)
				count += 1
		var first := _generate(Vector2i(32, 32), profile_id, -42)
		var second := _generate(Vector2i(32, 32), profile_id, -42)
		assert(first.map_data.to_dict() == second.map_data.to_dict())
		assert(first.area_centers == second.area_centers)
		assert(first.map_data.terrain != _generate(Vector2i(32, 32), profile_id, 9).map_data.terrain)
		_check_game(first)
	_check_secrets()
	_check_entity_ids()
	print("Dungeon generation geometry: OK (", count, " maps, three actual game routes)")
	quit()


func _generate(size: Vector2i, profile_id: String, seed_value: int) -> DungeonGenerationDraft:
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(size, profile_id, seed_value)["parameters"]
	var result := DungeonGenerationService.generate(parameters)
	assert(result["ok"] and result["validation"]["ok"], str(result))
	return result["draft"]


func _check_geometry(draft: DungeonGenerationDraft) -> void:
	var dungeon := draft.map_data
	var graph := draft.graph
	assert(dungeon.map_id.is_empty() and dungeon.display_name.is_empty())
	assert(dungeon.entities.size() >= 2)
	assert(dungeon.find_entity_position("player_spawn") == draft.area_centers[graph.entrance_id])
	assert(dungeon.find_entity_position("stairs_down") == draft.area_centers[graph.exit_id])
	for entity in dungeon.entities:
		assert(dungeon.get_terrain(entity["x"], entity["y"]) == "floor")
		if entity["type"] == "door":
			assert(LockCatalog.required_key(entity) == LockCatalog.UNLOCKED)
			assert(dungeon.narrow_passage_axis(Vector2i(entity["x"], entity["y"])) != Vector2i.ZERO)
		if entity["type"] == "stairs_down":
			assert(DungeonMap.exit_target_id(entity).is_empty())
	for x in range(dungeon.width):
		assert(dungeon.get_terrain(x, 0) == "wall" and dungeon.get_terrain(x, dungeon.height - 1) == "wall")
	for y in range(dungeon.height):
		assert(dungeon.get_terrain(0, y) == "wall" and dungeon.get_terrain(dungeon.width - 1, y) == "wall")
	var reach := DungeonReachability.analyze(dungeon)
	assert(reach["complete"] and reach["has_spawn"])
	assert(DungeonDiagnostics.analyze(dungeon, reach).is_empty())
	for area in graph.areas:
		var center := draft.area_centers[int(area["id"])]
		assert(dungeon.get_terrain(center.x, center.y) == "floor")
		assert(reach["reachable"].has(center) != (area["kind"] == "secret"))
	if draft.secret_gates.is_empty():
		var floors := 0
		for row: Array in dungeon.terrain:
			floors += row.count("floor")
		assert(reach["reachable"].size() == floors)
	_check_crossings(draft)


func _check_crossings(draft: DungeonGenerationDraft) -> void:
	var dungeon := draft.map_data
	var graph := draft.graph
	var gap: int = draft.parameters.to_dict()["settings"]["corridor_min_length"]
	for axis in range(2):
		var length := dungeon.width if axis == 0 else dungeon.height
		var cross_length := dungeon.height if axis == 0 else dungeon.width
		var count := graph.grid_size[axis]
		var available := length - 2 - (count - 1) * gap
		var boundary := 1
		for index in range(count - 1):
			@warning_ignore("integer_division")
			boundary += available / count + (1 if index < available % count else 0)
			var expected := {}
			for edge_index in range(graph.transitions.size()):
				var edge := graph.transitions[edge_index]
				var a: Vector2i = graph.areas[edge["from"]]["slot"]
				var b: Vector2i = graph.areas[edge["to"]]["slot"]
				if a[axis] == b[axis] or mini(a[axis], b[axis]) != index:
					continue
				for point in draft.corridor_paths[edge_index]:
					var cell := Vector2i(point)
					if cell[axis] >= boundary and cell[axis] < boundary + gap:
						expected[cell] = true
			for longitudinal in range(boundary, boundary + gap):
				for cross in range(cross_length):
					var cell := Vector2i(longitudinal, cross) if axis == 0 else Vector2i(cross, longitudinal)
					assert((dungeon.get_terrain(cell.x, cell.y) == "floor") == expected.has(cell))
			boundary += gap


func _check_game(draft: DungeonGenerationDraft) -> void:
	var data := draft.map_data.to_dict().duplicate(true)
	data["id"] = "generated_geometry_test"
	data["name"] = "Проверка геометрии"
	var dungeon := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data)))
	assert(dungeon != null and dungeon.terrain == draft.map_data.terrain)
	var session := GameSession.start_for(dungeon)
	var route := draft.graph.main_route
	for index in range(1, route.size()):
		var edge_index := index - 1
		assert(draft.graph.transitions[edge_index]["from"] == route[index - 1])
		assert(draft.graph.transitions[edge_index]["to"] == route[index])
		var path := draft.corridor_paths[edge_index]
		assert(session.player_pos == Vector2i(path[0]))
		for point_index in range(1, path.size()):
			var direction := Vector2i(path[point_index]) - session.player_pos
			assert(session.move_by(direction.x, direction.y))
	assert(session.is_completed)
	assert(session.current_exit()["type"] == "stairs_down")
	assert(DungeonMap.exit_target_id(session.current_exit()).is_empty())


func _check_secrets() -> void:
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var old_count := profile.secret_area_count
	profile.secret_area_count = 2
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", 42)["parameters"]
	profile.secret_area_count = old_count
	var result := DungeonGenerationService.generate(parameters)
	assert(result["ok"])
	var draft: DungeonGenerationDraft = result["draft"]
	_check_geometry(draft)
	assert(draft.secret_gates.size() == 2)
	for area_id in draft.secret_gates:
		var gate: Vector2i = draft.secret_gates[area_id]
		assert(draft.map_data.get_terrain(gate.x, gate.y) == "floor")
		var door: Dictionary = draft.map_data.entities_at(gate.x, gate.y)[0]
		assert(DungeonMap.is_secret_door(door))
		var reach := DungeonReachability.analyze(draft.map_data)
		assert(not reach["reachable"].has(draft.area_centers[area_id]))
		assert(reach["possible"].has(draft.area_centers[area_id]))


func _check_entity_ids() -> void:
	var dungeon := DungeonMap.create_blank(6, 6)
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "fixed"))
	assert(not dungeon.place_entity("player_spawn", 2, 2, {}, "fixed"))
	assert(not dungeon.place_entity("stairs_down", 3, 3, {}, "fixed"))
	assert(dungeon.find_entity_position("player_spawn") == Vector2i(1, 1))
	assert(dungeon.entities.size() == 1)

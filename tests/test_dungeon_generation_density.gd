extends SceneTree

const STEPS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const SIZES := [Vector2i(12, 12), Vector2i(32, 32), Vector2i(35, 35), Vector2i(64, 64), Vector2i(128, 128), Vector2i(256, 256), Vector2i(12, 256), Vector2i(256, 12)]


func _initialize() -> void:
	for profile_id in DungeonGenerationCatalog.list_ids():
		for size: Vector2i in SIZES:
			var sum_normal := 0.0
			var sum_dense := 0.0
			var minimum := 1.0
			var rooms := 0
			var normal_distance := 0
			var dense_distance := 0
			var count := 32 if size.x <= 64 and size.y <= 64 else 3
			for seed_value in range(count):
				var normal := _generate(size, profile_id, seed_value, false)
				var dense := _generate(size, profile_id, seed_value, true)
				assert(normal.graph.to_dict() == dense.graph.to_dict())
				assert(normal.map_data.entities == dense.map_data.entities)
				var normal_count := _floor_count(normal.map_data)
				var dense_count := _floor_count(dense.map_data)
				assert(dense_count == normal_count + dense.density_cells.size())
				assert(dense_count >= normal_count)
				for cell in dense.density_cells:
					assert(normal.map_data.get_terrain(cell.x, cell.y) == "wall")
				var room_cycles := 0
				for room: Rect2i in dense.density_rooms.values():
					room_cycles += (room.size.x - 1) * (room.size.y - 1)
				rooms += dense.density_rooms.size()
				assert(_cycle_rank(dense.map_data) - _cycle_rank(normal.map_data) == room_cycles)
				_check_reachability(dense)
				if size.x <= 64 and size.y <= 64:
					normal_distance += _max_wall_distance(normal.map_data)
					dense_distance += _max_wall_distance(dense.map_data)
				var fraction := float(dense_count) / (size.x * size.y)
				minimum = minf(minimum, fraction)
				sum_normal += float(normal_count) / (size.x * size.y)
				sum_dense += fraction
				if seed_value == 0:
					var restored := DungeonGenerationParameters.restore(JSON.parse_string(JSON.stringify(dense.parameters.to_dict(), "", true, true)))
					assert(restored["ok"], str(restored))
					var repeated := DungeonGenerationService.generate(restored["parameters"])
					assert(repeated["ok"] and repeated["draft"].map_data.to_dict() == dense.map_data.to_dict())
					assert(repeated["draft"].density_cells == dense.density_cells)
			if mini(size.x, size.y) >= 32:
				assert(minimum >= 0.45, "%s %s density %s" % [profile_id, size, minimum])
				assert(sum_dense > sum_normal)
			if size.x <= 64 and size.y <= 64:
				assert(dense_distance <= normal_distance)
			print(profile_id, " ", size, " normal=", sum_normal / count, " dense=", sum_dense / count, " min=", minimum, " rooms=", rooms, " wall distance=", float(normal_distance) / count, " -> ", float(dense_distance) / count)
	_test_metadata_and_validation()
	print("Dungeon generation density: OK")
	quit()


func _generate(size: Vector2i, profile_id: String, seed_value: int, dense: bool) -> DungeonGenerationDraft:
	var prepared := DungeonGenerationParameters.prepare(size, profile_id, seed_value, dense)
	assert(prepared["ok"], str(prepared))
	var result := DungeonGenerationService.generate(prepared["parameters"])
	assert(result["ok"], str(result))
	return result["draft"]


func _floor_count(dungeon: DungeonMap) -> int:
	var count := 0
	for row in dungeon.terrain:
		count += row.count("floor")
	return count


func _cycle_rank(dungeon: DungeonMap) -> int:
	var edges := 0
	var vertices := 0
	for y in range(1, dungeon.height - 1):
		for x in range(1, dungeon.width - 1):
			if dungeon.terrain[y][x] != "floor":
				continue
			vertices += 1
			if dungeon.terrain[y][x + 1] == "floor":
				edges += 1
			if dungeon.terrain[y + 1][x] == "floor":
				edges += 1
	return edges - vertices + 1


func _check_reachability(draft: DungeonGenerationDraft) -> void:
	var dungeon := draft.map_data
	var start := dungeon.find_entity_position("player_spawn")
	var finish := dungeon.find_entity_position("stairs_down")
	var blocked := {}
	for gate in draft.secret_gates.values():
		blocked[gate] = true
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		if cell == finish:
			continue
		for step: Vector2i in STEPS:
			var next := cell + step
			if not seen.has(next) and not blocked.has(next) and dungeon.get_terrain(next.x, next.y) == "floor":
				seen[next] = true
				queue.append(next)
	assert(seen.has(finish))
	for cell in draft.density_cells:
		assert(seen.has(cell))
	for area in draft.graph.areas:
		assert(seen.has(draft.area_centers[area["id"]]) != (area["kind"] == "secret"))


func _max_wall_distance(dungeon: DungeonMap) -> int:
	var distances := {}
	var queue: Array[Vector2i] = []
	for y in range(dungeon.height):
		for x in range(dungeon.width):
			if dungeon.terrain[y][x] == "floor":
				var cell := Vector2i(x, y)
				distances[cell] = 0
				queue.append(cell)
	var index := 0
	var maximum := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		for step: Vector2i in STEPS:
			var next := cell + step
			if dungeon.contains(next.x, next.y) and not distances.has(next):
				distances[next] = int(distances[cell]) + 1
				maximum = maxi(maximum, distances[next])
				queue.append(next)
	return maximum


func _test_metadata_and_validation() -> void:
	var normal := _generate(Vector2i(32, 32), "catacombs", 42, false)
	assert(not normal.parameters.to_dict().has("density"))
	var old := DungeonGenerationParameters.restore(normal.parameters.to_dict())
	assert(old["ok"] and DungeonGenerationService.generate(old["parameters"])["draft"].map_data.to_dict() == normal.map_data.to_dict())
	var dense := _generate(Vector2i(32, 32), "catacombs", 42, true)
	assert(not dense.density_cells.is_empty())
	var metadata := dense.parameters.to_dict()
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var target := profile.dense_floor_target
	profile.dense_floor_target = 0.6
	var restored := DungeonGenerationParameters.restore(metadata)
	profile.dense_floor_target = target
	assert(restored["ok"] and DungeonGenerationService.generate(restored["parameters"])["draft"].map_data.to_dict() == dense.map_data.to_dict())
	var invalid := metadata.duplicate(true)
	invalid["density"]["version"] += 1
	assert(not DungeonGenerationParameters.restore(invalid)["ok"])
	invalid = metadata.duplicate(true)
	invalid["density"]["floor_target"] = 1.5
	assert(not DungeonGenerationParameters.restore(invalid)["ok"])
	var cell: Vector2i = dense.density_cells.back()
	dense.map_data.terrain[cell.y][cell.x] = "wall"
	assert(not DungeonGenerationValidator.validate(dense)["ok"])
	dense.map_data.terrain[cell.y][cell.x] = "floor"
	assert(DungeonGenerationValidator.validate(dense)["ok"])
	dense.density_cells.append(dense.density_cells[0])
	assert(not DungeonGenerationValidator.validate(dense)["ok"])

class_name DungeonGenerationValidator
extends RefCounted


static func failure(error: String) -> Dictionary:
	var message: String
	match error:
		"cancelled": message = "Генерация отменена."
		"invalid_parameters": message = "Недопустимые параметры генерации."
		"insufficient_graph_capacity", "insufficient_geometry_space": message = "Недостаточно места для размещения областей и проходов."
		"insufficient_secret_slots", "invalid_secret_area", "invalid_secret_gate": message = "Не удалось разместить доступные секретные области."
		"invalid_corridor_length": message = "Длина коридора не соответствует профилю."
		"invalid_main_route", "disconnected_area", "invalid_geometry_connectivity": message = "Не удалось построить связный маршрут без обязательных секретов."
		"invalid_generated_endpoints": message = "Недопустимые вход или выход лабиринта."
		"invalid_generated_door": message = "Дверь не соответствует геометрии прохода или требует ключа."
		"invalid_cycle_geometry", "invalid_corridor_geometry": message = "Переходы не соответствуют графу областей."
		"invalid_map_geometry": message = "Недопустимые размеры, границы или клетки карты."
		"invalid_generated_entity": message = "Недопустимый объект или назначение перехода."
		"invalid_map_diagnostics": message = "Карта не прошла диагностику."
		"incomplete_reachability": message = "Не удалось полностью проверить проходимость карты."
		_: message = "Некорректный граф или геометрия лабиринта."
	return {"ok": false, "error": error, "message": message}


static func validate(draft: DungeonGenerationDraft) -> Dictionary:
	if draft == null or draft.parameters == null or draft.map_data == null or draft.graph == null:
		return failure("invalid_parameters")
	var graph := draft.graph
	var graph_error := graph.validation_error()
	if not graph_error.is_empty():
		return failure(graph_error)
	var dungeon := draft.map_data
	var metadata := draft.parameters.to_dict()
	if metadata.is_empty():
		return failure("invalid_parameters")
	var settings: Dictionary = metadata["settings"]
	var size := Vector2i(dungeon.width, dungeon.height)
	if size != Vector2i(metadata["width"], metadata["height"]) or not dungeon.map_id.is_empty() or not dungeon.display_name.is_empty() or dungeon.metadata.get("theme") != settings["theme"]:
		return failure("invalid_map_geometry")
	if dungeon.terrain.size() != size.y or size.x < 3 or size.y < 3 or size.x > DungeonMap.MAX_SIZE or size.y > DungeonMap.MAX_SIZE:
		return failure("invalid_map_geometry")
	for y in range(size.y):
		var row: Variant = dungeon.terrain[y]
		if not row is Array or row.size() != size.x:
			return failure("invalid_map_geometry")
		for x in range(size.x):
			if row[x] not in ["wall", "floor"] or ((x == 0 or y == 0 or x == size.x - 1 or y == size.y - 1) and row[x] != "wall"):
				return failure("invalid_map_geometry")
	var geometry := _validate_geometry(draft, settings)
	if not geometry["ok"]:
		return geometry
	var entities := _validate_entities(draft, geometry["corridor_cells"])
	if not entities["ok"]:
		return entities
	var reach := DungeonReachability.analyze(dungeon)
	var issues := DungeonDiagnostics.analyze(dungeon, reach)
	if not reach["complete"] or not reach["has_spawn"]:
		return failure("incomplete_reachability")
	var reachable: Dictionary = reach["reachable"]
	var possible: Dictionary = reach["possible"]
	for area in graph.areas:
		var id: int = area["id"]
		var secret: bool = area["kind"] == "secret"
		var room := draft.area_rooms[id]
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				if dungeon.get_terrain(x, y) == "floor" and (reachable.has(Vector2i(x, y)) == secret):
					return failure("invalid_geometry_connectivity")
	for index in range(graph.transitions.size()):
		if graph.transitions[index]["kind"] == "secret":
			continue
		for point in draft.corridor_paths[index]:
			if not reachable.has(Vector2i(point)):
				return failure("invalid_geometry_connectivity")
	if possible.size() != geometry["floor_count"]:
		return failure("invalid_geometry_connectivity")
	if not issues.is_empty():
		var result := failure("invalid_map_diagnostics")
		result["issues"] = issues
		return result
	return {"ok": true, "issues": issues}


static func validate_skeleton(dungeon: DungeonMap, cancellation: GenerationCancellation = null) -> Dictionary:
	if dungeon == null or dungeon.width < 3 or dungeon.height < 3 or dungeon.width > DungeonMap.MAX_SIZE or dungeon.height > DungeonMap.MAX_SIZE or dungeon.terrain.size() != dungeon.height:
		return failure("invalid_map_geometry")
	var floor_count := 0
	for y in range(dungeon.height):
		if GenerationCancellation.requested(cancellation):
			return failure("cancelled")
		var row: Variant = dungeon.terrain[y]
		if not row is Array or row.size() != dungeon.width:
			return failure("invalid_map_geometry")
		for x in range(dungeon.width):
			if row[x] not in ["wall", "floor"] or ((x == 0 or y == 0 or x == dungeon.width - 1 or y == dungeon.height - 1) and row[x] != "wall"):
				return failure("invalid_map_geometry")
			if row[x] == "floor":
				floor_count += 1
	var spawn := Vector2i(-1, -1)
	var exit := Vector2i(-1, -1)
	var ids := {}
	var occupied := {}
	for entity in dungeon.entities:
		if not entity is Dictionary or not entity.get("id") is String or entity.id.is_empty() or ids.has(entity.id) or not DungeonGenerationParameters._is_integer(entity.get("x")) or not DungeonGenerationParameters._is_integer(entity.get("y")) or not entity.get("properties") is Dictionary:
			return failure("invalid_generated_entity")
		var cell := Vector2i(int(entity.x), int(entity.y))
		if not dungeon.contains(cell.x, cell.y) or dungeon.get_terrain(cell.x, cell.y) != "floor" or occupied.has(cell):
			return failure("invalid_generated_entity")
		ids[entity.id] = true
		occupied[cell] = true
		match entity.get("type"):
			"player_spawn":
				if spawn.x >= 0:
					return failure("invalid_generated_endpoints")
				spawn = cell
			"stairs_down":
				if exit.x >= 0 or not DungeonMap.exit_target_id(entity).is_empty() or DungeonMap.chest_is_random(entity) or not DungeonMap.chest_contents(entity).is_empty():
					return failure("invalid_generated_endpoints")
				exit = cell
			"door":
				if dungeon.narrow_passage_axis(cell) == Vector2i.ZERO or LockCatalog.required_key(entity) != LockCatalog.UNLOCKED or not DungeonMap.door_trap_id(entity).is_empty():
					return failure("invalid_generated_door")
			_:
				return failure("invalid_generated_entity")
	if spawn.x < 0 or exit.x < 0:
		return failure("invalid_generated_endpoints")
	if dungeon.random_population_configuration().enabled or dungeon.random_treasure_configuration().enabled or dungeon.random_trap_configuration().enabled:
		return failure("invalid_generated_entity")
	var reach := DungeonReachability.analyze_from(dungeon, spawn, Vector2i(-1, -1), {}, false, cancellation)
	if GenerationCancellation.requested(cancellation):
		return failure("cancelled")
	if not reach.complete or not reach.has_spawn:
		return failure("incomplete_reachability")
	if not reach.reachable.has(exit) or reach.possible.size() != floor_count:
		return failure("invalid_geometry_connectivity")
	return {"ok": true}


static func _validate_geometry(draft: DungeonGenerationDraft, settings: Dictionary) -> Dictionary:
	var graph := draft.graph
	var dungeon := draft.map_data
	var count := graph.areas.size()
	if draft.area_centers.size() != count or draft.area_rooms.size() != count or draft.corridor_paths.size() != graph.transitions.size():
		return failure("invalid_map_geometry")
	var gap: int = settings["corridor_min_length"]
	var columns := DungeonGenerationGeometryBuilder._slots(dungeon.width, graph.grid_size.x, gap, settings["room_min_size"])
	var rows := DungeonGenerationGeometryBuilder._slots(dungeon.height, graph.grid_size.y, gap, settings["room_min_size"])
	if columns.is_empty() or rows.is_empty():
		return failure("invalid_map_geometry")
	var allowed := {}
	var bounds: Array[Rect2i] = []
	var secrets := {}
	for id in range(count):
		var slot: Vector2i = graph.areas[id]["slot"]
		var column := columns[slot.x]
		var row := rows[slot.y]
		var area_bounds := Rect2i(column.x, row.x, column.y, row.y)
		bounds.append(area_bounds)
		var room := draft.area_rooms[id]
		var center := draft.area_centers[id]
		if room.size.x < 1 or room.size.y < 1 or not area_bounds.encloses(room) or not room.has_point(center) or dungeon.get_terrain(center.x, center.y) != "floor":
			return failure("invalid_map_geometry")
		if graph.areas[id]["kind"] == "secret":
			secrets[id] = true
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				allowed[Vector2i(x, y)] = true
	if secrets.size() != int(settings["secret_area_count"]) or draft.secret_gates.size() != secrets.size():
		return failure("invalid_secret_gate")
	var crossings := {}
	var corridor_cells := {}
	for index in range(graph.transitions.size()):
		var edge := graph.transitions[index]
		var a: int = edge["from"]
		var b: int = edge["to"]
		var path := draft.corridor_paths[index]
		if path.size() < 2 or Vector2i(path[0]) != draft.area_centers[a] or Vector2i(path[-1]) != draft.area_centers[b]:
			return failure("invalid_corridor_geometry")
		var span := bounds[a].merge(bounds[b])
		var visited := {}
		var crossing := false
		var length := 0
		var secret_id := a if secrets.has(a) else (b if secrets.has(b) else -1)
		var gate_found := false
		for point_index in range(path.size()):
			var cell := Vector2i(path[point_index])
			if Vector2(cell) != path[point_index] or visited.has(cell) or not span.has_point(cell) or dungeon.get_terrain(cell.x, cell.y) != "floor":
				return failure("invalid_corridor_geometry")
			if point_index > 0:
				var step := cell - Vector2i(path[point_index - 1])
				if absi(step.x) + absi(step.y) != 1:
					return failure("invalid_corridor_geometry")
			visited[cell] = true
			allowed[cell] = true
			if not draft.area_rooms[a].has_point(cell) and not draft.area_rooms[b].has_point(cell):
				length += 1
				corridor_cells[cell] = true
			if not bounds[a].has_point(cell) and not bounds[b].has_point(cell):
				if crossings.has(cell):
					return failure("invalid_corridor_geometry")
				crossings[cell] = true
				crossing = true
				if secret_id >= 0 and draft.secret_gates.get(secret_id) == cell:
					gate_found = true
		if not crossing or length < gap or length > int(settings["corridor_max_length"]):
			return failure("invalid_corridor_geometry")
		if secret_id >= 0 and (not gate_found or a == graph.exit_id or b == graph.exit_id):
			return failure("invalid_secret_gate")
	var density := _validate_density(draft, allowed)
	if not density["ok"]:
		return density
	var floor_count := 0
	for y in range(dungeon.height):
		for x in range(dungeon.width):
			if dungeon.terrain[y][x] == "floor":
				floor_count += 1
				if not allowed.has(Vector2i(x, y)):
					return failure("invalid_map_geometry")
	return {"ok": true, "floor_count": floor_count, "corridor_cells": corridor_cells}


static func _validate_density(draft: DungeonGenerationDraft, allowed: Dictionary) -> Dictionary:
	if not draft.parameters.to_dict().has("density"):
		return {"ok": true} if draft.density_cells.is_empty() and draft.density_rooms.is_empty() else failure("invalid_map_geometry")
	var dungeon := draft.map_data
	var interior := Rect2i(1, 1, dungeon.width - 2, dungeon.height - 2)
	var added := {}
	for cell in draft.density_cells:
		if added.has(cell) or not interior.has_point(cell) or dungeon.get_terrain(cell.x, cell.y) != "floor":
			return failure("invalid_map_geometry")
		added[cell] = true
	var floors := {}
	for cell: Vector2i in allowed:
		if not added.has(cell) and dungeon.get_terrain(cell.x, cell.y) == "floor":
			floors[cell] = true
	var protected := DungeonGenerationDensityBuilder.protected_cells(draft, floors)
	var index := 0
	var rooms_seen := 0
	while index < draft.density_cells.size():
		if draft.density_rooms.has(index):
			var room: Variant = draft.density_rooms[index]
			if not room is Rect2i or not DungeonGenerationDensityBuilder.can_carve_room(room, interior, floors, protected):
				return failure("invalid_corridor_geometry")
			rooms_seen += 1
			for y in range(room.position.y, room.end.y):
				for x in range(room.position.x, room.end.x):
					var point := Vector2i(x, y)
					if index >= draft.density_cells.size() or draft.density_cells[index] != point:
						return failure("invalid_corridor_geometry")
					floors[point] = true
					allowed[point] = true
					index += 1
		else:
			var cell := draft.density_cells[index]
			if not DungeonGenerationDensityBuilder.can_carve(cell, interior, floors, protected):
				return failure("invalid_corridor_geometry")
			floors[cell] = true
			allowed[cell] = true
			index += 1
	if rooms_seen != draft.density_rooms.size():
		return failure("invalid_corridor_geometry")
	return {"ok": true}


static func _validate_entities(draft: DungeonGenerationDraft, corridor_cells: Dictionary) -> Dictionary:
	var dungeon := draft.map_data
	var graph := draft.graph
	var ids := {}
	var occupied := {}
	var expected_gates := {}
	for gate in draft.secret_gates.values():
		expected_gates[gate] = true
	var spawn_count := 0
	var exit_count := 0
	for entity in dungeon.entities:
		if not entity is Dictionary or not entity.has_all(["id", "type", "x", "y", "properties"]) or not entity["id"] is String or not entity["x"] is int or not entity["y"] is int or not entity["properties"] is Dictionary:
			return failure("invalid_generated_entity")
		var id := str(entity["id"])
		var cell := Vector2i(entity["x"], entity["y"])
		if id.is_empty() or ids.has(id) or occupied.has(cell) or dungeon.get_terrain(cell.x, cell.y) != "floor":
			return failure("invalid_generated_entity")
		ids[id] = true
		occupied[cell] = true
		match entity["type"]:
			"player_spawn":
				spawn_count += 1
				if cell != draft.area_centers[graph.entrance_id]:
					return failure("invalid_generated_endpoints")
			"stairs_down":
				exit_count += 1
				if cell != draft.area_centers[graph.exit_id] or not DungeonMap.exit_target_id(entity).is_empty():
					return failure("invalid_generated_endpoints")
			"door":
				if not corridor_cells.has(cell) or dungeon.narrow_passage_axis(cell) == Vector2i.ZERO or LockCatalog.required_key(entity) != LockCatalog.UNLOCKED:
					return failure("invalid_generated_door")
				if DungeonMap.is_secret_door(entity) != expected_gates.has(cell):
					return failure("invalid_secret_gate")
				expected_gates.erase(cell)
			_:
				return failure("invalid_generated_entity")
	if spawn_count != 1 or exit_count != 1:
		return failure("invalid_generated_endpoints")
	if not expected_gates.is_empty():
		return failure("invalid_secret_gate")
	return {"ok": true}

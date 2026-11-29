class_name DungeonGenerationGeometryBuilder
extends RefCounted


static func build(draft: DungeonGenerationDraft) -> Dictionary:
	if draft == null or draft.graph == null or not draft.graph.validation_error().is_empty():
		return {"ok": false, "error": "invalid_graph"}
	var graph := draft.graph
	var dungeon := draft.map_data
	var settings: Dictionary = draft.parameters.to_dict()["settings"]
	var gap: int = settings["corridor_min_length"]
	var columns := _slots(dungeon.width, graph.grid_size.x, gap, settings["room_min_size"])
	var rows := _slots(dungeon.height, graph.grid_size.y, gap, settings["room_min_size"])
	if columns.is_empty() or rows.is_empty():
		return {"ok": false, "error": "insufficient_geometry_space"}
	var rng := draft.parameters.create_rng()
	var centers: Array[Vector2i] = []
	var rooms: Array[Rect2i] = []
	var secret_gates: Dictionary = {}
	var paths: Array[PackedVector2Array] = []
	for area in graph.areas:
		var slot: Vector2i = area["slot"]
		var column := columns[slot.x]
		var row := rows[slot.y]
		var bounds := Rect2i(column.x, row.x, column.y, row.y)
		var center := bounds.get_center()
		centers.append(center)
		var size := Vector2i.ONE
		if area["kind"] != "junction":
			size = Vector2i(
				rng.randi_range(settings["room_min_size"], mini(bounds.size.x, settings["room_max_size"])),
				rng.randi_range(settings["room_min_size"], mini(bounds.size.y, settings["room_max_size"])))
		@warning_ignore("integer_division")
		var room := Rect2i(center - size / 2, size)
		if area["kind"] != "junction" and settings["room_slot_size"] > settings["room_min_size"]:
			room.position = Vector2i(
				_room_origin(rng, bounds.position.x, bounds.end.x, center.x, size.x),
				_room_origin(rng, bounds.position.y, bounds.end.y, center.y, size.y))
		rooms.append(room)
		var irregular: bool = settings["room_shape"] == "irregular" or (settings["room_shape"] == "mixed" and rng.randf() < 0.5)
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				if irregular and size.x >= 3 and size.y >= 3 and (x == room.position.x or x == room.end.x - 1) and (y == room.position.y or y == room.end.y - 1) and rng.randf() < 0.5:
					continue
				dungeon.set_terrain(x, y, "floor")
	for transition in graph.transitions:
		var a: int = transition["from"]
		var b: int = transition["to"]
		var start := centers[a]
		var end := centers[b]
		var direction := (end - start).sign()
		var gate := Vector2i(-1, -1)
		if transition["kind"] == "secret":
			var slot_a: Vector2i = graph.areas[a]["slot"]
			var slot_b: Vector2i = graph.areas[b]["slot"]
			if direction.x != 0:
				var left := columns[mini(slot_a.x, slot_b.x)]
				gate = Vector2i(left.x + left.y, start.y)
			else:
				var top := rows[mini(slot_a.y, slot_b.y)]
				gate = Vector2i(start.x, top.x + top.y)
			var secret_id := a if graph.areas[a]["kind"] == "secret" else b
			secret_gates[secret_id] = gate
		var path := _straight_path(start, end)
		var corridor_length := _corridor_length(path, rooms[a], rooms[b])
		if gate == Vector2i(-1, -1) and int(settings["corridor_bend_depth"]) > 0 and rng.randf() < float(settings["corridor_winding"]):
			var slot_a: Vector2i = graph.areas[a]["slot"]
			var slot_b: Vector2i = graph.areas[b]["slot"]
			var longitudinal := columns if direction.x != 0 else rows
			var transverse := rows if direction.x != 0 else columns
			var axis := 0 if direction.x != 0 else 1
			var near_slot := longitudinal[mini(slot_a[axis], slot_b[axis])]
			var cross_slot := transverse[slot_a[1 - axis]]
			var first := near_slot.x + near_slot.y
			var last := first + gap - 1
			if direction[axis] < 0:
				var swap := first
				first = last
				last = swap
			@warning_ignore("integer_division")
			var depth := mini(int(settings["corridor_bend_depth"]), (int(settings["corridor_max_length"]) - corridor_length) / 2)
			var cross := start[1 - axis]
			var offsets: Array[int] = []
			for offset in range(-depth, depth + 1):
				if offset != 0 and cross + offset >= cross_slot.x and cross + offset < cross_slot.x + cross_slot.y:
					offsets.append(offset)
			if not offsets.is_empty():
				var offset := offsets[rng.randi_range(0, offsets.size() - 1)]
				path = _bent_path(start, end, axis, first, last, offset)
				corridor_length = _corridor_length(path, rooms[a], rooms[b])
		if corridor_length < gap or corridor_length > int(settings["corridor_max_length"]):
			return {"ok": false, "error": "invalid_corridor_length"}
		for point in path:
			var cell := Vector2i(point)
			dungeon.set_terrain(cell.x, cell.y, "floor")
		paths.append(path)
	if not _validate_cycle_paths(graph, paths, columns, rows, gap):
		return {"ok": false, "error": "invalid_cycle_geometry"}
	var entrance := centers[graph.entrance_id]
	var exit := centers[graph.exit_id]
	if not dungeon.place_entity("player_spawn", entrance.x, entrance.y, {}, "ent_generated_spawn") or not dungeon.place_entity("stairs_down", exit.x, exit.y, {}, "ent_generated_exit"):
		return {"ok": false, "error": "invalid_generated_endpoints"}
	for area_id in secret_gates:
		var gate: Vector2i = secret_gates[area_id]
		if not dungeon.place_entity("door", gate.x, gate.y, {"secret": true}, "ent_generated_secret_%d" % area_id):
			return {"ok": false, "error": "invalid_secret_gate"}
	if not _place_doors(dungeon, graph, paths, rooms, draft.parameters.create_rng(), settings["door_chance"]):
		return {"ok": false, "error": "invalid_generated_door"}
	var reach := DungeonReachability.analyze(dungeon)
	var reachable: Dictionary = reach["reachable"]
	for area in graph.areas:
		if reachable.has(centers[area["id"]]) == (area["kind"] == "secret") or not reach["possible"].has(centers[area["id"]]):
			return {"ok": false, "error": "invalid_geometry_connectivity"}
	draft.area_centers = centers
	draft.area_rooms = rooms
	draft.secret_gates = secret_gates
	draft.corridor_paths = paths
	return {"ok": true}


static func _place_doors(dungeon: DungeonMap, graph: DungeonGenerationGraph, paths: Array[PackedVector2Array], rooms: Array[Rect2i], rng: RandomNumberGenerator, chance: float) -> bool:
	if chance <= 0.0:
		return true
	for index in range(paths.size()):
		var edge := graph.transitions[index]
		if edge["kind"] == "secret" or rng.randf() >= chance:
			continue
		var candidates: Array[Vector2i] = []
		for point in paths[index]:
			var cell := Vector2i(point)
			if rooms[edge["from"]].has_point(cell) or rooms[edge["to"]].has_point(cell):
				continue
			if dungeon.narrow_passage_axis(cell) != Vector2i.ZERO and dungeon.entities_at(cell.x, cell.y).is_empty():
				candidates.append(cell)
		if candidates.is_empty():
			continue
		var cell := candidates[rng.randi_range(0, candidates.size() - 1)]
		if not dungeon.place_entity("door", cell.x, cell.y, {"lock_id": LockCatalog.UNLOCKED}, "ent_generated_door_%d" % index):
			return false
	return true


static func _validate_cycle_paths(graph: DungeonGenerationGraph, paths: Array[PackedVector2Array], columns: Array[Vector2i], rows: Array[Vector2i], gap: int) -> bool:
	var cycles: Array[int] = []
	for index in range(graph.transitions.size()):
		if graph.transitions[index]["kind"] in ["loop", "bypass"]:
			cycles.append(index)
	if cycles.is_empty():
		return true
	var usage := {}
	for path in paths:
		for point in path:
			var cell := Vector2i(point)
			usage[cell] = int(usage.get(cell, 0)) + 1
	for index in cycles:
		var edge := graph.transitions[index]
		var a: Vector2i = graph.areas[edge["from"]]["slot"]
		var b: Vector2i = graph.areas[edge["to"]]["slot"]
		var axis := 0 if a.x != b.x else 1
		var slots := columns if axis == 0 else rows
		var slot := slots[mini(a[axis], b[axis])]
		var boundary := slot.x + slot.y
		var has_crossing := false
		for point in paths[index]:
			var cell := Vector2i(point)
			if cell[axis] >= boundary and cell[axis] < boundary + gap and usage[cell] == 1:
				has_crossing = true
				break
		if not has_crossing:
			return false
	return true


static func _straight_path(start: Vector2i, end: Vector2i) -> PackedVector2Array:
	var path := PackedVector2Array([Vector2(start)])
	_append_segment(path, end)
	return path


static func _bent_path(start: Vector2i, end: Vector2i, axis: int, first: int, last: int, offset: int) -> PackedVector2Array:
	var path := PackedVector2Array([Vector2(start)])
	var corner := start
	corner[axis] = first
	_append_segment(path, corner)
	corner[1 - axis] += offset
	_append_segment(path, corner)
	corner[axis] = last
	_append_segment(path, corner)
	corner[1 - axis] -= offset
	_append_segment(path, corner)
	_append_segment(path, end)
	return path


static func _append_segment(path: PackedVector2Array, end: Vector2i) -> void:
	var cell := Vector2i(path[-1])
	var direction := (end - cell).sign()
	while cell != end:
		cell += direction
		path.append(Vector2(cell))


static func _corridor_length(path: PackedVector2Array, a: Rect2i, b: Rect2i) -> int:
	var length := 0
	for point in path:
		var cell := Vector2i(point)
		if not a.has_point(cell) and not b.has_point(cell):
			length += 1
	return length


static func _room_origin(rng: RandomNumberGenerator, begin: int, end: int, center: int, size: int) -> int:
	var margin := 1 if size >= 3 else 0
	return rng.randi_range(maxi(begin, center - size + 1 + margin), mini(end - size, center - margin))


static func _slots(length: int, count: int, gap: int, minimum: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if count <= 0:
		return result
	var available := length - 2 - (count - 1) * gap
	if available < count * minimum:
		return result
	@warning_ignore("integer_division")
	var base := available / count
	var extra := available % count
	var position := 1
	for i in range(count):
		var size := base + (1 if i < extra else 0)
		result.append(Vector2i(position, size))
		position += size + gap
	return result

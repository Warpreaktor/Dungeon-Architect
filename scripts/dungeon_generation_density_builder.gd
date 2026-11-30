class_name DungeonGenerationDensityBuilder
extends RefCounted

const STEPS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]


static func build(draft: DungeonGenerationDraft) -> void:
	var metadata := draft.parameters.to_dict()
	if not metadata.has("density"):
		return
	var dungeon := draft.map_data
	var density: Dictionary = metadata["density"]
	var target := ceili(dungeon.width * dungeon.height * float(density["floor_target"]))
	var floors := {}
	for y in range(1, dungeon.height - 1):
		for x in range(1, dungeon.width - 1):
			if dungeon.terrain[y][x] == "floor":
				floors[Vector2i(x, y)] = true
	if floors.size() >= target:
		return
	var protected := protected_cells(draft, floors)
	var interior := Rect2i(1, 1, dungeon.width - 2, dungeon.height - 2)
	var frontier: Array[Vector2i] = []
	var queued := {}
	for cell: Vector2i in floors:
		_enqueue_neighbors(cell, interior, floors, protected, frontier, queued)
	var rng := draft.create_rng()
	var settings: Dictionary = metadata["settings"]
	var winding: float = settings["corridor_winding"]
	while not frontier.is_empty() and floors.size() < target:
		var index := rng.randi_range(0, frontier.size() - 1)
		var cell := frontier[index]
		frontier[index] = frontier.back()
		frontier.pop_back()
		if not can_carve(cell, interior, floors, protected):
			continue
		var direction := Vector2i.ZERO
		for step in STEPS:
			if floors.has(cell - step):
				direction = step
				break
		for length in range(int(density["run_length"])):
			dungeon.set_terrain(cell.x, cell.y, "floor")
			floors[cell] = true
			draft.density_cells.append(cell)
			_enqueue_neighbors(cell, interior, floors, protected, frontier, queued)
			if floors.size() >= target:
				break
			var options: Array[Vector2i] = []
			for step in STEPS:
				if can_carve(cell + step, interior, floors, protected):
					options.append(step)
			if options.is_empty():
				break
			if not options.has(direction) or rng.randf() < winding:
				direction = options[rng.randi_range(0, options.size() - 1)]
			if length + 1 == int(density["run_length"]):
				break
			cell += direction
		if floors.size() < target and rng.randf() < float(settings["room_density"]):
			var room := _choose_room(cell, interior, floors, protected, rng, settings, target - floors.size())
			if room.has_area():
				draft.density_rooms[draft.density_cells.size()] = room
				for y in range(room.position.y, room.end.y):
					for x in range(room.position.x, room.end.x):
						var point := Vector2i(x, y)
						dungeon.set_terrain(x, y, "floor")
						floors[point] = true
						draft.density_cells.append(point)
				for y in range(room.position.y, room.end.y):
					for x in range(room.position.x, room.end.x):
						_enqueue_neighbors(Vector2i(x, y), interior, floors, protected, frontier, queued)


static func _choose_room(tip: Vector2i, interior: Rect2i, floors: Dictionary, protected: Dictionary, rng: RandomNumberGenerator, settings: Dictionary, remaining: int) -> Rect2i:
	var minimum: int = settings["room_min_size"]
	var maximum := mini(int(settings["room_max_size"]), minimum + 1)
	if minimum < 2 or remaining < minimum * minimum:
		return Rect2i()
	var size := Vector2i(rng.randi_range(minimum, maximum), rng.randi_range(minimum, maximum))
	if size.x * size.y > remaining:
		size = Vector2i(minimum, minimum)
	var offset := rng.randi_range(0, STEPS.size() - 1)
	for index in range(STEPS.size()):
		var direction := STEPS[(index + offset) % STEPS.size()]
		var axis := 0 if direction.x != 0 else 1
		var origin := tip + direction
		if direction[axis] < 0:
			origin[axis] -= size[axis] - 1
		for shift in range(size[1 - axis]):
			var position := origin
			position[1 - axis] -= shift
			var room := Rect2i(position, size)
			if can_carve_room(room, interior, floors, protected):
				return room
	return Rect2i()


static func can_carve_room(room: Rect2i, interior: Rect2i, floors: Dictionary, protected: Dictionary) -> bool:
	if room.size.x < 2 or room.size.y < 2 or not interior.encloses(room):
		return false
	var connections := 0
	for y in range(room.position.y, room.end.y):
		for x in range(room.position.x, room.end.x):
			var cell := Vector2i(x, y)
			if floors.has(cell) or protected.has(cell):
				return false
			for step in STEPS:
				var neighbor := cell + step
				if floors.has(neighbor):
					if protected.has(neighbor):
						return false
					connections += 1
					if connections > 1:
						return false
	return connections == 1


static func protected_cells(draft: DungeonGenerationDraft, floors: Dictionary) -> Dictionary:
	var protected := {}
	for entity in draft.map_data.entities:
		var cell := Vector2i(entity["x"], entity["y"])
		protected[cell] = true
		if entity["type"] == "door" or entity["type"] == "stairs_down":
			for step in STEPS:
				protected[cell + step] = true
	for area in draft.graph.areas:
		if area["kind"] != "secret":
			continue
		var room := draft.area_rooms[int(area["id"])]
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				protected[Vector2i(x, y)] = true
	for index in range(draft.graph.transitions.size()):
		if draft.graph.transitions[index]["kind"] == "secret":
			for point in draft.corridor_paths[index]:
				protected[Vector2i(point)] = true
	var start := draft.area_centers[draft.graph.entrance_id]
	var finish := draft.area_centers[draft.graph.exit_id]
	var blocked := {}
	for gate: Vector2i in draft.secret_gates.values():
		blocked[gate] = true
	var reached := {start: true}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		if cell == finish:
			continue
		for step in STEPS:
			var next := cell + step
			if floors.has(next) and not reached.has(next) and not blocked.has(next):
				reached[next] = true
				queue.append(next)
	for cell: Vector2i in floors:
		if not reached.has(cell):
			protected[cell] = true
	return protected


static func can_carve(cell: Vector2i, interior: Rect2i, floors: Dictionary, protected: Dictionary) -> bool:
	if not interior.has_point(cell) or floors.has(cell) or protected.has(cell):
		return false
	var neighbors := 0
	for step in STEPS:
		var neighbor := cell + step
		if floors.has(neighbor):
			if protected.has(neighbor):
				return false
			neighbors += 1
	return neighbors == 1


static func _enqueue_neighbors(cell: Vector2i, interior: Rect2i, floors: Dictionary, protected: Dictionary, frontier: Array[Vector2i], queued: Dictionary) -> void:
	if protected.has(cell):
		return
	for step in STEPS:
		var neighbor := cell + step
		if interior.has_point(neighbor) and not floors.has(neighbor) and not protected.has(neighbor) and not queued.has(neighbor):
			queued[neighbor] = true
			frontier.append(neighbor)

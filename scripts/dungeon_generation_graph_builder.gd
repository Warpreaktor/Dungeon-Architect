class_name DungeonGenerationGraphBuilder
extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

var _graph: DungeonGenerationGraph
var _rng: RandomNumberGenerator
var _settings: Dictionary
var _occupied: Dictionary = {}
var _links: Dictionary = {}
var _terminal: Dictionary = {}


static func build(parameters: DungeonGenerationParameters, attempt_index: int = 0) -> Dictionary:
	if parameters == null or parameters.to_dict().is_empty():
		return {"ok": false, "error": "invalid_parameters"}
	return DungeonGenerationGraphBuilder.new()._build(parameters, attempt_index)


func _build(parameters: DungeonGenerationParameters, attempt_index: int) -> Dictionary:
	var metadata := parameters.to_dict()
	_settings = metadata["settings"]
	_rng = parameters.create_rng(attempt_index)
	_graph = DungeonGenerationGraph.new()
	var interior := Vector2i(int(metadata["width"]) - 2, int(metadata["height"]) - 2)
	var room_min: int = _settings["room_min_size"]
	var corridor_min: int = _settings["corridor_min_length"]
	var preferred: int = _settings["room_slot_size"]
	var corridor_max: int = _settings["corridor_max_length"]
	_graph.grid_size = Vector2i(
		_slot_count(interior.x, room_min, preferred, corridor_min, corridor_max),
		_slot_count(interior.y, room_min, preferred, corridor_min, corridor_max))
	var size := _graph.grid_size
	var capacity := size.x * size.y
	var secrets: int = _settings["secret_area_count"]
	var public_capacity := capacity - secrets
	if size.x < 1 or size.y < 1 or public_capacity < 2 or size.x + size.y - 1 > public_capacity:
		return {"ok": false, "error": "insufficient_graph_capacity"}
	_build_route()
	if _settings["route_detours"]:
		_build_route_detours(public_capacity)
	_build_branches(public_capacity)
	_build_cycles()
	if not _build_secrets(secrets):
		return {"ok": false, "error": "insufficient_secret_slots"}
	var error := _graph.validation_error()
	if not error.is_empty():
		return {"ok": false, "error": error}
	return {"ok": true, "graph": _graph}


static func _slot_count(length: int, minimum: int, preferred: int, gap: int, maximum_corridor: int) -> int:
	@warning_ignore("integer_division")
	var capacity := (length + gap) / (minimum + gap)
	@warning_ignore("integer_division")
	var target := (length + gap) / (preferred + gap)
	var maximum_slot := maxi(minimum, maximum_corridor - gap + 1)
	var length_limited := ceili(float(length + gap) / (maximum_slot + gap))
	return mini(capacity, maxi(maxi(mini(2, capacity), target), length_limited))


func _build_route() -> void:
	var corner := Vector2i(_rng.randi_range(0, 1) * (_graph.grid_size.x - 1), _rng.randi_range(0, 1) * (_graph.grid_size.y - 1))
	var target := _graph.grid_size - Vector2i.ONE - corner
	var slot := corner
	var direction := Vector2i.ZERO
	while true:
		var id := _add_area(slot, true, false, slot == corner or slot == target)
		if not _graph.main_route.is_empty():
			_connect(_graph.main_route.back(), id, "route")
		_graph.main_route.append(id)
		if slot == target:
			break
		var steps: Array[Vector2i] = []
		if slot.x != target.x:
			steps.append(Vector2i(signi(target.x - slot.x), 0))
		if slot.y != target.y:
			steps.append(Vector2i(0, signi(target.y - slot.y)))
		if steps.size() == 1:
			direction = steps[0]
		elif direction == Vector2i.ZERO:
			direction = steps[_rng.randi_range(0, steps.size() - 1)]
		elif _rng.randf() < float(_settings["corridor_winding"]):
			direction = steps[1] if direction == steps[0] else steps[0]
		slot += direction
	_graph.entrance_id = _graph.main_route.front()
	_graph.exit_id = _graph.main_route.back()


func _build_route_detours(capacity: int) -> void:
	var chance: float = float(_settings["bypass_chance"]) * float(_settings["loop_chance"])
	if chance <= 0.0:
		return
	for index in range(1, _graph.main_route.size()):
		if _graph.areas.size() + 2 > capacity:
			break
		var a := _graph.main_route[index - 1]
		var b := _graph.main_route[index]
		var start: Vector2i = _graph.areas[a]["slot"]
		var end: Vector2i = _graph.areas[b]["slot"]
		var step := end - start
		var perpendicular := Vector2i(-step.y, step.x)
		var offsets: Array[Vector2i] = []
		for offset: Vector2i in [perpendicular, -perpendicular]:
			if _is_free(start + offset) and _is_free(end + offset):
				offsets.append(offset)
		if offsets.is_empty() or _rng.randf() >= chance:
			continue
		var offset := offsets[_rng.randi_range(0, offsets.size() - 1)]
		var first := _add_area(start + offset, false)
		var second := _add_area(end + offset, false)
		_connect(a, first, "branch")
		_connect(first, second, "branch")
		_connect(second, b, "bypass")


func _build_branches(capacity: int) -> void:
	var cursor := 0
	while cursor < _graph.areas.size() and _graph.areas.size() < capacity:
		var parent := cursor
		cursor += 1
		if _terminal.has(parent) or (int(_settings["secret_area_count"]) > 0 and parent == _graph.exit_id):
			continue
		var slot: Vector2i = _graph.areas[parent]["slot"]
		var directions := DIRECTIONS.duplicate()
		while not directions.is_empty() and _graph.areas.size() < capacity:
			var index := _rng.randi_range(0, directions.size() - 1)
			var neighbor: Vector2i = slot + directions.pop_at(index)
			if not _is_free(neighbor) or _rng.randf() >= float(_settings["branch_chance"]):
				continue
			var id := _add_area(neighbor, false)
			_connect(parent, id, "branch")
			if _rng.randf() < float(_settings["dead_end_chance"]):
				_terminal[id] = true


func _build_cycles() -> void:
	for a in range(_graph.areas.size()):
		if _terminal.has(a):
			continue
		var slot: Vector2i = _graph.areas[a]["slot"]
		for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
			var b: int = _occupied.get(slot + direction, -1)
			if b < 0 or _terminal.has(b) or _links.has(_edge_key(a, b)):
				continue
			var bypass: bool = _graph.areas[a]["required"] or _graph.areas[b]["required"]
			var chance: float = _settings["bypass_chance"] if bypass else _settings["loop_chance"]
			if bypass and _settings["route_detours"]:
				chance *= float(_settings["loop_chance"])
			if _rng.randf() < chance:
				_connect(a, b, "bypass" if bypass else "loop")


func _build_secrets(count: int) -> bool:
	if count == 0:
		return true
	var candidates := {}
	for parent in range(_graph.areas.size()):
		if parent == _graph.exit_id:
			continue
		var slot: Vector2i = _graph.areas[parent]["slot"]
		for direction in DIRECTIONS:
			var neighbor := slot + direction
			if _is_free(neighbor):
				if not candidates.has(neighbor):
					candidates[neighbor] = []
				candidates[neighbor].append(parent)
	if candidates.size() < count:
		return false
	var slots := candidates.keys()
	for i in range(count):
		var index := _rng.randi_range(0, slots.size() - 1)
		var slot: Vector2i = slots[index]
		slots[index] = slots.back()
		slots.pop_back()
		var parents: Array = candidates[slot]
		var parent: int = parents[_rng.randi_range(0, parents.size() - 1)]
		_connect(parent, _add_area(slot, false, true), "secret")
	return true


func _is_free(slot: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, _graph.grid_size).has_point(slot) and not _occupied.has(slot)


func _add_area(slot: Vector2i, required: bool, secret: bool = false, force_room: bool = false) -> int:
	var kind := "secret" if secret else ("room" if force_room or _rng.randf() < float(_settings["room_density"]) else "junction")
	var id := _graph.add_area(slot, kind, required)
	_occupied[slot] = id
	return id


func _connect(a: int, b: int, kind: String) -> void:
	_links[_edge_key(a, b)] = true
	_graph.add_transition(a, b, kind)


func _edge_key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))

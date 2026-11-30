class_name DungeonPopulationGeometry
extends RefCounted

const DIRECTIONS := DungeonReachability.DIRECTIONS
const NO_CELL := Vector2i(-1, -1)
const ROOM := "room"
const CORRIDOR := "corridor"
const JUNCTION := "junction"
const DEAD_END := "dead_end"
const CELL_KINDS := [ROOM, CORRIDOR, JUNCTION, DEAD_END]

var _cells: Dictionary = {}
var _components: Array = []
var _rooms: Array = []
var _area_cells: Array[Vector2i] = []
var _candidates: Array[Vector2i] = []
var _entrances: Array[Vector2i] = []
var _distances: Dictionary = {}
var _reachable: Dictionary = {}
var _certain: Dictionary = {}
var _mandatory: Dictionary = {}
var _reserved: Dictionary = {}
var _occupied: Dictionary = {}
var _monster_cells: Array[Vector2i] = []
var _objects: Dictionary = {}
var _portals: Dictionary = {}
var _portal_links: Dictionary = {}
var _stairs: Dictionary = {}
var _complete := true
var _cancellation: GenerationCancellation


static func analyze(map_data: DungeonMap, parameters: DungeonPopulationParameters, additional_entrances: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> DungeonPopulationGeometry:
	var result := DungeonPopulationGeometry.new()
	if map_data == null or parameters == null:
		result._complete = false
		return result
	var settings: Dictionary = parameters.to_dict().get("settings", {})
	if settings.is_empty():
		result._complete = false
		return result
	result._cancellation = cancellation
	result._build(map_data, int(settings["entrance_protection_distance"]), additional_entrances, reserved_cells, initial_keys)
	result._abort_requested()
	result._cancellation = null
	return result


func _abort_requested() -> bool:
	if GenerationCancellation.requested(_cancellation):
		_complete = false
		return true
	return false


func is_complete() -> bool:
	return _complete


func entrances() -> Array[Vector2i]:
	return _entrances.duplicate()


func area_cells() -> Array[Vector2i]:
	return _area_cells.duplicate()


func candidates() -> Array[Vector2i]:
	return _candidates.duplicate()


func cell_info(cell: Vector2i) -> Dictionary:
	return _cells.get(cell, {}).duplicate()


func components() -> Array:
	return _components.duplicate(true)


func rooms() -> Array:
	return _rooms.duplicate(true)


func is_candidate(cell: Vector2i) -> bool:
	return bool(_cells.get(cell, {}).get("candidate", false))


func monster_cells() -> Array[Vector2i]:
	return _monster_cells.duplicate()


func route_neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _reachable.has(cell):
		return result
	for direction: Vector2i in DIRECTIONS:
		var target := cell + direction
		if _reachable.has(target):
			result.append(target)
	for target: Vector2i in _portal_links.get(cell, []):
		if _reachable.has(target) and not result.has(target):
			result.append(target)
	return result


func is_route_terminal(cell: Vector2i) -> bool:
	return _stairs.has(cell)


func _build(map_data: DungeonMap, protection_distance: int, additional_entrances: Array[Vector2i], reserved_cells: Array[Vector2i], initial_keys: Dictionary) -> void:
	for y in range(map_data.height):
		if _abort_requested():
			return
		for x in range(map_data.width):
			if map_data.get_terrain(x, y) == "floor":
				_cells[Vector2i(x, y)] = {"component_id": -1, "room_id": -1}
	_collect_objects(map_data, reserved_cells)
	if _abort_requested():
		return
	_classify_geometry(map_data.width, map_data.height)
	if _abort_requested():
		return
	_components = _regions(_cells, "component_id")
	if _abort_requested():
		return
	var room_cells: Dictionary = {}
	for cell: Vector2i in _cells:
		if _cells[cell]["kind"] == ROOM:
			room_cells[cell] = true
	_rooms = _regions(room_cells, "room_id")
	if _abort_requested():
		return
	var starts: Array[Vector2i] = [map_data.find_entity_position("player_spawn")]
	starts.append_array(additional_entrances)
	for start in starts:
		if _abort_requested():
			return
		if _cells.has(start):
			_reserved[start] = true
			_mandatory[start] = true
		if DungeonMap.valid_arrival_cell(map_data, start) and not _entrances.has(start):
			_entrances.append(start)
	var protected_routes: Dictionary = {}
	for start in _entrances:
		if _abort_requested():
			return
		var reach := DungeonReachability.analyze_from(map_data, start, NO_CELL, initial_keys, true, _cancellation)
		if _abort_requested():
			return
		_complete = _complete and bool(reach["complete"])
		var possible: Dictionary = reach["possible"]
		var certain: Dictionary = reach["reachable"]
		_reachable.merge(possible)
		_certain.merge(certain)
		_distances_from(start, possible)
		if _abort_requested():
			return
		protected_routes.merge(_critical_cuts(possible, start))
		if _abort_requested():
			return
		if certain.size() != possible.size():
			protected_routes.merge(_critical_cuts(certain, start))
	for cell: Vector2i in _cells:
		if _abort_requested():
			return
		var info: Dictionary = _cells[cell]
		var distance: int = _distances.get(cell, -1)
		var protected_entry := distance >= 0 and distance <= protection_distance
		var mandatory_route := protected_routes.has(cell)
		var reachable := _reachable.has(cell)
		var eligible := _complete and reachable and not protected_entry and not mandatory_route and not _reserved.has(cell) and not _objects.has(cell)
		var candidate := eligible and not _occupied.has(cell)
		info.merge({
			"reachable": reachable,
			"conditional": reachable and not _certain.has(cell),
			"entrance_distance": distance,
			"entrance_protected": protected_entry,
			"mandatory_route": mandatory_route,
			"reserved": _reserved.has(cell),
			"occupied": _occupied.has(cell),
			"eligible_area": eligible,
			"candidate": candidate
		})
		if eligible:
			_area_cells.append(cell)
		if candidate:
			_candidates.append(cell)


func _collect_objects(map_data: DungeonMap, reserved_cells: Array[Vector2i]) -> void:
	for entity in map_data.entities:
		if _abort_requested():
			return
		var cell := Vector2i(int(entity["x"]), int(entity["y"]))
		_occupied[cell] = true
		if entity["type"] == "monster":
			_monster_cells.append(cell)
		else:
			_objects[cell] = true
		if DungeonMap.is_exit(entity) or entity["type"] in ["player_spawn", "door", "portal_local", "trigger", SlidingPlates.TRIGGER] or not DungeonReachability.key_rewards(entity).is_empty():
			_mandatory[cell] = true
		if entity["type"] == "portal_local":
			var destination := map_data.local_portal_destination(str(entity["id"]))
			if DungeonMap.valid_arrival_cell(map_data, destination):
				_portals[cell] = destination
				for endpoint in [cell, destination]:
					if not _portal_links.has(endpoint):
						_portal_links[endpoint] = []
				_portal_links[cell].append(destination)
				_portal_links[destination].append(cell)
				_reserved[destination] = true
		if entity["type"] == "stairs_down":
			_stairs[cell] = true
	for mark in map_data.sliding_plates_marks():
		for cell in SlidingPlates.reserved_cells(mark):
			_reserved[cell] = true
	for entry in map_data.monster_no_wander_cells():
		_reserved[Vector2i(int(entry["x"]), int(entry["y"]))] = true
	for cell in reserved_cells:
		_reserved[cell] = true
		_mandatory[cell] = true


func _classify_geometry(width: int, height: int) -> void:
	var horizontal: Dictionary = {}
	for y in range(height):
		if _abort_requested():
			return
		var x := 0
		while x < width:
			var start := x
			while x < width and _cells.has(Vector2i(x, y)):
				x += 1
			for column in range(start, x):
				horizontal[Vector2i(column, y)] = x - start
			if start == x:
				x += 1
	for x in range(width):
		if _abort_requested():
			return
		var y := 0
		while y < height:
			var start := y
			while y < height and _cells.has(Vector2i(x, y)):
				y += 1
			for row in range(start, y):
				var cell := Vector2i(x, row)
				_cells[cell]["width"] = mini(horizontal[cell], y - start)
			if start == y:
				y += 1
	for cell: Vector2i in _cells:
		if _abort_requested():
			return
		var degree := 0
		for direction: Vector2i in DIRECTIONS:
			if _cells.has(cell + direction):
				degree += 1
		var kind := CORRIDOR
		if degree <= 1:
			kind = DEAD_END
		elif _belongs_to_room(cell):
			kind = ROOM
		elif degree > 2:
			kind = JUNCTION
		_cells[cell]["kind"] = kind
		_cells[cell]["degree"] = degree


func _belongs_to_room(cell: Vector2i) -> bool:
	for dx in [-1, 1]:
		for dy in [-1, 1]:
			if _cells.has(cell + Vector2i(dx, 0)) and _cells.has(cell + Vector2i(0, dy)) and _cells.has(cell + Vector2i(dx, dy)):
				return true
	return false


func _regions(allowed: Dictionary, field: String) -> Array:
	var regions: Array = []
	for start: Vector2i in allowed:
		if _abort_requested():
			return []
		if _cells[start][field] >= 0:
			continue
		var id := regions.size()
		var pending: Array[Vector2i] = [start]
		_cells[start][field] = id
		var head := 0
		while head < pending.size():
			if head % 256 == 0 and _abort_requested():
				return []
			var cell := pending[head]
			head += 1
			for direction: Vector2i in DIRECTIONS:
				var target := cell + direction
				if allowed.has(target) and _cells[target][field] < 0:
					_cells[target][field] = id
					pending.append(target)
		regions.append(pending)
	return regions


func _distances_from(start: Vector2i, allowed: Dictionary) -> void:
	if not allowed.has(start):
		return
	var pending: Array[Vector2i] = [start]
	var distances: Dictionary = {start: 0}
	var head := 0
	while head < pending.size():
		if head % 256 == 0 and _abort_requested():
			return
		var cell := pending[head]
		head += 1
		var distance: int = distances[cell]
		_distances[cell] = mini(int(_distances.get(cell, distance)), distance)
		if _stairs.has(cell) and cell != start:
			continue
		var neighbors: Array[Vector2i] = []
		for direction: Vector2i in DIRECTIONS:
			neighbors.append(cell + direction)
		if _portals.has(cell):
			neighbors.append(_portals[cell])
		for target in neighbors:
			if allowed.has(target) and not distances.has(target):
				distances[target] = distance + 1
				pending.append(target)


func _critical_cuts(reachable: Dictionary, start: Vector2i) -> Dictionary:
	var allowed := reachable.duplicate()
	var terminals := _mandatory.duplicate()
	var protected: Dictionary = {}
	for stairs: Vector2i in _stairs:
		if stairs == start or not allowed.has(stairs):
			continue
		allowed.erase(stairs)
		var approaches: Array[Vector2i] = []
		for direction: Vector2i in DIRECTIONS:
			if allowed.has(stairs + direction):
				terminals[stairs + direction] = true
				approaches.append(stairs + direction)
		if approaches.size() == 1:
			protected[approaches[0]] = true
	var discovered: Dictionary = {}
	var low: Dictionary = {}
	var parent: Dictionary = {}
	var subtree: Dictionary = {}
	var separated: Dictionary = {}
	for root: Vector2i in allowed:
		if _abort_requested():
			return {}
		if discovered.has(root):
			continue
		var stack: Array[Vector2i] = [root]
		var edge_indexes: Array[int] = [0]
		var region: Array[Vector2i] = [root]
		discovered[root] = discovered.size()
		low[root] = discovered[root]
		subtree[root] = int(terminals.has(root))
		while not stack.is_empty():
			if _abort_requested():
				return {}
			var cell: Vector2i = stack.back()
			var index: int = edge_indexes.back()
			if index < DIRECTIONS.size():
				edge_indexes[edge_indexes.size() - 1] += 1
				var target: Vector2i = cell + DIRECTIONS[index]
				if not allowed.has(target) or target == parent.get(cell, NO_CELL):
					continue
				if discovered.has(target):
					low[cell] = mini(low[cell], discovered[target])
					continue
				parent[target] = cell
				discovered[target] = discovered.size()
				low[target] = discovered[target]
				subtree[target] = int(terminals.has(target))
				stack.append(target)
				edge_indexes.append(0)
				region.append(target)
				continue
			stack.pop_back()
			edge_indexes.pop_back()
			if not parent.has(cell):
				continue
			var previous: Vector2i = parent[cell]
			subtree[previous] += subtree[cell]
			low[previous] = mini(low[previous], low[cell])
			if low[cell] >= discovered[previous] and subtree[cell] > 0:
				if not separated.has(previous):
					separated[previous] = []
				separated[previous].append(subtree[cell])
		var total: int = subtree[root]
		for cell in region:
			for count: int in separated.get(cell, []):
				if count < total:
					protected[cell] = true
					break
	return protected

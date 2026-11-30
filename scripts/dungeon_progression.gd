class_name DungeonProgression
extends RefCounted

const NO_CELL := Vector2i(-1, -1)

var _complete := true
var _synthetic_entrance := false
var _entrances: Array[Vector2i] = []
var _distances: Dictionary = {}
var _reachable_cells: Array[Vector2i] = []
var _certain: Dictionary = {}
var _exits: Array[Vector2i] = []
var _routes: Array = []
var _main_cells: Dictionary = {}
var _max_distance := 0
var _deepest: Array[Vector2i] = []


static func analyze(map_data: DungeonMap, entry_cells: Array[Vector2i] = [], initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null, region_visitor: Callable = Callable()) -> DungeonProgression:
	var result := DungeonProgression.new()
	if map_data == null or GenerationCancellation.requested(cancellation):
		result._complete = false
		return result
	result._build(map_data, entry_cells, initial_keys, cancellation, region_visitor)
	if not result._complete or GenerationCancellation.requested(cancellation):
		result._complete = false
		result._distances.clear()
		result._reachable_cells.clear()
		result._certain.clear()
		result._exits.clear()
		result._routes.clear()
		result._main_cells.clear()
		result._deepest.clear()
		result._max_distance = 0
	return result


func is_complete() -> bool:
	return _complete


func has_synthetic_entrance() -> bool:
	return _synthetic_entrance


func entrances() -> Array[Vector2i]:
	return _entrances.duplicate()


func reachable_cells() -> Array[Vector2i]:
	return _reachable_cells.duplicate()


func is_reachable(cell: Vector2i) -> bool:
	return _distances.has(cell)


func is_conditional(cell: Vector2i) -> bool:
	return is_reachable(cell) and not _certain.has(cell)


func distance_at(cell: Vector2i) -> int:
	return int(_distances.get(cell, -1))


func depth_at(cell: Vector2i) -> float:
	return normalized_depth(distance_at(cell), _max_distance)


static func normalized_depth(distance: int, maximum: int) -> float:
	return float(distance) / float(maxi(1, maximum)) if distance >= 0 else -1.0


func cells_at_depth(minimum_depth: float) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in _reachable_cells:
		if depth_at(cell) >= minimum_depth:
			cells.append(cell)
	return cells


func maximum_distance() -> int:
	return _max_distance


func deepest_cells() -> Array[Vector2i]:
	return _deepest.duplicate()


func reachable_exits() -> Array[Vector2i]:
	return _exits.duplicate()


func main_routes() -> Array:
	return _routes.duplicate(true)


func is_main_route(cell: Vector2i) -> bool:
	return _main_cells.has(cell)


func branch_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in _reachable_cells:
		if not is_main_route(cell):
			cells.append(cell)
	return cells


func _build(map_data: DungeonMap, entry_cells: Array[Vector2i], initial_keys: Dictionary, cancellation: GenerationCancellation, region_visitor: Callable) -> void:
	var starts := entry_cells.duplicate()
	if starts.is_empty():
		var spawn := map_data.find_entity_position("player_spawn")
		if spawn != NO_CELL:
			starts.append(spawn)
		else:
			var fallback := _fallback_entry(map_data, cancellation)
			if fallback != NO_CELL:
				starts.append(fallback)
				_synthetic_entrance = true
	for cell in starts:
		if DungeonMap.valid_arrival_cell(map_data, cell) and not _entrances.has(cell):
			_entrances.append(cell)
	_entrances.sort_custom(_cell_before)
	if not starts.is_empty() and _entrances.is_empty():
		_complete = false
		return
	var exit_cells: Dictionary = {}
	for entity in map_data.entities:
		if DungeonMap.is_exit(entity):
			exit_cells[Vector2i(int(entity["x"]), int(entity["y"]))] = true
	var exits: Array[Vector2i] = []
	exits.assign(exit_cells.keys())
	exits.sort_custom(_cell_before)
	for start in _entrances:
		if GenerationCancellation.requested(cancellation):
			return
		var reach := DungeonReachability.analyze_from(map_data, start, NO_CELL, initial_keys, true, cancellation, true, region_visitor)
		if not reach["complete"]:
			_complete = false
			return
		var distances: Dictionary = reach["distances"]
		_certain.merge(reach["reachable"])
		for cell: Vector2i in distances:
			var distance: int = distances[cell]
			_distances[cell] = mini(int(_distances.get(cell, distance)), distance)
		var target := _farthest(distances, exits, start)
		if target == NO_CELL:
			target = _farthest(distances, distances.keys(), start)
		if target == NO_CELL:
			target = start
		var route := DungeonReachability.shortest_spatial_route(map_data, start, target, initial_keys, cancellation)
		if route.is_empty():
			_complete = false
			return
		_routes.append(route)
		for cell in route:
			_main_cells[cell] = true
	for cell in exits:
		if is_reachable(cell):
			_exits.append(cell)
	_reachable_cells.assign(_distances.keys())
	_reachable_cells.sort_custom(_cell_before)
	for distance: int in _distances.values():
		_max_distance = maxi(_max_distance, distance)
	for cell in _reachable_cells:
		if distance_at(cell) == _max_distance:
			_deepest.append(cell)


static func _farthest(distances: Dictionary, cells: Array, start: Vector2i) -> Vector2i:
	var best := NO_CELL
	var best_distance := -1
	for cell: Vector2i in cells:
		if not distances.has(cell) or cell == start:
			continue
		var distance: int = distances[cell]
		if distance > best_distance or (distance == best_distance and _cell_before(cell, best)):
			best = cell
			best_distance = distance
	return best


static func _fallback_entry(map_data: DungeonMap, cancellation: GenerationCancellation) -> Vector2i:
	var occupied_fallback := NO_CELL
	for y in range(map_data.height):
		if GenerationCancellation.requested(cancellation):
			return NO_CELL
		for x in range(map_data.width):
			var cell := Vector2i(x, y)
			if not DungeonMap.valid_arrival_cell(map_data, cell):
				continue
			if map_data.entities_at(x, y).is_empty():
				return cell
			if occupied_fallback == NO_CELL:
				occupied_fallback = cell
	return occupied_fallback


static func _cell_before(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)

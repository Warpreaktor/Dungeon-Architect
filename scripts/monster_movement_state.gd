class_name MonsterMovementState
extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var floor_id: String
var entity_id: String
var spawn_cell: Vector2i
var current_cell: Vector2i
var returning: bool = false
var _route: Array[Vector2i] = []


func _init(map_id: String, instance_id: String, origin: Vector2i) -> void:
	floor_id = map_id
	entity_id = instance_id
	spawn_cell = origin
	current_cell = origin


func distance_from_spawn(cell: Vector2i) -> int:
	var offset := cell - spawn_cell
	return absi(offset.x) + absi(offset.y)


func candidate_cells(map: DungeonMap, radius: int, cell_available: Callable) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	if map == null or map.map_id != floor_id or radius <= 0 or not cell_available.is_valid():
		return candidates
	var distance := distance_from_spawn(current_cell)
	if not returning and distance < radius:
		for direction in DIRECTIONS:
			var target := current_cell + direction
			if distance_from_spawn(target) == distance + 1 and _can_enter(map, target, cell_available):
				candidates.append(target)
		if not candidates.is_empty():
			return candidates
	if not _route.is_empty():
		var previous: Vector2i = _route.back()
		if _can_enter(map, previous, cell_available):
			candidates.append(previous)
	return candidates


func choose_step(map: DungeonMap, radius: int, cell_available: Callable, rng: RandomNumberGenerator) -> Vector2i:
	var candidates := candidate_cells(map, radius, cell_available)
	if candidates.is_empty():
		return current_cell
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func commit_step(map: DungeonMap, radius: int, target: Vector2i, cell_available: Callable) -> bool:
	if not candidate_cells(map, radius, cell_available).has(target):
		return false
	if not _route.is_empty() and target == _route.back():
		_route.pop_back()
		returning = not _route.is_empty()
	else:
		_route.append(current_cell)
		returning = distance_from_spawn(target) >= radius
	current_cell = target
	return true


func _can_enter(map: DungeonMap, cell: Vector2i, cell_available: Callable) -> bool:
	return map.contains(cell.x, cell.y) and map.get_terrain(cell.x, cell.y) == "floor" and bool(cell_available.call(cell))

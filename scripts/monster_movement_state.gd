class_name MonsterMovementState
extends RefCounted

signal cell_changed(previous: Vector2i, current: Vector2i)

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var floor_id: String
var entity_id: String
var spawn_cell: Vector2i
var current_cell: Vector2i:
	set(value):
		if current_cell == value:
			return
		var previous := current_cell
		current_cell = value
		cell_changed.emit(previous, value)
var target_cell: Vector2i
var pause_remaining: float = -1.0
var step_remaining: float = 0.0
var step_duration: float = 0.0


func _init(map_id: String, instance_id: String, origin: Vector2i) -> void:
	floor_id = map_id
	entity_id = instance_id
	spawn_cell = origin
	current_cell = origin
	target_cell = origin


func distance_from_spawn(cell: Vector2i) -> int:
	var offset := cell - spawn_cell
	return absi(offset.x) + absi(offset.y)


func candidate_cells(map: DungeonMap, radius: int, cell_available: Callable, ethereal: bool = false) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	if map == null or map.map_id != floor_id or radius <= 0 or not cell_available.is_valid():
		return candidates
	for direction in DIRECTIONS:
		var target := current_cell + direction
		if not map.contains(target.x, target.y):
			continue
		if not ethereal and (distance_from_spawn(target) > radius or map.get_terrain(target.x, target.y) != "floor"):
			continue
		if bool(cell_available.call(target)):
			candidates.append(target)
	return candidates


func choose_step(map: DungeonMap, radius: int, cell_available: Callable, rng: RandomNumberGenerator, ethereal: bool = false) -> Vector2i:
	var candidates := candidate_cells(map, radius, cell_available, ethereal)
	if candidates.is_empty():
		return current_cell
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func commit_step(map: DungeonMap, radius: int, target: Vector2i, cell_available: Callable, ethereal: bool = false) -> bool:
	if not candidate_cells(map, radius, cell_available, ethereal).has(target):
		return false
	current_cell = target
	target_cell = target
	step_remaining = 0.0
	return true


func is_moving() -> bool:
	return target_cell != current_cell and step_remaining > 0.0


func visual_cell() -> Vector2:
	if not is_moving():
		return Vector2(current_cell)
	return Vector2(current_cell).lerp(Vector2(target_cell), clampf(1.0 - step_remaining / step_duration, 0.0, 1.0))

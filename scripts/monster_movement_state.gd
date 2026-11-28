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
		if can_step_to(map, radius, target, ethereal) and bool(cell_available.call(target)):
			candidates.append(target)
	return candidates


func can_step_to(map: DungeonMap, radius: int, target: Vector2i, ethereal: bool = false) -> bool:
	if map == null or map.map_id != floor_id or radius <= 0 or not map.contains(target.x, target.y):
		return false
	if map.is_monster_wander_forbidden(target) or not DIRECTIONS.has(target - current_cell):
		return false
	return ethereal or (distance_from_spawn(target) <= radius and map.get_terrain(target.x, target.y) == "floor")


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
	return visual_cell_after(0.0)


func visual_cell_after(delta: float) -> Vector2:
	if not is_moving():
		return Vector2(current_cell)
	return Vector2(current_cell).lerp(Vector2(target_cell), clampf(1.0 - (step_remaining - delta) / step_duration, 0.0, 1.0))


func to_snapshot() -> Dictionary:
	return {
		"spawn": [spawn_cell.x, spawn_cell.y],
		"cell": [current_cell.x, current_cell.y],
		"target": [target_cell.x, target_cell.y],
		"pause_remaining": pause_remaining,
		"step_remaining": step_remaining,
		"step_duration": step_duration
	}


func restore_snapshot(data: Dictionary) -> void:
	current_cell = Vector2i(int(data["cell"][0]), int(data["cell"][1]))
	target_cell = Vector2i(int(data["target"][0]), int(data["target"][1]))
	pause_remaining = float(data["pause_remaining"])
	step_remaining = float(data["step_remaining"])
	step_duration = float(data["step_duration"])

class_name AdventureSizeProfile
extends Resource

@export var minimum_size: Vector2i
@export var maximum_size: Vector2i
@export var steps: Array[AdventureSizeStep] = []


func is_valid() -> bool:
	if not _ordered(Vector2i(3, 3), minimum_size) or not _ordered(minimum_size, maximum_size) or not _ordered(maximum_size, Vector2i(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)):
		return false
	var previous_count := -1
	var previous_minimum := minimum_size
	var previous_maximum := minimum_size
	for step in steps:
		if step == null or step.completed_labyrinths <= previous_count:
			return false
		if previous_count == -1 and (step.completed_labyrinths != 0 or step.minimum_size != minimum_size or step.maximum_size != minimum_size):
			return false
		if not _ordered(previous_minimum, step.minimum_size) or not _ordered(previous_maximum, step.maximum_size) or not _ordered(step.minimum_size, step.maximum_size) or not _ordered(step.maximum_size, maximum_size):
			return false
		previous_count = step.completed_labyrinths
		previous_minimum = step.minimum_size
		previous_maximum = step.maximum_size
	return true


func accepts_size(size: Vector2i) -> bool:
	return is_valid() and _ordered(minimum_size, size) and _ordered(size, maximum_size)


func range_for_completed(completed_labyrinths: int) -> Dictionary:
	if completed_labyrinths < 0 or not is_valid():
		return {}
	var lower := minimum_size
	var upper := maximum_size
	for step in steps:
		if step.completed_labyrinths > completed_labyrinths:
			break
		lower = step.minimum_size
		upper = step.maximum_size
	return {"min_size": lower, "max_size": upper}


static func _ordered(lower: Vector2i, upper: Vector2i) -> bool:
	return lower.x <= upper.x and lower.y <= upper.y

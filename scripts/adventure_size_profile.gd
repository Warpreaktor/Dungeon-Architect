class_name AdventureSizeProfile
extends Resource

@export_range(3, DungeonMap.MAX_SIZE, 1) var initial_side: int
@export_range(0.0, 100.0, 0.1) var growth_percent: float
@export_range(3, DungeonMap.MAX_SIZE, 1) var maximum_side: int

var minimum_size: Vector2i:
	get:
		return Vector2i(initial_side, initial_side)
var maximum_size: Vector2i:
	get:
		return Vector2i(maximum_side, maximum_side)


func is_valid() -> bool:
	return initial_side >= 3 and maximum_side >= initial_side and maximum_side <= DungeonMap.MAX_SIZE and is_finite(growth_percent) and growth_percent >= 0.0 and growth_percent <= 100.0


func accepts_size(size: Vector2i) -> bool:
	return is_valid() and _ordered(minimum_size, size) and _ordered(size, maximum_size)


func range_after(last_size: Vector2i = Vector2i.ZERO) -> Dictionary:
	if not is_valid():
		return {}
	if last_size == Vector2i.ZERO:
		return {"min_size": minimum_size, "max_size": minimum_size}
	if not _ordered(Vector2i.ONE, last_size) or not _ordered(last_size, Vector2i(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)):
		return {}
	var lower := last_size.clamp(minimum_size, maximum_size)
	var factor := 1.0 + growth_percent / 100.0
	var upper := Vector2i(roundi(last_size.x * factor), roundi(last_size.y * factor)).clamp(lower, maximum_size)
	return {"min_size": lower, "max_size": upper}


static func _ordered(lower: Vector2i, upper: Vector2i) -> bool:
	return lower.x <= upper.x and lower.y <= upper.y

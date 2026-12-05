class_name AdventureSizeProfile
extends Resource

@export var minimum_size: Vector2i
@export var maximum_size: Vector2i


func is_valid() -> bool:
	return minimum_size.x >= 3 and minimum_size.y >= 3 and maximum_size.x >= minimum_size.x and maximum_size.y >= minimum_size.y and maximum_size.x <= DungeonMap.MAX_SIZE and maximum_size.y <= DungeonMap.MAX_SIZE


func accepts_size(size: Vector2i) -> bool:
	return is_valid() and size.x >= minimum_size.x and size.y >= minimum_size.y and size.x <= maximum_size.x and size.y <= maximum_size.y

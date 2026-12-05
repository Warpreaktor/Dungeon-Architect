class_name AdventureDifficultySettings
extends Resource

@export_range(1, 32, 1, "or_greater") var level_count: int


func is_valid() -> bool:
	return level_count > 0

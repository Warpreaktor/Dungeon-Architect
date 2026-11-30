class_name DungeonCombatLoadRules
extends Resource

@export_range(1, 128, 1) var samples: int
@export_range(1, 1000, 1) var maximum_rounds: int


func is_valid() -> bool:
	return samples > 0 and samples <= 128 and maximum_rounds > 0 and maximum_rounds <= 1000

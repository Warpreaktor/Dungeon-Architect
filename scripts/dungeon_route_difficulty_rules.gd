class_name DungeonRouteDifficultyRules
extends Resource

@export_range(0, 100, 1) var health_weight: int
@export_range(0, 100, 1) var attack_weight: int
@export_range(0, 100, 1) var armor_weight: int
@export_range(0, 100, 1) var dodge_weight: int
@export_range(0, 100, 1) var trap_damage_weight: int
@export_range(0, 100, 1) var trap_check_weight: int
@export_range(0, 100, 1) var secret_weight: int
@export_range(0, 100, 1) var lock_weight: int
@export_range(0.0, 10.0, 0.1) var goal_depth_weight: float
@export_range(0.0, 10.0, 0.1) var goal_difficulty_weight: float


func is_valid() -> bool:
	for weight in [health_weight, attack_weight, armor_weight, dodge_weight, trap_damage_weight, trap_check_weight, secret_weight, lock_weight]:
		if weight < 0 or weight > 100:
			return false
	for weight in [goal_depth_weight, goal_difficulty_weight]:
		if not is_finite(weight) or weight < 0.0 or weight > 10.0:
			return false
	return true

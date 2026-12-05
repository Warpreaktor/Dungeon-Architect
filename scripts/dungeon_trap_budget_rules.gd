class_name DungeonTrapBudgetRules
extends Resource

@export var reference_per_trap: float
@export var local_reference: float
@export var neighborhood_distance: int
@export var minimum_trap_cost: float
@export var health_weight: float
@export var durability_weight: float
@export var casualty_weight: float
@export var combat_weight: float
@export var heavy_combat_threshold: float
@export var unsupported_trap_cost: float


func is_valid() -> bool:
	for value in [reference_per_trap, local_reference, minimum_trap_cost, health_weight, durability_weight, casualty_weight, combat_weight, unsupported_trap_cost]:
		if not is_finite(value) or value < 0.0:
			return false
	return reference_per_trap > 0.0 and local_reference > 0.0 and minimum_trap_cost > 0.0 and unsupported_trap_cost >= minimum_trap_cost and neighborhood_distance > 0 and neighborhood_distance <= DungeonMap.MAX_SIZE and is_finite(heavy_combat_threshold) and heavy_combat_threshold > 0.0 and heavy_combat_threshold <= 1.0

class_name DungeonExplorationBalanceRules
extends Resource

@export var branch_budget_fractions: Dictionary[String, float] = {}
@export_range(0.0, 1.0, 0.01) var default_branch_fraction: float = 0.5
@export_range(0.0, 10.0, 0.01) var load_influence: float = 3.0
@export_range(1.0, 100.0, 0.01) var maximum_load_multiplier: float = 4.0
@export_range(1, 16, 1) var maximum_alternatives: int = 4
@export_range(1, 64, 1) var maximum_route_attempts: int = 12


func is_valid() -> bool:
	if not is_finite(load_influence) or load_influence < 0.0 or not is_finite(maximum_load_multiplier) or maximum_load_multiplier < 1.0:
		return false
	if maximum_alternatives < 1 or maximum_alternatives > 16 or maximum_route_attempts < maximum_alternatives or maximum_route_attempts > 64:
		return false
	var fractions := branch_budget_fractions.values()
	fractions.append(default_branch_fraction)
	for value in fractions:
		if not is_finite(value) or value < 0.0 or value > 1.0:
			return false
	return true


func branch_fraction(population_profile_id: String) -> float:
	return float(branch_budget_fractions.get(population_profile_id, default_branch_fraction))

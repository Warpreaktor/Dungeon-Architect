class_name DungeonRewardPlacementRules
extends Resource

@export_range(1, 8, 1) var minimum_spacing: int = 2
@export_range(1.0, 10.0, 0.01) var branch_weight: float = 1.5
@export_range(1.0, 10.0, 0.01) var dead_end_weight: float = 2.0
@export_range(1.0, 10.0, 0.01) var secret_area_weight: float = 2.0
@export_range(0.0, 1.0, 0.01) var hidden_probability: float = 0.2


func is_valid() -> bool:
	if minimum_spacing < 1 or minimum_spacing > 8:
		return false
	for weight in [branch_weight, dead_end_weight, secret_area_weight]:
		if not is_finite(weight) or weight < 1.0 or weight > 10.0:
			return false
	return is_finite(hidden_probability) and hidden_probability >= 0.0 and hidden_probability <= 1.0

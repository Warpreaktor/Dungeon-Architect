class_name EquipmentProgressionVector
extends Resource

@export_range(1, 1000000, 1, "or_greater") var first_item_tier: int = 1
@export_range(1, 1000000, 1, "or_greater") var initial_stat_tier: int = 1
@export_range(1, 1000000, 1, "or_greater") var item_tiers_per_step: int = 1
@export_range(0, 1000000, 1, "or_greater") var stat_tiers_per_step: int = 1
@export_range(0, 1000000, 1, "or_greater") var maximum_stat_tier: int = 0


func is_valid() -> bool:
	return first_item_tier > 0 and initial_stat_tier > 0 and item_tiers_per_step > 0 and stat_tiers_per_step >= 0 and (maximum_stat_tier == 0 or maximum_stat_tier >= initial_stat_tier)


func tier_at(item_tier: int) -> int:
	if item_tier < first_item_tier or not is_valid():
		return 0
	@warning_ignore("integer_division")
	var steps: int = (item_tier - first_item_tier) / item_tiers_per_step
	var result := initial_stat_tier + steps * stat_tiers_per_step
	return mini(result, maximum_stat_tier) if maximum_stat_tier > 0 else result

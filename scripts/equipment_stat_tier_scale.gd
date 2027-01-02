class_name EquipmentStatTierScale
extends Resource

@export_range(0, 1000000, 1, "or_greater") var points_per_tier: int = 1
@export var tier_values: PackedInt32Array = PackedInt32Array()


func is_valid() -> bool:
	if points_per_tier < 0 or (points_per_tier == 0 and tier_values.is_empty()):
		return false
	var previous := 0
	for value in tier_values:
		if value <= 0 or value < previous:
			return false
		previous = value
	return true


func value_at(tier: int) -> int:
	if tier <= 0:
		return 0
	if tier <= tier_values.size():
		return tier_values[tier - 1]
	var last_value: int = tier_values[-1] if not tier_values.is_empty() else 0
	return last_value + (tier - tier_values.size()) * points_per_tier

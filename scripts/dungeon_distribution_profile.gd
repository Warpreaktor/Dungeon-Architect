class_name DungeonDistributionProfile
extends Resource

@export var profile_id: String
@export var display_name: String
@export var sort_order: int
@export var quantity_curve: Curve
@export var quality_curve: Curve
@export_range(0.0, 1.0, 0.01) var difficulty_influence: float = 0.0
@export_range(0.0, 1.0, 0.01) var population_quiet_depth: float = 0.0
@export_range(0.0, 1.0, 0.01) var trap_quiet_depth: float = 0.0
@export_range(0.0, 1.0, 0.01) var population_reward_affinity: float = 0.0


func validation_error() -> String:
	if not ResourceCatalog.is_valid_id(profile_id) or display_name.strip_edges().is_empty():
		return "invalid_profile_identity"
	if not _valid_curve(quantity_curve):
		return "invalid_quantity_curve"
	if not _valid_curve(quality_curve):
		return "invalid_quality_curve"
	for value in [difficulty_influence, population_quiet_depth, trap_quiet_depth, population_reward_affinity]:
		if not is_finite(value) or value < 0.0 or value > 1.0:
			return "invalid_distribution_factor"
	return ""


func effective_depth(depth: float, difficulty: float) -> float:
	if depth < 0.0:
		return depth
	return lerpf(depth, maxf(depth, difficulty), difficulty_influence * depth)


func quantity_weight(depth: float) -> float:
	return _sample(quantity_curve, depth)


func quality_ceiling(depth: float) -> float:
	return _sample(quality_curve, depth)


static func _sample(curve: Curve, depth: float) -> float:
	if curve == null or not is_finite(depth):
		return 0.0
	return clampf(curve.sample(clampf(depth, 0.0, 1.0)), 0.0, 1.0)


static func _valid_curve(curve: Curve) -> bool:
	if curve == null or curve.point_count < 2 or curve.min_domain != 0.0 or curve.max_domain != 1.0:
		return false
	if curve.get_point_position(0).x != 0.0 or curve.get_point_position(curve.point_count - 1).x != 1.0:
		return false
	var previous_x := -1.0
	for index in range(curve.point_count):
		var point := curve.get_point_position(index)
		if not point.is_finite() or point.x <= previous_x or point.y < 0.0 or point.y > 1.0:
			return false
		if not is_finite(curve.get_point_left_tangent(index)) or not is_finite(curve.get_point_right_tangent(index)):
			return false
		previous_x = point.x
	return true

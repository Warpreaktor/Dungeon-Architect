class_name DungeonTrapProfile
extends Resource

@export var profile_id: String
@export var display_name: String
@export var sort_order: int
@export var enabled: bool = true
@export var distribution_id: String = DungeonDistributionCatalog.DEFAULT_PROFILE_ID
@export_range(0.0, 1.0, 0.001) var density: float
@export_range(0.0, 10.0, 0.01, "or_greater") var danger_budget_multiplier: float = 1.0
@export var max_traps: int = -1
@export_range(0, 256, 1, "or_greater") var entrance_protection_distance: int
@export_range(0, 256, 1, "or_greater") var trap_min_distance: int
@export_range(0, 256, 1, "or_greater") var safe_after_combat_distance: int
@export_range(0.0, 1.0, 0.01) var monster_combination_probability: float
@export_range(0.0, 1.0, 0.01) var reward_guard_probability: float
@export_range(0.0, 1.0, 0.01) var door_guard_probability: float
@export_range(1, 256, 1, "or_greater") var max_consecutive_pattern_repeats: int = 1
@export_range(1, 256, 1, "or_greater") var max_consecutive_type_repeats: int = 1
@export var trap_weight_overrides: Dictionary[String, float] = {}
@export var pattern_weights: Dictionary[String, float] = {}


func validation_error() -> String:
	if not ResourceCatalog.is_valid_id(profile_id) or display_name.strip_edges().is_empty():
		return "invalid_profile_identity"
	return DungeonTrapParameters.validate_settings(settings())


func settings() -> Dictionary:
	var weights := DungeonTrapCatalog.default_trap_weights()
	weights.merge(trap_weight_overrides, true)
	var patterns := DungeonTrapPatternCatalog.default_weights()
	patterns.merge(pattern_weights, true)
	return {
		"enabled": enabled,
		"distribution_id": distribution_id,
		"density": density,
		"danger_budget_multiplier": danger_budget_multiplier,
		"max_traps": max_traps,
		"entrance_protection_distance": entrance_protection_distance,
		"trap_min_distance": trap_min_distance,
		"safe_after_combat_distance": safe_after_combat_distance,
		"monster_combination_probability": monster_combination_probability,
		"reward_guard_probability": reward_guard_probability,
		"door_guard_probability": door_guard_probability,
		"max_consecutive_pattern_repeats": max_consecutive_pattern_repeats,
		"max_consecutive_type_repeats": max_consecutive_type_repeats,
		"trap_weights": weights,
		"pattern_weights": patterns,
	}

class_name DungeonPopulationProfile
extends Resource

@export var profile_id: String
@export var display_name: String
@export var sort_order: int = 0
@export var distribution_id: String = DungeonDistributionCatalog.DEFAULT_PROFILE_ID
@export_range(0.0, 1.0, 0.001) var density: float = 0.0
@export_range(-1.0, 1.0, 0.001) var encounter_density: float = -1.0
@export_range(0.0, 1.0, 0.001) var room_area_weight: float = 1.0
@export_range(0, 256, 1, "or_greater") var entrance_protection_distance: int = 0
@export_range(0, 256, 1, "or_greater") var encounter_min_distance: int = 0
@export_range(0.0, 1.0, 0.01) var group_probability: float = 0.0
@export var max_group_size: int = 1
@export var max_monsters: int = -1
@export var monster_weight_overrides: Dictionary = {}
@export var monster_limits: Dictionary = {}


func validation_error() -> String:
	if not ResourceCatalog.is_valid_id(profile_id) or display_name.strip_edges().is_empty():
		return "invalid_profile_identity"
	return DungeonPopulationParameters.validate_settings(settings())


func settings() -> Dictionary:
	var weights := DungeonPopulationCatalog.default_monster_weights()
	weights.merge(monster_weight_overrides, true)
	return {
		"distribution_id": distribution_id,
		"density": density,
		"encounter_density": encounter_density,
		"room_area_weight": room_area_weight,
		"entrance_protection_distance": entrance_protection_distance,
		"encounter_min_distance": encounter_min_distance,
		"group_probability": group_probability,
		"max_group_size": max_group_size,
		"max_monsters": max_monsters,
		"monster_weights": weights,
		"monster_limits": monster_limits.duplicate(true)
	}

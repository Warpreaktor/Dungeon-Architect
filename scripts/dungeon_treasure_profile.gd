class_name DungeonTreasureProfile
extends Resource

@export var profile_id: String
@export var display_name: String
@export var sort_order: int
@export_range(0.0, 1.0, 0.001) var source_density: float
@export var max_sources: int = -1
@export_range(0.0, 10.0, 0.01, "or_greater") var budget_multiplier: float = 1.0
@export_range(0.0, 1.0, 0.01) var quality_ceiling: float = 1.0
@export_range(0.0, 1.0, 0.01) var guarded_probability: float
@export var category_weights: Dictionary[String, float] = {}
@export var equipment_slot_weights: Dictionary[String, float] = {}
@export var item_limits: Dictionary[String, int] = {}


func validation_error() -> String:
	if not ResourceCatalog.is_valid_id(profile_id) or display_name.strip_edges().is_empty():
		return "invalid_profile_identity"
	return DungeonTreasureParameters.validate_settings(settings())


func settings() -> Dictionary:
	return {
		"source_density": source_density,
		"max_sources": max_sources,
		"budget_multiplier": budget_multiplier,
		"quality_ceiling": quality_ceiling,
		"guarded_probability": guarded_probability,
		"category_weights": category_weights.duplicate(),
		"equipment_slot_weights": equipment_slot_weights.duplicate(),
		"item_limits": item_limits.duplicate(),
	}

class_name MonsterAiAbilityRule
extends Resource

enum TargetStrategy { RANDOM, LOWEST_HP, HIGHEST_HP, LOWEST_ENERGY, HIGHEST_ENERGY }

@export var ability_id: String = ""
@export_range(0.0, 1000.0, 0.01, "or_greater") var weight: float = 1.0
@export var target_strategy: TargetStrategy = TargetStrategy.RANDOM
@export var allow_status_refresh: bool = false
@export var allow_redundant_effects: bool = false

class_name ExperienceRules
extends Resource

static var _current: ExperienceRules

@export_range(0, 1000000, 1, "or_greater") var experience_per_tier: int
@export_range(0, 1000000, 1, "or_greater") var boss_base_experience: int
@export_range(0, 1000000, 1, "or_greater") var trap_disarm_experience: int
@export_range(0.0, 1.0, 0.01, "or_greater") var level_growth: float
@export_range(0.0, 1.0, 0.01, "or_greater") var danger_multiplier: float


static func current() -> ExperienceRules:
	if _current == null:
		_current = load("res://data/experience_rules.tres") as ExperienceRules
	return _current


func encounter_reward(monsters: Array[MonsterDefinition]) -> int:
	if monsters.is_empty():
		return 0
	var encounter := MonsterCatalog.normalize_legacy_encounter(monsters)
	var members := BattleState.encounter_members(encounter)
	if members.is_empty():
		return 0
	if MonsterCatalog.is_exclusive_encounter(encounter[0]):
		var danger := 0
		for member in members:
			danger += MonsterDangerEvaluator.evaluate(member)
		return _reward(boss_base_experience, encounter[0].level, danger)
	var total := 0
	for member in members:
		var reward := _reward(float(experience_per_tier) * member.tier, member.level, MonsterDangerEvaluator.evaluate(member))
		total += mini(reward, 9223372036854775807 - total)
	return total


func _reward(base: float, level: int, danger: int) -> int:
	var scaled := base * pow(1.0 + level_growth, maxi(level - 1, 0)) if base > 0 else 0.0
	var amount := scaled + danger_multiplier * danger
	if amount >= 9223372036854775807.0:
		return 9223372036854775807
	return maxi(0, roundi(amount))

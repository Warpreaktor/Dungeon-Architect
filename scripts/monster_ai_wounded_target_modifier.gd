class_name MonsterAiWoundedTargetModifier
extends MonsterAiModifier

@export var ability_ids: Array[String] = []
@export_range(0, 100, 1) var maximum_health_percent: int = 100


func modify_targets(context: MonsterAiContext, ability: AbilityDefinition, targets: Array[String]) -> Array[String]:
	if not ability_ids.is_empty() and not ability_ids.has(ability.ability_id):
		return targets
	var wounded: Array[String] = []
	for id in targets:
		var target := context.battle_context.get_participant(id)
		if target != null and target.health < target.max_health and target.health * BattleMath.PERCENT_SCALE <= target.max_health * maximum_health_percent:
			wounded.append(id)
	return wounded if not wounded.is_empty() else targets

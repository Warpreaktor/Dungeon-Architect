class_name MonsterDangerEvaluator
extends RefCounted

const RULES: DungeonRouteDifficultyRules = preload("res://data/dungeon_route_difficulty_rules.tres")


static func evaluate(definition: MonsterDefinition, rules: DungeonRouteDifficultyRules = RULES) -> int:
	if definition == null:
		return 0
	var actor := BattleParticipant.from_monster(definition)
	return roundi(definition.max_health * rules.health_weight + _peak_attack(actor) * rules.attack_weight
		+ actor.effective_defense() * rules.armor_weight + actor.dodge_percent() * rules.dodge_weight)


static func _peak_attack(actor: BattleParticipant) -> float:
	var peak := 0.0
	for ability_id in AbilityCatalog.known_ability_ids(actor):
		var ability := AbilityCatalog.get_ability(ability_id)
		if ability == null or ability.passive:
			continue
		peak = maxf(peak, AbilityExecutor.expected_direct_damage(actor, ability, null, 0))
	return peak

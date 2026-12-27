class_name MonsterDangerEvaluator
extends RefCounted

const RULES: DungeonRouteDifficultyRules = preload("res://data/dungeon_route_difficulty_rules.tres")


static func evaluate(definition: MonsterDefinition, rules: DungeonRouteDifficultyRules = RULES) -> int:
	if definition == null:
		return 0
	var actor := BattleParticipant.from_monster(definition)
	return (definition.max_health * rules.health_weight + _peak_attack(actor) * rules.attack_weight
		+ actor.effective_defense() * rules.armor_weight + actor.dodge_percent() * rules.dodge_weight)


static func _peak_attack(actor: BattleParticipant) -> int:
	var peak := 0
	for ability_id in AbilityCatalog.known_ability_ids(actor):
		var ability := AbilityCatalog.get_ability(ability_id)
		if ability == null or ability.passive:
			continue
		var power := 0
		for effect in ability.effects:
			if effect.kind == AbilityEffectDefinition.Kind.DAMAGE and not effect.equipment_damage_only:
				power += AbilityExecutor.preview_damage(actor, ability, effect, null, 0) * effect.hit_count
		peak = maxi(peak, power)
	return peak

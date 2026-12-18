class_name MonsterAiBondModifier
extends MonsterAiModifier


func modify_targets(context: MonsterAiContext, ability: AbilityDefinition, targets: Array[String]) -> Array[String]:
	var battle := context.battle_context
	var bond := battle.battle_bond
	if bond == null:
		return targets
	if context.actor_id == battle.bond_commander_id and ability.ability_id == bond.command_ability_id:
		var guardian := battle.get_participant(battle.bond_guardian_id)
		if guardian == null or not guardian.is_alive():
			return []
	if context.actor_id == battle.bond_guardian_id and ability.ability_id == bond.protect_ability_id:
		if battle.bond_mounted:
			return []
		if battle.redirects.get(battle.bond_commander_id, "") == battle.bond_guardian_id:
			return []
	return targets

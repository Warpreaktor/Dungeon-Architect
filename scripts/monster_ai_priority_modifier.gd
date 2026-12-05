class_name MonsterAiPriorityModifier
extends MonsterAiModifier

@export var ability_id: String = ""
@export_range(0, 100, 1) var maximum_actor_health_percent: int = 100
@export var resource_id: String = ""
@export var minimum_resource: int = 0
@export_range(0, 100, 1) var maximum_ally_health_percent: int = 100
@export var requires_wounded_ally: bool = false


func before_execute(context: MonsterAiContext, decision: Dictionary) -> Dictionary:
	var actor := context.battle_context.get_participant(context.actor_id)
	if actor == null or not _health_at_most(actor, maximum_actor_health_percent):
		return decision
	if not resource_id.is_empty():
		if resource_id == "energy" and not actor.energy_enabled:
			return decision
		var amount: int = actor.current_energy() if resource_id == "energy" else int(actor.resource_amounts.get(resource_id, 0))
		if amount < minimum_resource:
			return decision
	var ability := AbilityCatalog.get_ability(ability_id)
	if ability == null or not AbilityCatalog.can_prepare(actor, ability_id):
		return decision
	var wounded: Array[String] = []
	if requires_wounded_ally:
		for id in context.battle_context.participants:
			var ally := context.battle_context.get_participant(str(id))
			if ally != null and ally != actor and ally.is_alive() and ally.team_id == actor.team_id and ally.health < ally.max_health and _health_at_most(ally, maximum_ally_health_percent):
				wounded.append(ally.participant_id)
		if wounded.is_empty():
			return decision
	var restrict_targets := requires_wounded_ally and ability.target in [AbilityDefinition.Target.ALLY, AbilityDefinition.Target.FRIENDLY]
	if not restrict_targets:
		wounded.clear()
	var preferred := MonsterAiPlanner.decision_for_ability(context, ability_id, wounded)
	return decision if preferred.is_empty() else preferred


static func _health_at_most(actor: BattleParticipant, percent: int) -> bool:
	return actor.max_health > 0 and actor.health * BattleMath.PERCENT_SCALE <= actor.max_health * percent

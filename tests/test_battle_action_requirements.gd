extends SceneTree


func _initialize() -> void:
	_test_action_validation_and_payment()
	_test_active_block()
	quit()


func _fighter(id: String, team: String) -> BattleParticipant:
	var actor := BattleParticipant.new()
	actor.participant_id = id
	actor.team_id = team
	actor.max_health = 100
	actor._base_max_health = actor.max_health
	actor.health = actor.max_health
	return actor


func _test_action_validation_and_payment() -> void:
	var actor := _fighter("hero", "heroes")
	var enemy := _fighter("enemy", "enemies")
	var context := BattleContext.new({actor.participant_id: actor, enemy.participant_id: enemy})
	var ability := AbilityDefinition.new()
	ability.ability_id = "test_paid_action"
	ability.display_name = "Test action"
	ability.target = AbilityDefinition.Target.SELF
	ability.resource_costs = {"focus": 4, "charge": 3}
	var requirement := AbilityRequirementDefinition.new()
	requirement.min_health_percent = 40
	ability.requirements = [requirement]
	var heal := AbilityEffectDefinition.new()
	heal.kind = AbilityEffectDefinition.Kind.HEAL
	heal.recipient = AbilityEffectDefinition.Recipient.SELF
	heal.amount = 7
	var block := AbilityEffectDefinition.new()
	block.kind = AbilityEffectDefinition.Kind.BLOCK
	block.recipient = AbilityEffectDefinition.Recipient.SELF
	block.amount = 9
	block.block_attack_bonus_percent = 13
	ability.effects = [heal, block]
	actor.health = 60
	actor.resource_amounts = {"focus": 6, "charge": 5}
	_assert_rejected(context, actor, enemy, ability, actor.participant_id)
	actor.personal_ability_ids.append(ability.ability_id)
	_assert_rejected(context, actor, enemy, ability, enemy.participant_id)
	actor.health = 30
	_assert_rejected(context, actor, enemy, ability, actor.participant_id)
	actor.health = 60
	actor.resource_amounts["charge"] = 2
	_assert_rejected(context, actor, enemy, ability, actor.participant_id)
	actor.resource_amounts["charge"] = 5
	block.amount = -1
	_assert_rejected(context, actor, enemy, ability, actor.participant_id)
	block.amount = 9
	ability.resource_costs["charge"] = -1
	_assert_rejected(context, actor, enemy, ability, actor.participant_id)
	ability.resource_costs["charge"] = 3

	var health_before := actor.health
	var expected_block := actor.preview_block_armor(block.amount)
	var outcome := AbilityExecutor.execute_definition(context, actor.participant_id, actor.participant_id, ability)
	assert(outcome.success)
	assert(actor.resource_amounts == {"focus": 2, "charge": 2})
	assert(actor.health == health_before + heal.amount)
	assert(actor.block_armor == expected_block)
	assert(actor.block_attack_bonus_percent == block.block_attack_bonus_percent)
	var spent: Dictionary = {}
	for event in outcome.events:
		if event.type == "resource_spent":
			assert(not spent.has(event.resource_id))
			spent[event.resource_id] = event.amount
	assert(spent == ability.resource_costs)
	_assert_rejected(context, actor, enemy, ability, actor.participant_id)


func _assert_rejected(context: BattleContext, actor: BattleParticipant, enemy: BattleParticipant, ability: AbilityDefinition, target_id: String) -> void:
	var before: Array = [actor.health, enemy.health, actor.resource_amounts.duplicate(true), actor.block_armor, actor.block_attack_bonus_percent, actor.statuses.duplicate(true), actor.energy_cooldowns.duplicate(true)]
	var outcome := AbilityExecutor.execute_definition(context, actor.participant_id, target_id, ability)
	assert(not outcome.success and outcome.events.is_empty())
	assert(before == [actor.health, enemy.health, actor.resource_amounts, actor.block_armor, actor.block_attack_bonus_percent, actor.statuses, actor.energy_cooldowns])


func _test_active_block() -> void:
	var attacker := _fighter("enemy", "enemies")
	var defender := _fighter("hero", "heroes")
	defender.defense = 3
	defender.prepare_block(7, 0)
	var block := defender.block_armor
	var armor := BattleMath.passive_armor_absorption(defender.max_health, defender.effective_defense())
	var raw := armor + block + 1
	var before := defender.health
	var impact := AbilityExecutor.apply_damage(attacker, defender, raw)
	assert(impact.armor_absorbed == armor)
	assert(impact.block_absorbed == block)
	assert(impact.damage == raw - armor - block)
	assert(defender.health == before - impact.damage)
	assert(defender.block_armor == 0)
	var next := AbilityExecutor.apply_damage(attacker, defender, raw)
	assert(next.block_absorbed == 0)
	assert(next.damage == raw - armor)
	defender.defense = 5
	assert(AbilityExecutor.apply_damage(attacker, defender, 20).damage == 15)
	defender.defense = 10
	assert(AbilityExecutor.apply_damage(attacker, defender, 20).damage == 10)
	defender.defense = 100
	var armor_only := AbilityExecutor.apply_damage(attacker, defender, 20)
	assert(armor_only.armor_absorbed == 16 and armor_only.damage == 4 and armor_only.block_absorbed == 0)
	var pierced := AbilityExecutor.apply_damage(attacker, defender, 20, "", null, 0.5)
	assert(pierced.armor_absorbed == 10 and pierced.damage == 10)
	assert(AbilityExecutor.apply_damage(attacker, defender, 1).damage == 1)

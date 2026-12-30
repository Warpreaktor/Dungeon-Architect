extends SceneTree

const ID := "lost_spirit_memory_absorption"
const HERO_CARD := "varg_wolf_lunge"
const HERO_CARD_2 := "varg_cut_tendons"


func _initialize() -> void:
	call_deferred("_run")


func _hero(id: String) -> BattleParticipant:
	var hero := BattleParticipant.new()
	hero.participant_id = id
	hero.team_id = "heroes"
	hero.health = 100
	hero.max_health = 100
	hero.action_slot_capacity = 3
	hero.personal_ability_ids = [HERO_CARD, HERO_CARD_2]
	hero.action_chain = [HERO_CARD, "", HERO_CARD_2]
	return hero


func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())

	var effect := ability.effects[0]
	assert(effect.blocks_random_active_slot and effect.battle_only and effect.full_owner_turns)
	var definition := MonsterCatalog.definition("lost_spirit")
	assert(definition.personal_ability_ids.has(ID) and definition.basic_ability_id != ID)
	var enemy := BattleParticipant.from_monster(definition)
	enemy.participant_id = "enemy"
	enemy.team_id = "enemies"
	enemy.accuracy_bonus = 1000
	var first := _hero("hero")
	var second := _hero("hero_2")
	var empty := _hero("hero_3")
	empty.action_chain.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 25
	var context := BattleContext.new({"enemy": enemy, "hero": first, "hero_2": second, "hero_3": empty}, rng, 1)
	var initial_chain := first.action_chain.duplicate()
	first.block_armor = 6
	var result := AbilityExecutor.execute(context, "enemy", "hero", ID)
	assert(result.success and result.events[0].status_applied)
	assert(first.statuses.has("oblivion") and first.statuses.oblivion.ticks == effect.duration_ticks)
	var blocked := str(first.statuses.oblivion.blocked_ability_id)
	assert(blocked in [HERO_CARD, HERO_CARD_2] and first.action_chain == initial_chain)
	assert(not AbilityCatalog.round_hero_unavailable_reason(first, blocked).is_empty())
	assert(not AbilityExecutor.execute(context, "hero", "enemy", blocked).success)
	assert(AbilityCatalog.round_hero_ability_ids(first).size() == 2)
	assert(first.health == 100 and first.block_armor == 6)
	assert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability) == ["hero_2"])
	var ai := MonsterAiContext.new(context, "enemy", 1, 1, definition)
	assert(MonsterAiPlanner.decision_for_ability(ai, ID).target_id == "hero_2")
	assert(second.apply_status(effect, 1, "enemy", 1, rng))
	assert(MonsterAiPlanner.decision_for_ability(ai, ID).is_empty())
	var fallback_definition := definition.duplicate() as MonsterDefinition
	fallback_definition.ai_policy = MonsterAiPolicy.new()
	for card_id in definition.personal_ability_ids:
		var rule := MonsterAiAbilityRule.new()
		rule.ability_id = card_id
		rule.weight = 1.0 if card_id == ID else 0.0
		fallback_definition.ai_policy.ability_rules.append(rule)
	assert(MonsterAiPlanner.choose_round_action(fallback_definition, context, "enemy").ability_id == definition.basic_ability_id)
	var result2 := AbilityExecutor.execute(context, "enemy", "hero_3", ID)
	assert(result2.success and empty.statuses.is_empty() and not result2.events[0].get("status_applied", false))
	var observed: Dictionary = {}
	for seed_value in range(32):
		rng.seed = seed_value
		assert(AbilityExecutor.execute(context, "enemy", "hero", ID).success)
		observed[first.statuses.oblivion.blocked_ability_id] = true
		assert(first.statuses.oblivion.stacks == 1 and first.statuses.oblivion.ticks == effect.duration_ticks)
	assert(observed.size() == 2)
	assert(first.advance_status_clock(AbilityEffectDefinition.Clock.OWNER_PHASE, 1).is_empty())
	assert(first.advance_status_clock(AbilityEffectDefinition.Clock.OWNER_PHASE, 2).has("oblivion"))
	assert(not first.statuses.has("oblivion"))
	enemy.accuracy_bonus = -1000
	assert(AbilityExecutor.execute(context, "enemy", "hero", ID).events[0].dodged)
	assert(first.statuses.is_empty())
	var prepared := HeroState.new(HeroCatalog.get_hero("varg"))
	prepared.agility = 100
	assert(prepared.save_action_slots([HERO_CARD, ""]))
	var combat := CombatSession.new(definition, prepared, null, 25)
	var state := combat.battle_state
	assert(state.start_round_combat().success)
	assert(state.prepare_next_round() == "hero")
	var actual_hero := state.get_hero()
	assert(actual_hero.apply_status(effect, 0, "enemy", 0, state.rng))
	assert(not AbilityCatalog.has_round_action(actual_hero, state.create_context()))
	combat.sync_hero_results()
	assert(not prepared.overworld_statuses.has("oblivion"))
	assert(not state.run_round_turn("enemy", HERO_CARD).success)
	assert(state.skip_round_turn().success and not actual_hero.statuses.has("oblivion"))
	assert(actual_hero.action_chain.has(HERO_CARD))
	print("Memory absorption: hit, miss, refresh, AI, expiry OK")
	quit()

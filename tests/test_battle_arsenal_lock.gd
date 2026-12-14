extends SceneTree

const UnlockedHeroFixture = preload("res://tests/support/unlocked_hero_fixture.gd")


func _initialize() -> void:
	var hero := HeroState.new(UnlockedHeroFixture.definition(HeroCatalog.DEFAULT_HERO_ID))
	var fixture := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 112233)
	var candidates: Array[String] = []
	for id in hero.definition.personal_ability_ids:
		if hero.can_select_action(id) and AbilityCatalog.can_prepare(fixture.get_hero(), id) and not fixture.create_context().target_ids(fixture.hero_id, AbilityCatalog.get_ability(id)).is_empty():
			candidates.append(id)
	assert(candidates.size() >= 2)
	var selected: Array[String] = []
	selected.resize(hero.action_slot_capacity())
	selected.fill("")
	selected[0] = candidates[0]
	var replacement: Array[String] = selected.duplicate()
	replacement[0] = candidates[1]
	assert(hero.save_action_slots(selected))
	var battle := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 112233)
	var actor := battle.get_hero()
	actor.agility = battle.get_enemy().effective_agility() + 1
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == battle.hero_id)
	assert(actor.action_chain == selected)
	assert(AbilityCatalog.round_hero_ability_ids(actor) == [selected[0]])
	assert(not battle.configure_hero_chain(replacement).success)
	assert(actor.action_chain == selected)

	assert(hero.save_action_slots(replacement))
	assert(actor.action_chain == selected)
	var ability := AbilityCatalog.get_ability(replacement[0])
	assert(AbilityCatalog.can_prepare(actor, ability.ability_id))
	var targets := battle.create_context().target_ids(battle.hero_id, ability)
	assert(not targets.is_empty())
	var before: Array = [battle.round_turn_count, battle.events.size(), actor.health, actor.resource_amounts.duplicate(true), battle.get_enemy().health]
	assert(not battle.run_round_turn(targets[0], ability.ability_id).success)
	assert(not battle.execute_ability(battle.hero_id, targets[0], ability.ability_id).success)
	assert(not battle.execute_definition(battle.hero_id, targets[0], ability).success)
	assert(before == [battle.round_turn_count, battle.events.size(), actor.health, actor.resource_amounts, battle.get_enemy().health])
	assert(battle.skip_round_turn().success)
	assert(actor.action_chain == selected)

	var next := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 112233)
	assert(AbilityCatalog.round_hero_ability_ids(next.get_hero()) == [replacement[0]])
	next.get_hero().agility = next.get_enemy().effective_agility() + 1
	assert(next.start_round_combat().success)
	assert(next.prepare_next_round() == next.hero_id)
	var next_targets := next.create_context().target_ids(next.hero_id, ability)
	assert(not next_targets.is_empty())
	assert(next.run_round_turn(next_targets[0], ability.ability_id).success)
	quit()

extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(AbilityCatalog.validate_catalog().is_empty())
	assert(AbilityCatalog.get_ability("rest") == null)
	assert(AbilityCatalog.get_ability("wait") == null)
	for id in HeroCatalog.list_ids():
		_test_hero(id)
	_test_monster_fallback()
	_test_effects_and_bounds()
	_test_persistence()
	print("DA-10.13.5: energy action costs and persistence OK")
	quit()


func _enemy() -> BattleParticipant:
	var enemy := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	enemy.health = 1000
	enemy.max_health = 1000
	enemy._base_max_health = 1000
	enemy.base_dodge_percent = 0
	enemy.agility = 0
	return enemy


func _context(actor: BattleParticipant, enemy: BattleParticipant) -> BattleContext:
	var rng := RandomNumberGenerator.new()
	rng.seed = 105
	return BattleContext.new({"hero": actor, "enemy": enemy}, rng)


func _test_hero(id: String) -> void:
	var definition := HeroCatalog.get_hero(id)
	var hero := HeroState.new(definition)
	if id in ["volcha", "petushan"]:
		assert(hero.equip_item(ItemCatalog.get_item("dagger")))
	var actor := BattleParticipant.from_hero(hero)
	actor.action_chain = hero.get_saved_action_slots()
	var target := _enemy()
	var context := _context(actor, target)
	var special_id := definition.personal_ability_ids[0]
	var special := AbilityCatalog.get_ability(special_id)
	assert(special.resource_cost("energy") == 1)
	assert(AbilityCatalog.round_hero_ability_ids(actor).has(special_id))
	for index in definition.personal_ability_ids.size():
		assert(AbilityCatalog.is_personal_ability_locked(actor, definition.personal_ability_ids[index]) == (index >= definition.unlocked_personal_ability_count))
	var full_stats := CharacterStats.participant_values(actor)
	var full_hero_stats := CharacterStats.hero_values(hero)
	var full_damage := AbilityExecutor.preview_damage(actor, special, special.effects[0], target)
	actor.change_energy(1 - actor.current_energy())
	assert(not AbilityExecutor.execute(context, "hero", "hero", special_id).success)
	assert(actor.current_energy() == 1)
	var outcome := AbilityExecutor.execute(context, "hero", "enemy", special_id)
	assert(outcome.success and actor.current_energy() == 0)
	var costs: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.type == "resource_spent")
	assert(costs.size() == 1 and costs[0].amount == 1 and costs[0].remaining == 0)
	assert(not AbilityExecutor.execute(context, "hero", "enemy", special_id).success)
	assert(AbilityCatalog.round_hero_unavailable_reason(actor, special_id).contains("Энергии"))
	assert(CharacterStats.participant_values(actor) == full_stats)
	assert(AbilityExecutor.preview_damage(actor, special, special.effects[0], target) == full_damage)
	var basic_id := AbilityCatalog.equipped_weapon_ability_id(actor)
	if basic_id.is_empty():
		basic_id = AbilityCatalog.UNARMED_ABILITY_ID
	var basic := AbilityCatalog.get_ability(basic_id)
	assert(basic.resource_cost("energy") == 0)
	assert(BattleAbilityTooltip.describe(basic, actor).contains("Стоимость: 0 Энергии"))
	assert(BattleAbilityTooltip.describe(special, actor).contains("Стоимость: 1 Энергии"))
	assert(AbilityCatalog.round_hero_unavailable_reason(actor, basic_id).is_empty())
	var free_attack := AbilityExecutor.execute(context, "hero", "enemy", basic_id)
	assert(free_attack.success and actor.current_energy() == 0)
	assert(not free_attack.events.any(func(event: Dictionary) -> bool: return event.type == "resource_spent"))
	var hp_before := actor.health
	EnergyAbilityResolver.at_turn_end(actor)
	EnergyAbilityResolver.at_turn_start(context, actor)
	actor.end_phase()
	assert(actor.current_energy() == 0 and actor.health == hp_before)
	actor.commit_hero_result(hero)
	assert(hero.energy == 0 and CharacterStats.hero_values(hero) == full_hero_stats)
	assert(BattleParticipant.from_hero(hero).current_energy() == 0)


func _test_monster_fallback() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
	hero.agility = 100
	hero.energy = 0
	var battle := BattleState.begin(MonsterCatalog.get_monster("skeleton"), hero, 105)
	var enemy := battle.get_enemy()
	enemy.health = 1000
	enemy.max_health = 1000
	enemy._base_max_health = 1000
	enemy.action_chain = ["skeleton_bone_ram"]
	enemy.resource_amounts["energy"] = 0
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == "hero")
	assert(not battle.run_round_turn().success)
	assert(battle.run_round_turn("enemy", "basic_strike").success)
	var result := battle.run_round_turn()
	assert(result.success and enemy.current_energy() == 0)
	assert(result.events.any(func(e: Dictionary) -> bool: return e.type == "action_start" and e.actor_id == "enemy" and AbilityCatalog.get_ability(e.ability_id).resource_cost("energy", enemy) == 0))
	assert(not result.events.any(func(e: Dictionary) -> bool: return e.type == "turn_skipped"))
	var spirit := BattleState.begin(MonsterCatalog.get_monster("lost_spirit"), hero, 105)
	assert(not spirit.get_enemy().action_chain.has("wait"))
	var exhausted := MonsterDefinition.new()
	exhausted.personal_ability_ids = ["skeleton_bone_ram"]
	exhausted.guaranteed_card_ids = ["skeleton_bone_ram"]
	var fallback := BattleState.begin(exhausted, hero, 105)
	assert(fallback.get_enemy().action_chain == ["skeleton_bone_ram"])


func _test_effects_and_bounds() -> void:
	var definition := HeroCatalog.get_hero("luma").duplicate() as HeroDefinition
	definition.unlocked_personal_ability_count = definition.personal_ability_ids.size()
	var actor := BattleParticipant.from_hero(HeroState.new(definition))
	var enemy := _enemy()
	var context := _context(actor, enemy)
	actor.change_energy(-999)
	assert(actor.current_energy() == 0)
	actor.change_energy(999)
	assert(actor.current_energy() == actor.max_energy)
	actor.change_energy(-10)
	enemy.resource_amounts["energy"] = 1
	actor.accuracy_bonus = 100
	var result := AbilityExecutor.execute(context, "hero", "enemy", "luma_star_devourer")
	assert(not result.success and enemy.current_energy() == 1 and actor.current_energy() == actor.max_energy - 10)
	assert(not context.target_error("hero", "enemy", AbilityCatalog.get_ability("luma_star_devourer")).is_empty())
	assert(AbilityCatalog.get_ability("luma_star_spear").resource_cost("energy") == 6)
	var invalid := AbilityCatalog.get_ability("basic_strike").duplicate() as AbilityDefinition
	invalid.resource_costs = {"energy": -1}
	assert(not invalid.validation_error().is_empty())
	var before := actor.current_energy()
	assert(not AbilityExecutor.execute_definition(context, "hero", "enemy", invalid).success)
	assert(actor.current_energy() == before)
	var source := HeroState.new(definition)
	var snapshot := source.to_snapshot()
	snapshot.energy = -5
	snapshot.learned_ability_ids = ["rest", "wait"]
	var migrated := HeroState.from_snapshot(snapshot)
	assert(migrated != null and migrated.energy == 0 and migrated.learned_ability_ids.is_empty())


func _test_persistence() -> void:
	var first := DungeonMap.create_blank(8, 8)
	first.map_id = "energy_first"
	assert(first.place_entity("player_spawn", 2, 2))
	var second := DungeonMap.create_blank(8, 8)
	second.map_id = "energy_second"
	assert(second.place_entity("player_spawn", 2, 2))
	assert(first.place_entity("stairs_down", 3, 2))
	for entity in first.entities_at(3, 2):
		if entity.type == "stairs_down":
			assert(first.set_exit_target(entity.id, second.map_id))
	var session := GameSession.start_for_party(first, ["volcha", "petushan", "luma", "burolom"])
	var expected: Array[int] = [1, 1, 3, 4]
	for index in session.party.size():
		session.party[index].energy = expected[index]
	session.party[0].agility = 100
	assert(session._receive_item("dagger", 1) == 1)
	if session.hero.equipped_weapon_id != "dagger":
		assert(session.equip_item("dagger"))
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), session.hero, null, 105, session.party)
	assert(combat.prepare_round_combat().success)
	assert(combat.battle_state.prepare_next_round() == "hero")
	assert(combat.play_round_turn("enemy", "volcha_wolf_lunge").success)
	expected[0] = 0
	assert(session.party[0].energy == expected[0])
	combat.sync_hero_results()
	assert(session.move_by(1, 0))
	assert(session.enter_map(second))
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {first.map_id: first, second.map_id: second})
	assert(restored != null)
	for index in expected.size():
		assert(restored.party[index].energy == expected[index])

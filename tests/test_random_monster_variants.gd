extends SceneTree

const IDS := ["giant_crab", "hunter", "lobar"]


func _initialize() -> void:
	call_deferred("_run")


func _signature(definition: MonsterDefinition) -> Array:
	return [definition.personal_ability_ids.duplicate(), definition.max_health, definition.strength, definition.agility]


func _actor_signature(actor: BattleParticipant) -> Array:
	return [actor.personal_ability_ids.duplicate(), actor.max_health, actor.strength, actor.agility]


func _test_rolls() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
	var hero_ids := {}
	for id in HeroCatalog.list_ids():
		for ability in HeroCatalog.get_hero(id).personal_ability_ids:
			hero_ids[ability] = true
	for id in IDS:
		var source := MonsterCatalog.definition(id)
		var before := _signature(source)
		var observed := {}
		var basic := {}
		var borrowed_hero := false
		var limits := MonsterVariantFactory.bounds(source)
		for seed_value in range(96):
			var state := BattleState.begin(source, hero, seed_value)
			var actor := state.get_enemy()
			var variant := state.enemy_definition
			var cards := actor.personal_ability_ids
			assert(cards.size() == 2 and cards[0] != cards[1])
			assert(cards[0] in ["skeleton_rusty_slash", "fallen_hero_dead_strike", "basic_strike"])
			assert(AbilityCatalog.known_ability_ids(actor) == cards and actor.action_chain == cards)
			for card in cards:
				assert(AbilityCatalog.can_prepare(actor, card), card)
			assert(_actor_signature(actor) == _signature(variant))
			assert(actor.max_health >= limits.min_health and actor.max_health <= limits.max_health)
			assert(actor.strength >= limits.min_strength and actor.strength <= limits.max_strength)
			assert(_actor_signature(BattleState.begin(source, hero, seed_value).get_enemy()) == _actor_signature(actor))
			var decision := MonsterAiPlanner.choose_round_action(variant, state.create_context(), actor.participant_id)
			assert(not decision.is_empty() and cards.has(decision.ability_id))
			assert(state.execute_ability(actor.participant_id, decision.target_id, decision.ability_id).success)
			observed[str(cards)] = true
			basic[cards[0]] = true
			borrowed_hero = borrowed_hero or hero_ids.has(cards[1])
		assert(observed.size() > 5 and basic.size() == 3 and borrowed_hero)
		assert(_signature(source) == before)
		print(id, ": ", observed.size(), " loadouts; HP ", limits.min_health, "–", limits.max_health)


func _test_tiers() -> void:
	var profile := AdventureProfile.default_profile()
	for difficulty in profile.difficulty_settings.profiles:
		for i in range(profile.progression_profile.tiers.size()):
			var settings: Dictionary = profile.progression_profile.tiers[i].configuration(difficulty).random_population.parameters.settings
			for index in range(IDS.size()):
				assert(settings.monster_weights.has(IDS[index]) == (i >= index + 3))


func _test_persistence() -> void:
	var dungeon := DungeonMap.create_blank(12, 12)
	dungeon.map_id = "random_monster_variants"
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "giant_crab", "monster_ids": ["hunter", "lobar"]}, "variant_party"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 6742
	var session := GameSession.start_for(dungeon, "volcha", false, rng)
	assert(session != null)
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_encounter())
	var battle := session.active_combat.battle_state
	var expected := []
	for id in battle.enemy_ids():
		expected.append(_actor_signature(battle.get_participant(id)))
	assert(session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE)).accepted)
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {dungeon.map_id: dungeon})
	assert(restored != null and restored.active_combat != null)
	var restored_battle := restored.active_combat.battle_state
	for i in range(restored_battle.enemy_ids().size()):
		assert(_actor_signature(restored_battle.get_participant(restored_battle.enemy_ids()[i])) == expected[i])
	assert(restored_battle.rng.state == battle.rng.state)
	assert(restored_battle.enemy_definition.personal_ability_ids == battle.enemy_definition.personal_ability_ids)
	assert(restored.pending_monster_definitions()[0].personal_ability_ids == expected[0][0])


func _run() -> void:
	_test_rolls()
	_test_tiers()
	_test_persistence()
	print("Random monster variants: seeded loadouts, inherited stats, tier gates and checkpoint OK")
	quit()

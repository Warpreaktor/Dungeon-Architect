extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var definition := MonsterCatalog.definition("skeleton")
	var expected: Array[String] = ["skeleton_rusty_slash", "skeleton_bone_kick", "skeleton_grave_stare"]
	assert(definition.personal_ability_ids == expected)
	assert(definition.basic_ability_id == expected[0])
	assert(definition.action_slot_capacity() == 2)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var observed: Dictionary = {}
	var mixed_groups := 0
	for seed_value in range(96):
		var enemies: Array[MonsterDefinition] = [definition, definition, definition]
		var state := BattleState.begin_for_encounter(enemies, [hero], seed_value)
		var replay := BattleState.begin_for_encounter(enemies, [hero], seed_value)
		var group: Dictionary = {}
		for id in state.enemy_ids():
			var actor := state.get_participant(id)
			var cards := AbilityCatalog.known_ability_ids(actor)
			assert(actor.action_slot_capacity == 2)
			assert(cards.size() == 2 and cards[0] == expected[0] and cards[1] in expected.slice(1))
			assert(actor.action_chain == cards)
			assert(actor.personal_armament_state().definition == definition.personal_armament)
			assert(cards == AbilityCatalog.known_ability_ids(replay.get_participant(id)))
			observed[cards[1]] = true
			group[cards[1]] = true
			for turn in range(12):
				var decision := MonsterAiPlanner.choose_round_action(definition, state.create_context(), id)
				assert(not decision.is_empty() and cards.has(decision.ability_id))
			for unselected in expected:
				assert(AbilityCatalog.can_prepare(actor, unselected) == cards.has(unselected))
		assert(state.get_participant(state.enemy_ids()[0]).personal_armament_state() != state.get_participant(state.enemy_ids()[1]).personal_armament_state())
		if group.size() > 1:
			mixed_groups += 1
		assert(definition.personal_ability_ids == expected)
	assert(observed.size() == 2 and mixed_groups > 0)
	for removed in ["skeleton_bone_ram", "skeleton_bony_grip", "skeleton_dead_grip"]:
		assert(AbilityCatalog.get_ability(removed) == null)
	var actor := BattleState.begin(definition, hero, 42).get_enemy()
	var icons := BattleAttackIcons.new()
	root.add_child(icons)
	icons.configure(actor)
	assert(icons._ability_ids == actor.personal_ability_ids)
	icons.queue_free()
	for id in MonsterCatalog.list_ids():
		var monster := MonsterCatalog.definition(id)
		assert(not monster.basic_ability_id.is_empty())
		assert(monster.personal_ability_ids.has(monster.basic_ability_id))
		if not monster.uses_tiered_loadout():
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = 13
		var participant := BattleParticipant.from_monster(monster)
		var cards := MonsterCardDraw.draw(monster, participant, rng)
		assert(participant.action_slot_capacity == monster.tier + 1)
		assert(cards.size() == mini(monster.personal_ability_ids.size(), participant.action_slot_capacity))
		assert(cards[0] == monster.basic_ability_id)
		for card in cards:
			assert(monster.personal_ability_ids.has(card) and cards.count(card) == 1)
	var spirit_definition := MonsterCatalog.definition("lost_spirit")
	assert(spirit_definition.personal_ability_ids.has("otherworldly_wail"))
	assert(spirit_definition.personal_ability_ids.has("lost_spirit_memory_absorption"))
	assert(spirit_definition.personal_ability_ids.has("lost_spirit_dispersion"))
	var spirit := BattleState.begin(spirit_definition, hero, 42).get_enemy()
	assert(spirit.action_slot_capacity == 4 and spirit.personal_ability_ids.size() == 4)
	assert(spirit.personal_ability_ids[0] == "lost_spirit_energy_beam")
	_test_spirit_expanded_pool()
	_test_spirit_checkpoint()
	var fallen := BattleState.begin(MonsterCatalog.definition("fallen_hero"), hero, 42).get_enemy()
	assert(fallen.action_slot_capacity == 3 and fallen.personal_ability_ids.size() == 3)
	print("Monster loadout: independent seeded draws, tier slots, AI and partial pools OK")
	quit()


func _test_spirit_expanded_pool() -> void:
	var definition := MonsterCatalog.definition("lost_spirit")
	var participant := BattleParticipant.from_monster(definition)
	var rng := RandomNumberGenerator.new()
	var observed: Dictionary = {}
	for seed_value in range(32):
		rng.seed = seed_value
		var cards := MonsterCardDraw.draw(definition, participant, rng)
		assert(cards.size() == 4 and cards[0] == definition.basic_ability_id)
		for card in cards:
			assert(cards.count(card) == 1 and definition.personal_ability_ids.has(card))
			observed[card] = true
	assert(observed.size() == definition.personal_ability_ids.size())


func _test_spirit_checkpoint() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	dungeon.map_id = "spirit_checkpoint"
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "lost_spirit"}))
	var session := GameSession.start_for(dungeon, "varg")
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_encounter())
	var checkpoint: Dictionary = JSON.to_native(BattleCheckpoint.encode(session.active_combat), false)
	var entry: Dictionary = checkpoint.actors.enemy
	var legacy: Array[String] = ["monster_weapon_sword", "guard"]
	entry.fields["equipped_weapon_id"] = "sword"
	entry.fields["equipped_shield_id"] = "shield"
	entry.fields["last_shield_blocked"] = 0
	entry.fields["last_shield_broken"] = ""
	entry.fields.personal_ability_ids = legacy.duplicate()
	entry.fields.action_chain = legacy.duplicate()
	entry.runtime.initial_chain = legacy.duplicate()
	var restored := BattleCheckpoint.restore(JSON.from_native(checkpoint), session)
	assert(restored != null)
	var actor := restored.battle_state.get_enemy()
	assert(actor.personal_ability_ids.size() == 4 and actor.personal_ability_ids[0] == "lost_spirit_energy_beam")
	assert(actor.personal_ability_ids.has("guard"))
	for id in actor.personal_ability_ids:
		assert(MonsterCatalog.definition("lost_spirit").personal_ability_ids.has(id) and actor.personal_ability_ids.count(id) == 1)
	assert(actor.action_chain == actor.personal_ability_ids)
	assert(restored.battle_state._runtime_for("enemy").initial_chain == actor.action_chain)

	var current: Dictionary = JSON.to_native(BattleCheckpoint.encode(restored), false)
	for key in ["equipped_weapon_id", "equipped_shield_id", "last_shield_blocked", "last_shield_broken"]:
		assert(not current.actors.enemy.fields.has(key))
	assert(BattleCheckpoint.restore(JSON.from_native(current), session) != null)

extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var definition := MonsterCatalog.definition("skeleton")
	var expected: Array[String] = ["skeleton_rusty_slash", "skeleton_bone_kick", "skeleton_grave_stare"]
	assert(definition.personal_ability_ids == expected)
	assert(definition.guaranteed_card_ids == expected and definition.random_card_count == 0)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	for seed_value in range(48):
		var state := BattleState.begin(definition, hero, seed_value)
		var actor := state.get_enemy()
		var other := state.add_enemy(definition)
		for participant in [actor, other]:
			assert(AbilityCatalog.known_ability_ids(participant) == expected)
			assert(participant.action_chain == expected and participant.equipped_weapon_id.is_empty())
			assert(participant.personal_armament_state().definition == definition.personal_armament)
		assert(actor.personal_armament_state() != other.personal_armament_state())
		for _turn in range(12):
			var decision := MonsterAiPlanner.choose_round_action(definition, state.create_context(), actor.participant_id)
			assert(not decision.is_empty() and expected.has(decision.ability_id))
		for removed in ["skeleton_bone_ram", "skeleton_bony_grip", "skeleton_dead_grip"]:
			assert(AbilityCatalog.get_ability(removed) == null)
			assert(not AbilityCatalog.can_prepare(actor, removed))
		assert(definition.personal_ability_ids == expected)
	var icons := BattleAttackIcons.new()
	root.add_child(icons)
	icons.configure(BattleState.begin(definition, hero, 42).get_enemy())
	assert(icons._ability_ids == expected)
	icons.queue_free()
	print("Skeleton loadout: fixed cards, AI and independent personal weapons OK")
	quit()

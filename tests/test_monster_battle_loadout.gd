extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var definition := MonsterCatalog.definition("skeleton").duplicate(true) as MonsterDefinition
	definition.weapon_spawn_chance_percent = 0
	var hero_definition := HeroCatalog.get_hero("volcha").duplicate(true) as HeroDefinition
	hero_definition.max_health = 999
	var hero := HeroState.new(hero_definition)
	var observed: Dictionary = {}
	var independent := false
	var source_pool := definition.personal_ability_ids.duplicate()
	for seed_value in range(48):
		var state := BattleState.begin(definition, hero, seed_value)
		var actor := state.get_enemy()
		var other := state.add_enemy(definition)
		var deck := AbilityCatalog.known_ability_ids(actor)
		assert(deck.size() == 2 and deck[0] == "skeleton_rusty_slash")
		assert(deck == actor.personal_ability_ids and deck == actor.action_chain)
		assert(definition.random_ability_ids().has(deck[1]))
		observed[deck[1]] = true
		independent = independent or deck != AbilityCatalog.known_ability_ids(other)
		assert(AbilityCatalog.known_ability_ids(BattleState.begin(definition, hero, seed_value).get_enemy()) == deck)
		assert(not AbilityCatalog.knows_ability(actor, "basic_strike"))
		for id in source_pool:
			if not deck.has(id):
				assert(not AbilityCatalog.can_prepare(actor, id))
				assert(not state.execute_ability(actor.participant_id, state.hero_id, id).success)
		for _turn in range(12):
			var decision := MonsterAiPlanner.choose_round_action(definition, state.create_context(), actor.participant_id)
			assert(not decision.is_empty() and deck.has(decision.ability_id))
			assert(AbilityCatalog.known_ability_ids(actor) == deck)
		assert(definition.personal_ability_ids == source_pool)
	assert(observed.size() == definition.random_ability_ids().size() and independent)
	definition.guaranteed_card_ids = ["skeleton_rusty_slash", "skeleton_bone_ram"]
	definition.random_card_count = 8
	definition.base_action_slots = 1
	var full := BattleState.begin(definition, hero, 42).get_enemy()
	assert(AbilityCatalog.known_ability_ids(full).size() == source_pool.size())
	definition.random_card_count = 0
	var base := BattleState.begin(definition, hero, 42).get_enemy()
	assert(AbilityCatalog.known_ability_ids(base) == definition.guaranteed_card_ids)
	definition.weapon_spawn_chance_percent = 100
	var armed_state := BattleState.begin(definition, hero, 42)
	var armed := armed_state.get_enemy()
	var weapon := AbilityCatalog.equipped_weapon_ability_id(armed)
	assert(not weapon.is_empty())
	assert(AbilityCatalog.known_ability_ids(armed) == [weapon, "skeleton_bone_ram"])
	assert(not armed_state.execute_ability(armed.participant_id, armed_state.hero_id, "skeleton_rusty_slash").success)
	var item: ItemInstance = armed._equipment.durability_instances()[0]
	ItemDurabilityService.set_current(item, ItemCatalog.get_item(item.item_id), 0)
	assert(AbilityCatalog.known_ability_ids(armed) == definition.guaranteed_card_ids)
	for id in MonsterCatalog.list_ids():
		var monster := MonsterCatalog.definition(id)
		for card in monster.base_ability_ids():
			assert(monster.personal_ability_ids.has(card))
	var icons := BattleAttackIcons.new()
	root.add_child(icons)
	icons.configure(base)
	assert(icons._ability_ids == definition.guaranteed_card_ids)
	icons.configure(armed_state.get_hero())
	assert(icons._ability_ids.is_empty())
	icons.queue_free()
	print("Monster battle loadout: independent seeded draws, base cards, limits, AI, execution, weapons and HUD OK")
	quit()

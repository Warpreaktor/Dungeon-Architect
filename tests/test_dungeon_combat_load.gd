extends SceneTree


func _initialize() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
	var sword := ItemInstance.create("load_sword", ItemCatalog.get_item("sword"))
	hero.item_instances[sword.instance_id] = sword
	hero.equipped_instance_ids["main_hand"] = sword.instance_id
	hero.equip_weapon(ItemCatalog.get_item("sword"))
	var before := sword.to_dict()
	var party: Array[HeroState] = [hero]
	var rules := DungeonCombatLoad.RULES.duplicate() as DungeonCombatLoadRules
	rules.samples = 12
	var weak: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton")]
	var group: Array[MonsterDefinition] = [weak[0], weak[0]]
	var strong: Array[MonsterDefinition] = [MonsterCatalog.get_monster("kadavr")]
	var boss: Array[MonsterDefinition] = [MonsterCatalog.get_monster("rabbit_symbiont")]
	var first := DungeonCombatLoad.simulate_encounter(weak, party, 123, rules)
	var second := DungeonCombatLoad.simulate_encounter(group, party, 123, rules)
	var third := DungeonCombatLoad.simulate_encounter(strong, party, 123, rules)
	var fourth := DungeonCombatLoad.simulate_encounter(boss, party, 123, rules)
	print("weak ", first, "\ngroup ", second, "\nstrong ", third, "\nboss ", fourth)
	assert(not first.is_empty() and not second.is_empty() and not third.is_empty() and not fourth.is_empty())
	assert(first == DungeonCombatLoad.simulate_encounter(weak, party, 123, rules))
	assert(first.minimum_damage == weak[0].max_health and second.minimum_damage == 2 * first.minimum_damage)
	assert(third.minimum_damage > second.minimum_damage)
	assert(fourth.enemy_count == BattleState.encounter_members(boss).size() and fourth.enemy_count == 2)
	assert(second.expected.incoming_hp_damage > first.expected.incoming_hp_damage)
	assert(third.expected.incoming_hp_damage > first.expected.incoming_hp_damage)
	for estimate in [first, second, third, fourth]:
		assert(estimate.victories + estimate.defeats + estimate.timeouts == rules.samples)
		assert(estimate.expected.incoming_hp_damage >= 0 and estimate.expected.durability_loss >= 0)
		assert(estimate.expected.incoming_raw_damage >= estimate.expected.incoming_hp_damage)
		assert(estimate.victory_expected.is_empty() == (estimate.victories == 0))
	assert(hero.health == hero.max_health and sword.to_dict() == before and hero.item_instances[sword.instance_id] == sword)
	assert(first.expected.durability_loss > 0 or second.expected.durability_loss > 0)
	_test_map(party, rules)
	_test_key_guards(party, rules)
	_test_party(group, party, rules)
	_test_catalogs(rules)
	_test_core(weak, party, rules)
	_test_limits(weak, party, rules)
	print("Dungeon combat load: OK")
	quit()


func _test_map(party: Array[HeroState], rules: DungeonCombatLoadRules) -> void:
	var dungeon := DungeonMap.create_blank(12, 8)
	for row in dungeon.terrain:
		row.fill("wall")
	for x in range(1, 11):
		dungeon.set_terrain(x, 3, "floor")
	for y in range(1, 3):
		dungeon.set_terrain(5, y, "floor")
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity("monster", 3, 3, {"monster_id": "skeleton"}, "a"))
	assert(dungeon.place_population_monster(["skeleton", "skeleton"], Vector2i(7, 3), "b"))
	assert(dungeon.place_entity("monster", 5, 1, {"monster_id": "kadavr"}, "c"))
	var before := dungeon.to_dict()
	var model := DungeonCombatLoad.create(dungeon, party, 123, rules)
	assert(model != null)
	var route := model.estimate_goal(Vector2i(1, 3), Vector2i(10, 3))
	assert(route.encounter_ids == ["a", "b"] and route.enemy_count == 3)
	var repeat: Array[Vector2i] = [Vector2i(3, 3), Vector2i(7, 3), Vector2i(3, 3)]
	assert(model.estimate_route(repeat).minimum_damage == route.minimum_damage)
	var region: Array[Vector2i] = [Vector2i(5, 1), Vector2i(3, 3)]
	var additional := model.estimate_region(region)
	assert(additional.encounter_count == 2 and additional.minimum_damage > route.minimum_damage)
	assert(additional.encounters_without_victory == 1 and additional.victory_expected.is_empty())
	assert(route.encounters_without_victory == 0 and not route.victory_expected.is_empty())
	assert(model.estimate_region([]).encounter_count == 0)
	assert(model.estimate_encounter("missing").is_empty())
	assert(model.estimate_goal(Vector2i(1, 3), Vector2i(0, 0)).is_empty())
	assert(dungeon.to_dict() == before)
	var previous := model.estimate_encounter("a")
	party[0].health = 1
	assert(model.estimate_encounter("a") == previous)
	party[0].health = party[0].max_health


func _test_core(monsters: Array[MonsterDefinition], party: Array[HeroState], rules: DungeonCombatLoadRules) -> void:
	var single := rules.duplicate() as DungeonCombatLoadRules
	single.samples = 1
	var seed := 93
	var estimate := DungeonCombatLoad.simulate_encounter(monsters, party, seed, single)
	var hero := DungeonCombatLoad._isolated_hero(party[0])
	var members: Array[HeroState] = [hero]
	var combat := CombatSession.for_encounter(monsters, hero, hash([seed, 0]) & 0x7fffffff, members)
	assert(combat.prepare_round_combat().success)
	var state := combat.battle_state
	while not state.is_victory and not state.is_defeat:
		var actor_id := state.prepare_next_round()
		if actor_id.is_empty() or state.round_number > single.maximum_rounds:
			break
		var choice := DungeonCombatLoad._choose_action(state, actor_id) if actor_id in state.hero_ids() else {}
		assert(combat.play_round_turn(choice.get("target", ""), choice.get("ability", "")).success)
	assert(estimate.expected.turns == state.round_turn_count)
	assert(estimate.expected.health_restore_needed == maxi(0, party[0].health - hero.health))
	assert(estimate.victories == int(state.is_victory))


func _test_limits(monsters: Array[MonsterDefinition], party: Array[HeroState], rules: DungeonCombatLoadRules) -> void:
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	assert(DungeonCombatLoad.simulate_encounter(monsters, party, 0, rules, cancellation).is_empty())
	assert(DungeonCombatLoad.simulate_encounter([], party, 0, rules).is_empty())
	assert(DungeonCombatLoad.simulate_encounter(monsters, [], 0, rules).is_empty())
	var short := rules.duplicate() as DungeonCombatLoadRules
	short.maximum_rounds = 1
	var strong: Array[MonsterDefinition] = [MonsterCatalog.get_monster("kadavr")]
	var capped := DungeonCombatLoad.simulate_encounter(strong, party, 0, short)
	assert(capped.timeouts > 0 and capped.expected.rounds <= 1)
	var dead := HeroState.new()
	dead.health = 0
	assert(DungeonCombatLoad.simulate_encounter(monsters, [dead], 0, rules).defeats == rules.samples)


func _test_key_guards(party: Array[HeroState], rules: DungeonCombatLoadRules) -> void:
	var dungeon := DungeonMap.create_blank(12, 8)
	for row in dungeon.terrain:
		row.fill("wall")
	for x in range(1, 11):
		dungeon.set_terrain(x, 3, "floor")
	for y in range(1, 3):
		dungeon.set_terrain(2, y, "floor")
		dungeon.set_terrain(4, y, "floor")
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity("door", 5, 3, {"lock_id": "key"}))
	assert(dungeon.place_entity("monster", 2, 1, {"monster_id": "skeleton"}, "guard"))
	assert(dungeon.set_monster_loot("guard", ["key"]))
	var model := DungeonCombatLoad.create(dungeon, party, 123, rules)
	var start := Vector2i(1, 3)
	var target := Vector2i(10, 3)
	var result := model.estimate_goal(start, target)
	assert(result.encounter_ids == ["guard"] and result.mandatory_key_guard_cells == [Vector2i(2, 1)])
	assert(not result.alternative_key_detours_required)
	assert(model.estimate_goal(start, target, {"key": 1}).encounter_count == 0)
	assert(dungeon.place_entity("monster", 4, 1, {"monster_id": "kadavr"}, "guard_alt"))
	assert(dungeon.set_monster_loot("guard_alt", ["key"]))
	model = DungeonCombatLoad.create(dungeon, party, 123, rules)
	result = model.estimate_goal(start, target)
	assert(result.encounter_count == 0 and result.alternative_key_detours_required and result.victory_expected.is_empty())


func _test_party(monsters: Array[MonsterDefinition], party: Array[HeroState], rules: DungeonCombatLoadRules) -> void:
	var duo := party.duplicate()
	duo.append(HeroState.new(HeroCatalog.get_hero("petushan")))
	var solo := DungeonCombatLoad.simulate_encounter(monsters, party, 123, rules)
	var pair := DungeonCombatLoad.simulate_encounter(monsters, duo, 123, rules)
	assert(pair.minimum_damage == solo.minimum_damage)
	assert(pair.expected.rounds < solo.expected.rounds)
	assert(pair.expected.incoming_hp_damage < solo.expected.incoming_hp_damage)


func _test_catalogs(rules: DungeonCombatLoadRules) -> void:
	var one := rules.duplicate() as DungeonCombatLoadRules
	one.samples = 1
	for hero_id in HeroCatalog.list_ids():
		var hero := HeroState.new(HeroCatalog.get_hero(hero_id))
		var members: Array[HeroState] = [hero]
		for monster_id in MonsterCatalog.list_ids():
			var monster := MonsterCatalog.definition(monster_id)
			var monsters: Array[MonsterDefinition] = [monster]
			if not MonsterCatalog.valid_encounter(monsters):
				continue
			var estimate := DungeonCombatLoad.simulate_encounter(monsters, members, 42, one)
			assert(not estimate.is_empty(), "%s / %s" % [hero_id, monster_id])
			assert(estimate.victories + estimate.defeats + estimate.timeouts == 1)

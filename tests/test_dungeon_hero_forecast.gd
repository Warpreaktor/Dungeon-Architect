extends SceneTree


func _initialize() -> void:
	var rules := DungeonCombatLoad.RULES.duplicate() as DungeonCombatLoadRules
	rules.samples = 12
	var profile := DungeonHeroForecast.PROFILE.duplicate(true) as DungeonHeroForecastProfile
	profile.starting_rewards = [{"item_id": "sword", "quantity": 1}]
	profile.use_combat_buffs = false
	var map := DungeonMap.create_blank(12, 5)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 11):
		map.set_terrain(x, 2, "floor")
	assert(map.place_entity("player_spawn", 1, 2))
	assert(map.place_entity("monster", 3, 2, {"monster_id": "skeleton"}, "first"))
	assert(map.place_population_monster(["skeleton", "skeleton"], Vector2i(7, 2), "second"))
	var route: Array[Vector2i] = []
	for x in range(1, 11):
		route.append(Vector2i(x, 2))
	var stage_rewards := {Vector2i(5, 2): [{"item_id": "greatsword", "quantity": 1}, {"item_id": "potion_health_small", "quantity": 5}]}
	var stages := DungeonHeroForecast.stages_for_route(map, route, stage_rewards)
	assert(stages.size() == 5)
	assert(stages[1].encounter_ids == ["first"] and stages[3].encounter_ids == ["second"])
	assert(stages[2].rewards_after.size() == 2 and stages[2].travel_steps == 2)
	var before := map.to_dict()
	var result := DungeonHeroForecast.forecast(map, stages, null, profile, 19, rules)
	assert(not result.is_empty())
	assert(result == DungeonHeroForecast.forecast(map, stages, null, profile, 19, rules))
	assert(result.initial.heroes.volcha.equipment.main_hand.sword == 1)
	assert(result.stages[1].after.health < result.initial.health)
	assert(result.stages[2].after.heroes.volcha.equipment.main_hand.greatsword == 1.0)
	assert(result.stages[2].after.healing_reserve == 5 * ItemCatalog.get_item("potion_health_small").healing_amount)
	assert(result.stages[3].prepared.health >= result.stages[3].before.health)
	assert(is_equal_approx(result.stages[3].prepared.energy, result.stages[1].after.energy))
	assert(result.stages[3].consumed.get("potion_health_small", 0.0) > 0.0)
	assert(result.stages[3].minimum_damage == 2 * MonsterCatalog.get_monster("skeleton").max_health)
	assert(result.stages[1].after.durability <= result.initial.durability)
	var no_rewards := DungeonHeroForecast.forecast(map, DungeonHeroForecast.stages_for_route(map, route), null, profile, 19, rules)
	assert(result.stages[3].prepared.heroes.volcha.stats.melee_power > no_rewards.stages[2].prepared.heroes.volcha.stats.melee_power)
	assert(result.stages[1].expected_load == no_rewards.stages[1].expected_load)
	assert(result.completion_probability >= no_rewards.completion_probability)
	print("No rewards: ", no_rewards.completion_probability, " / with rewards: ", result.completion_probability)
	print("First fight HP: ", result.stages[1].after.health, " / next prepared HP: ", result.stages[3].prepared.health, " / potions: ", result.stages[3].consumed)
	assert(map.to_dict() == before and stage_rewards[Vector2i(5, 2)][0].item_id == "greatsword")
	_test_source(map, route, profile, rules)
	_test_failure(profile, rules)
	_test_route(map, profile, rules)
	_test_equipment_and_uncertainty(map, profile, rules)
	_test_shared_durability()
	_test_buffs_and_energy(map, profile, rules)
	print("Dungeon hero forecast: OK")
	quit()


func _test_source(map: DungeonMap, route: Array[Vector2i], profile: DungeonHeroForecastProfile, rules: DungeonCombatLoadRules) -> void:
	var hero_ids: Array[String] = ["volcha", "petushan"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var session := GameSession.start_for_party(map, hero_ids, false, rng)
	assert(session != null)
	assert(session._receive_item("sword", 2) == 2)
	assert(session._receive_item("shield", 1) == 1)
	assert(session._receive_item("potion_health_small", 4) == 4)
	session.party[0].health -= 4
	session.party[1].energy = 1
	var before := session.party_state_snapshot()
	var floor_before := session.floor_state_snapshot()
	var result := DungeonHeroForecast.forecast(map, DungeonHeroForecast.stages_for_route(map, route), session, profile, 22, rules)
	assert(not result.is_empty() and result.initial.living_heroes == 2)
	assert(result.initial.heroes.volcha.health == session.party[0].health and result.initial.heroes.petushan.energy == 1)
	assert(result.stages[1].prepared.heroes.petushan.equipment.main_hand.sword == 1.0)
	assert(result.stages[1].consumed.get("potion_health_small", 0.0) > 0.0)
	assert(session.party_state_snapshot() == before and session.floor_state_snapshot() == floor_before)
	assert(result.initial.healing_reserve == 4 * ItemCatalog.get_item("potion_health_small").healing_amount)


func _test_failure(profile: DungeonHeroForecastProfile, rules: DungeonCombatLoadRules) -> void:
	var map := DungeonMap.create_blank(8, 3)
	assert(map.place_entity("player_spawn", 1, 1))
	assert(map.place_entity("monster", 2, 1, {"monster_id": "kadavr"}, "danger"))
	var route: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]
	var rewards := {Vector2i(2, 1): [{"item_id": "gold", "quantity": 10}]}
	var stages := DungeonHeroForecast.stages_for_route(map, route, rewards)
	var result := DungeonHeroForecast.forecast(map, stages, null, profile, 55, rules)
	assert(not result.is_empty() and result.stages[1].defeats == rules.samples)
	assert(result.stages[1].after.is_empty() and result.stages[1].received.is_empty())
	assert(result.stages[2].started == 0 and result.completion_probability == 0.0)
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	assert(DungeonHeroForecast.forecast(map, stages, null, profile, 55, rules, cancellation).is_empty())
	var limited := rules.duplicate() as DungeonCombatLoadRules
	limited.maximum_rounds = 1
	var timed := DungeonHeroForecast.forecast(map, stages, null, profile, 55, limited)
	assert(timed.stages[1].timeouts > 0 and timed.stages[2].started == 0)


func _test_route(map: DungeonMap, profile: DungeonHeroForecastProfile, rules: DungeonCombatLoadRules) -> void:
	var route: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 2), Vector2i(3, 2)]
	var invalid_route: Array[Vector2i] = [Vector2i(1, 2), Vector2i(3, 2)]
	assert(DungeonHeroForecast.stages_for_route(map, invalid_route).is_empty())
	var stages := DungeonHeroForecast.stages_for_route(map, route, {Vector2i(3, 2): [{"item_id": "gold", "quantity": 1}]})
	assert(stages.size() == 3 and stages[1].encounter_ids == ["first"] and stages[2].encounter_ids.is_empty())
	assert(stages[2].rewards_after.is_empty() and stages[2].travel_steps == 2)
	var result := DungeonHeroForecast.forecast(map, stages, null, profile, 22, rules)
	assert(result.stages[2].after.gold == 1.0)
	stages[2].encounter_ids.append("first")
	assert(DungeonHeroForecast.forecast(map, stages, null, profile, 22, rules).is_empty())


func _test_equipment_and_uncertainty(map: DungeonMap, profile: DungeonHeroForecastProfile, rules: DungeonCombatLoadRules) -> void:
	var equipped := profile.duplicate(true) as DungeonHeroForecastProfile
	equipped.starting_rewards = [{"item_id": "greatsword", "quantity": 1}, {"item_id": "sword", "quantity": 1}, {"item_id": "shield", "quantity": 1}]
	var stage := DungeonHeroForecastStage.new("gear", Vector2i(1, 2), 0.0)
	var magical := ItemInstance.create("future_sword", ItemCatalog.get_item("sword"))
	magical.quality_id = "masterwork"
	magical.rarity = ItemInstance.Rarity.MAGIC
	magical.affix_ids = ["edge"]
	magical.modifiers["weapon_damage"] = ItemMagicCatalog.affix("edge").maximum_value
	ItemDurabilityService.initialize(magical, ItemCatalog.get_item("sword"))
	stage.rewards_before = [{"item_id": "sword", "quantity": 1, "instances": [magical.to_dict()]}, {"item_id": "helmet_leather", "quantity": 1, "roll_magic": true}]
	var stages: Array[DungeonHeroForecastStage] = [stage]
	var result := DungeonHeroForecast.forecast(map, stages, null, equipped, 5, rules)
	assert(not result.is_empty())
	assert(result.initial.heroes.volcha.equipment.main_hand.greatsword == 1)
	assert(not result.initial.heroes.volcha.equipment.has("off_hand"))
	assert(result.initial.spare_equipment.sword == 1 and result.initial.spare_equipment.shield == 1)
	assert(not result.stages[0].rewards_resolved and result.stages[0].received.helmet_leather == 1.0)
	assert(result.stages[0].after.heroes.volcha.equipment.head.helmet_leather == 1.0)
	assert(stage.rewards_before[0].instances[0] == magical.to_dict())
	var invalid := profile.duplicate(true) as DungeonHeroForecastProfile
	invalid.hero_ids = ["invalid"]
	assert(DungeonHeroForecast.forecast(map, stages, null, invalid, 5, rules).is_empty())


func _test_shared_durability() -> void:
	var ids: Array[String] = ["volcha", "petushan"]
	var session := GameSession.create_forecast_party(ids)
	assert(session._receive_item("sword", 3) == 3)
	var first := session.party[0]
	var second := session.party[1]
	assert(first.item_instances == second.item_instances)
	var original := DungeonCombatLoad._durability(first)
	assert(original > 0 and DungeonCombatLoad._durability(second) == 0)
	var clone := session.copy_for_forecast()
	var sword := clone.item_instance(clone.equipment_instance_id("main_hand", clone.party[0]))
	ItemDurabilityService.set_current(sword, ItemCatalog.get_item(sword.item_id), 0)
	assert(DungeonCombatLoad._durability(clone.party[0]) == 0 and DungeonCombatLoad._durability(first) == original)


func _test_buffs_and_energy(map: DungeonMap, profile: DungeonHeroForecastProfile, rules: DungeonCombatLoadRules) -> void:
	var equipped := profile.duplicate(true) as DungeonHeroForecastProfile
	equipped.use_combat_buffs = true
	var stage := DungeonHeroForecastStage.new("prepare", Vector2i(3, 2), 0.2)
	stage.encounter_ids = ["first"]
	stage.rewards_before = [{"item_id": "potion_strength_small", "quantity": 1}, {"item_id": "potion_vitality_small", "quantity": 1}]
	var stages: Array[DungeonHeroForecastStage] = [stage]
	var result := DungeonHeroForecast.forecast(map, stages, null, equipped, 99, rules)
	assert(not result.is_empty())
	assert(result.stages[0].consumed.potion_strength_small == 1.0 and result.stages[0].consumed.potion_vitality_small == 1.0)
	assert(result.stages[0].prepared.heroes.volcha.stats.melee_power > result.initial.heroes.volcha.stats.melee_power)
	assert(result.stages[0].prepared.consumables.is_empty())
	assert(result.stages[0].prepared.energy == result.initial.energy)
	assert(result.stages[0].prepared.heroes.volcha.abilities.size() > 0)

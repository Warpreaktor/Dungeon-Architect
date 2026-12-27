extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _rng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var map_ref := DungeonMap.create_blank(size.x, size.y)
	map_ref.map_id = id
	assert(map_ref.place_entity("player_spawn", 2, 2))
	assert(map_ref.place_entity("stairs_down", 3, 2))
	return map_ref


func _create_adventure(maps: Array[DungeonMap], seed_value: int) -> GameSession:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = profile.size_profile.duplicate() as AdventureSizeProfile
	var session := GameSession.create_adventure(profile, seed_value, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	return session


func _test_generation() -> void:
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(AdventureProfile.default_profile().size_profile.minimum_size, DungeonGenerationCatalog.DEFAULT_PROFILE_ID, 317).parameters
	var generated := DungeonGenerationService.generate(parameters)
	assert(generated.ok)
	var draft: DungeonGenerationDraft = generated.draft
	var map_ref := draft.map_data
	map_ref.map_id = "expedition_generated"
	map_ref.display_name = "Лабиринт"
	var population := DungeonPopulationParameters.prepare("rustles", {"density": 1.0, "max_monsters": 2, "monster_weights": {"skeleton": 1.0}})
	assert(population.ok and map_ref.set_random_population_configuration(true, population.parameters))
	var treasure := DungeonTreasureParameters.prepare("treasury", {"source_density": 0.15, "max_sources": 5, "budget_multiplier": 8.0})
	assert(treasure.ok and map_ref.set_random_treasure_configuration(true, treasure.parameters, "uniform", ["chest"]))
	var traps := DungeonTrapParameters.prepare("sapper_nightmare", {"density": 1.0, "danger_budget_multiplier": 5.0, "max_traps": 16})
	assert(traps.ok and map_ref.set_random_trap_configuration(true, traps.parameters))
	var before := map_ref.to_dict().duplicate(true)
	var campaign := GameSession.start_for(map_ref, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	var adventure := _create_adventure([map_ref, _map("other_a"), _map("other_b")], 42)
	adventure.gold = campaign.gold
	var legacy := adventure.progress_snapshot()
	legacy.expedition.erase("difficulty_id")
	legacy.expedition.erase("legacy_difficulty")
	legacy.expedition.selected_difficulty_id = "legacy"
	legacy.expedition.generation = ExpeditionPreparation.create(adventure, map_ref, "legacy")
	adventure = GameSession.from_progress_snapshot(legacy, {})
	assert(adventure != null and adventure.expedition.record_difficulty_id().is_empty())
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(adventure))
	assert(adventure.adventure_begin_exploration(adventure.expedition.revision))
	assert(campaign.player_pos == adventure.player_pos and campaign.revealed == adventure.revealed)
	assert(not campaign.population_instances(map_ref.map_id).is_empty())
	assert(campaign.population_instances(map_ref.map_id) == adventure.population_instances(map_ref.map_id))
	assert(not campaign.generated_reward_instances(map_ref.map_id).is_empty())
	assert(campaign.generated_reward_instances(map_ref.map_id) == adventure.generated_reward_instances(map_ref.map_id))
	assert(campaign.generated_trap_layout(map_ref.map_id) == adventure.generated_trap_layout(map_ref.map_id))
	assert(not adventure.generated_trap_layout(map_ref.map_id).get("floor_traps", []).is_empty() or not adventure.generated_trap_layout(map_ref.map_id).get("door_traps", []).is_empty())
	assert(map_ref.to_dict() == before and adventure.expedition.selected_map().to_dict() == before)
	assert(adventure.map_data != map_ref and campaign.map_data != map_ref)
	var restored := GameSession.from_progress_snapshot(adventure.progress_snapshot(), {map_ref.map_id: _map(map_ref.map_id)})
	assert(restored != null and restored.generated_trap_layout(map_ref.map_id) == adventure.generated_trap_layout(map_ref.map_id))
	assert(restored.population_instances(map_ref.map_id) == adventure.population_instances(map_ref.map_id))
	assert(restored.generated_reward_instances(map_ref.map_id) == adventure.generated_reward_instances(map_ref.map_id))


func _test_mode_boundaries() -> void:
	var source := _map("adventure_boundary")
	assert(source.place_entity("monster", 2, 3, {"monster_id": "skeleton"}, "encounter"))
	var foreign := _map("foreign_map")
	var linked := _map("linked_map")
	var exit := linked.entities_at(3, 2)[0] as Dictionary
	assert(linked.set_exit_target(exit.id, foreign.map_id))
	var session := GameSession.create_adventure(null, 71, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(not session.can_open_game_screen())
	assert(not session.execute(GameAction.interact_energy_source("absent")).accepted)
	assert(not session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var before := session.progress_snapshot()
	assert(not session.adventure_publish_offers(session.expedition.revision, [linked, source, foreign]))
	assert(session.progress_snapshot() == before)
	assert(session.adventure_publish_offers(session.expedition.revision, [source, _map("a"), _map("b")]))
	assert(session.adventure_confirm_selection(session.expedition.revision, source.map_id))
	assert(session._receive_item("potion", 1) == 1)
	session.hero.health -= 5
	assert(session.execute(GameAction.use_item("potion", session.hero, session.inventory_slot_ids().find("potion"))).accepted)
	assert(session.hero.health == session.hero.effective_max_health() and session.map_data == null)
	var overflow := GameSession.create_adventure(null, 71, "quiet_descent")
	assert(overflow.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	var stack_limit := ItemCatalog.get_item("potion").stack_limit()
	assert(overflow._receive_item("potion", GameSession.INVENTORY_SLOT_COUNT * stack_limit + 1) == GameSession.INVENTORY_SLOT_COUNT * stack_limit)
	assert(overflow.ground_loot_containers.is_empty() and not overflow.progress_snapshot().is_empty())
	assert(not session.execute(GameAction.enter_floor(foreign)).accepted)
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.can_open_game_screen())
	var campaign := CampaignDefinition.create("Campaign", source.map_id)
	assert(not session.set_campaign(campaign))
	assert(not session.is_map_in_campaign(foreign.map_id) and not session.enter_map(foreign))
	assert(not session.can_enter_next_map(foreign))
	var encounter := session.execute(GameAction.move(Vector2i.DOWN))
	assert(encounter.status == GameActionResult.Status.BATTLE_STARTED and session.active_combat != null)
	assert(session.can_open_game_screen() and not session._adventure_safe_boundary())
	var resumed := GameSession.from_progress_snapshot(session.progress_snapshot(), {})
	assert(resumed != null and resumed.can_open_game_screen() and resumed.active_combat != null)
	assert(session.pending_monster_definition().monster_id == "skeleton")
	session.win_pending_encounter()
	session.take_message_events()
	assert(session.removed_entities.has("encounter") and session.can_open_game_screen())
	var manual := GameSession.start_for(source)
	assert(manual.set_campaign(campaign) and manual.can_open_game_screen())
	var test := GameSession.start_for_party(source, [HeroCatalog.DEFAULT_HERO_ID], false, null, true)
	assert(not test.can_open_game_screen())


func _run() -> void:
	_test_mode_boundaries()
	_test_generation()

	print("Expedition shared services and mode boundaries OK")
	quit()

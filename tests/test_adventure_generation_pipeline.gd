extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_failure_propagation()
	_test_empty_layers()
	_test_selected_pipeline()
	print("Adventure generation pipeline: ordered layers, frozen progress, isolated offers and failure propagation OK")
	quit()


func _small_map() -> DungeonMap:
	var map_ref := DungeonMap.create_blank(8, 8)
	map_ref.map_id = "pipeline_small"
	assert(map_ref.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(map_ref.place_entity("stairs_down", 6, 6, {}, "exit"))
	return map_ref


func _test_failure_propagation() -> void:
	var context := GameSession.create_forecast_party([HeroCatalog.DEFAULT_HERO_ID])
	var configuration := AdventureProfile.default_profile().difficulty_settings.profile("inferno").generation_configuration()
	var metadata_keys := [DungeonPopulationConfiguration.METADATA_KEY, DungeonTreasureConfiguration.METADATA_KEY, DungeonTrapConfiguration.METADATA_KEY]
	var stage_ids := ["monsters", "rewards", "traps"]
	for failed_index in range(stage_ids.size()):
		var map_ref := _small_map()
		map_ref.metadata.merge(configuration.duplicate(true), true)
		for index in range(failed_index):
			map_ref.metadata[metadata_keys[index]].enabled = false
		var duplicate: Dictionary = map_ref.entities[0].duplicate(true)
		duplicate.x = 2
		map_ref.entities = map_ref.entities + [duplicate]
		var before := map_ref.to_dict().duplicate(true)
		var arrival := map_ref.find_entity_position("player_spawn")
		var report := context._new_generation_report(map_ref, arrival, 0)
		assert(context._prepare_floor_content(map_ref, arrival, null, 0, false, null, report).is_empty())
		assert(report.stages.keys() == stage_ids.slice(0, failed_index + 1))
		assert(report.stages[stage_ids[failed_index]].status == "failed")
		assert(report.stages[stage_ids[failed_index]].error == "invalid_source_ids")
		assert(map_ref.to_dict() == before)
		assert(context._population_instances_by_floor.is_empty() and context._reward_instances_by_floor.is_empty() and context._trap_layouts_by_floor.is_empty())


func _test_empty_layers() -> void:
	var context := GameSession.create_forecast_party([HeroCatalog.DEFAULT_HERO_ID])
	var map_ref := _small_map()
	var population := DungeonPopulationParameters.prepare("inferno", {"max_monsters": 0})
	var rewards := DungeonTreasureParameters.prepare("treasury", {"max_sources": 0})
	var traps := DungeonTrapParameters.prepare("sapper_nightmare", {"max_traps": 0})
	assert(population.ok and rewards.ok and traps.ok)
	assert(map_ref.set_random_population_configuration(true, population.parameters))
	assert(map_ref.set_random_treasure_configuration(true, rewards.parameters))
	assert(map_ref.set_random_trap_configuration(true, traps.parameters))
	var arrival := map_ref.find_entity_position("player_spawn")
	var report := context._new_generation_report(map_ref, arrival, 0)
	var content := context._prepare_floor_content(map_ref, arrival, null, 0, false, null, report)
	assert(not content.is_empty())
	assert(report.stages.keys() == ["monsters", "rewards", "traps"])
	for stage: Dictionary in report.stages.values():
		assert(stage.status == "ok" and stage.placed_count == 0)
	assert(content.population.instances.is_empty() and content.rewards.instances.is_empty())
	assert(content.traps.floor_traps.is_empty() and content.traps.door_traps.is_empty())
	var cancelled := GenerationCancellation.new()
	cancelled.cancel()
	assert(context._prepare_floor_content(map_ref, arrival, cancelled, 0, false).is_empty())


func _test_selected_pipeline() -> void:
	var prepared := DungeonGenerationParameters.prepare(Vector2i(24, 24), "catacombs", 317)
	assert(prepared.ok)
	var geometry := DungeonGenerationService.generate(prepared.parameters)
	assert(geometry.ok)
	var selected: DungeonMap = geometry.draft.map_data
	selected.map_id = "pipeline_selected"
	var session := GameSession.create_adventure(null, 9007199254740993, "inferno")
	assert(session != null and session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	for raid in range(1, 18):
		session.expedition._history.append({"raid_number": raid, "map_id": "previous_%d" % raid, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = [selected]
	for index in range(2):
		var other := DungeonMap.create_blank(24, 24)
		other.map_id = "pipeline_unused_%d" % index
		assert(other.place_entity("player_spawn", 1, 1))
		assert(other.place_entity("stairs_down", 22, 22))
		maps.append(other)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, selected.map_id))
	var offers := session.expedition.offers()
	var request := session.expedition.generation_request()
	var job: Dictionary = request.job
	var shop := session.expedition.shop_snapshot()
	var party := session.party_state_snapshot()
	assert(job.raid_number == 18 and job.progression.tier_id == "tier_4")
	assert(job.progression.reward_depth > 0 and job.progression.reward_victories > 0 and not job.progression.boss_id.is_empty())
	var result := ExpeditionPreparation.compute(request)
	assert(not result.is_empty())
	var content: Dictionary = result.content
	assert(content.map == job.geometry and content.map.terrain == selected.terrain)
	assert(not content.population.instances.is_empty() and not content.rewards.instances.is_empty())
	_compare_stages(job, selected, content)
	assert(session.party_state_snapshot() == party and session.expedition.shop_snapshot() == shop)
	assert(session.expedition.offers() == offers and session.expedition.generation_request() == request)
	assert(session.map_data == null and session._population_instances_by_floor.is_empty() and session._reward_instances_by_floor.is_empty() and session._trap_layouts_by_floor.is_empty())
	assert(session.adventure_publish_generation(session.expedition.revision, result))
	assert(session.expedition.offers() == offers and session.expedition.shop_snapshot() == shop)
	assert(session.expedition.generation_request().job.status == ExpeditionPreparation.READY)
	print("Pipeline selected raid ", job.raid_number, ": ", content.population.instances.size(), " encounters, ", content.rewards.instances.size(), " rewards, ", content.traps.floor_traps.size() + content.traps.door_traps.size(), " traps")


func _compare_stages(job: Dictionary, selected: DungeonMap, content: Dictionary) -> void:
	var map_ref := selected.copy_for_population().copy_for_play()
	map_ref.metadata.merge(job.difficulty_configuration.duplicate(true), true)
	map_ref.metadata["loot_depth"] = job.progression.reward_depth
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	assert(context.restore_party_state(job.party))
	var forecast := DungeonHeroForecastProfile.new()
	for member in context.party:
		forecast.hero_ids.append(member.definition.hero_id)
	forecast.heal_target_fraction = job.progression.heal_target_fraction
	forecast.use_combat_buffs = job.progression.use_combat_buffs
	forecast.auto_equip = job.progression.auto_equip
	var arrival := map_ref.find_entity_position("player_spawn")
	var entries: Array[Vector2i] = [arrival]
	var initial_keys := {}
	for id in LockCatalog.LOCK_IDS:
		if context.carried_items.has(id):
			initial_keys[id] = context.carried_items[id]
	var population_config := map_ref.random_population_configuration()
	var seed_value := int(job.seed)
	var population_seed := GameSession._floor_generation_seed(seed_value, map_ref.map_id)
	var rewards_seed := GameSession._floor_generation_seed(seed_value, map_ref.map_id, "rewards")
	var traps_seed := GameSession._floor_generation_seed(seed_value, map_ref.map_id, "traps")
	var boss_seed := GameSession._floor_generation_seed(seed_value, map_ref.map_id, "boss")
	assert({population_seed: true, rewards_seed: true, traps_seed: true, boss_seed: true}.size() == 4)
	assert(content.population.seed == str(population_seed) and content.rewards.seed == str(rewards_seed) and content.traps.seed == str(traps_seed))
	var population_result := DungeonPopulationService.generate(map_ref, population_config.parameters, population_seed, false, entries, [], initial_keys)
	assert(population_result.ok, str(population_result.get("error")))
	var population := GameSession._empty_population(map_ref)
	for encounter: Dictionary in population_result.draft.encounters:
		GameSession._add_population_entity(population, GameSession._population_entity(encounter.id, encounter.party, encounter.cell))
	assert(AdventureBossEncounter.add(population, map_ref, job.progression.boss_id, boss_seed))
	assert(population.instances == content.population.instances)
	assert(AdventureBossEncounter.matches(content.population, map_ref, job.progression.boss_id, boss_seed))
	var population_geometry := DungeonPopulationGeometry.analyze(map_ref, population_config.parameters, entries, [], initial_keys)
	for entity: Dictionary in population.instances.values():
		var cell := Vector2i(entity.x, entity.y)
		if AdventureBossEncounter.is_guard(entity, map_ref):
			assert(cell == map_ref.find_entity_position("stairs_down"))
		else:
			assert(population_geometry.is_candidate(cell) and not population_geometry.cell_info(cell).entrance_protected)
	var populated := DungeonFloorGenerationSnapshot.create(map_ref, population)
	var reward_config := map_ref.random_treasure_configuration()
	var progress := {"floor_depth": job.progression.reward_depth, "victories": job.progression.reward_victories, "reward_supply": job.progression.reward_supply}
	var reward_result := DungeonRewardService.generate(populated, reward_config.parameters, rewards_seed, false, population_config.parameters.to_dict().profile_id, reward_config.distribution_id, context, forecast, entries, [], null, progress, reward_config.source_ids)
	assert(reward_result.ok, str(reward_result.get("error")))
	var rewards := GameSession._empty_generated_rewards()
	for placement: Dictionary in reward_result.draft.placements:
		var entity := DungeonRewardPayload.placement_entity(placement, DungeonRewardSourceOrigin.SESSION)
		rewards.instances[entity.id] = entity
		rewards.cells[placement.cell] = entity.id
	assert(rewards.instances == content.rewards.instances)
	for entity: Dictionary in rewards.instances.values():
		var cell := Vector2i(entity.x, entity.y)
		var source := DungeonRewardSourceCatalog.for_entity(entity)
		assert(source != null and DungeonRewardPlacement._available(populated, cell, source.allows_monster_overlap))
		assert(cell != arrival and cell != map_ref.find_entity_position("stairs_down"))
	var populated_and_rewarded := DungeonFloorGenerationSnapshot.create(map_ref, population, rewards)
	var trap_config := map_ref.random_trap_configuration()
	var trap_context := context.copy_for_forecast()
	trap_context.map_data.metadata["loot_depth"] = job.progression.reward_depth
	var trap_result := DungeonTrapGenerationService.generate(populated_and_rewarded, trap_config.parameters, traps_seed, trap_context, forecast, entries)
	assert(trap_result.ok, str(trap_result.get("error")))
	assert(DungeonTrapSessionLayout.from_draft(trap_result.draft, traps_seed) == content.traps)
	var trap_geometry := DungeonTrapGeometry.analyze(populated_and_rewarded, trap_config.parameters, entries, [], initial_keys)
	for placement: Dictionary in content.traps.floor_traps + content.traps.door_traps:
		var cell := Vector2i(placement.x, placement.y)
		assert(trap_geometry.can_place(placement.trap_id, cell))
		assert(not trap_geometry.cell_info(cell).entrance_protected)
		assert(not population.cells.has(cell) and not rewards.cells.has(cell))

extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null)
	_test_tiers(profile)
	_test_population_growth(profile)
	_test_party_independence(profile)
	_test_boss_cycle(profile)
	print("Adventure progression OK")
	quit()


func _test_tiers(profile: AdventureProfile) -> void:
	var progression := profile.progression_profile
	assert(progression.is_valid())
	var starts := [1, 4, 8, 15, 25, 41, 61]
	for index in range(starts.size()):
		var tier := progression.tiers[index]
		assert(tier.first_raid == starts[index])
		assert(progression.tier_for_raid(starts[index]) == tier)
		if index > 0:
			assert(progression.tier_for_raid(starts[index] - 1) == progression.tiers[index - 1])
	assert(progression.tier_for_raid(1000000) == progression.tiers.back())
	assert(progression.tier_for_raid(0) == null)
	for raid in range(1, 100):
		var boss := progression.boss_for_raid(raid, 42)
		assert((raid % progression.boss_interval == 0) == not boss.is_empty())
		if not boss.is_empty():
			assert(AdventureBossEncounter.is_boss_id(boss))
	for difficulty in profile.difficulty_settings.profiles:
		var original := difficulty.generation_configuration()
		var previous: Dictionary = {}
		for tier in progression.tiers:
			var configuration := tier.configuration(difficulty)
			assert(not configuration.is_empty())
			assert(not AdventureDifficultyProfile.restore_configuration(configuration).is_empty())
			var population: Dictionary = configuration.random_population.parameters.settings
			for id in population.monster_weights:
				assert(not AdventureBossEncounter.is_boss_id(id))
			if not previous.is_empty():
				assert(population.density >= previous.random_population.parameters.settings.density)
				assert(population.local_quality_floor > previous.random_population.parameters.settings.local_quality_floor)
				assert(population.danger_per_cell > previous.random_population.parameters.settings.danger_per_cell)
				assert(configuration.random_treasure.parameters.settings.budget_multiplier > previous.random_treasure.parameters.settings.budget_multiplier)
			previous = configuration
		assert(difficulty.generation_configuration() == original)
		assert(not progression.tiers[0].configuration(difficulty).random_population.parameters.settings.monster_weights.has("lost_spirit"))
		assert(progression.tiers.back().configuration(difficulty).random_population.parameters.settings.monster_weights.has("lost_spirit"))


func _test_population_growth(profile: AdventureProfile) -> void:
	var map_ref := _generated_map()
	var difficulty := profile.difficulty_settings.profile("unfriendly_depths")
	var costs := DungeonRouteDifficulty.species_difficulties(MonsterCatalog.list_placeable_ids())
	var totals := []
	for tier in [profile.progression_profile.tiers.front(), profile.progression_profile.tiers.back()]:
		var parameters: DungeonPopulationParameters = DungeonPopulationParameters.restore(tier.configuration(difficulty).random_population.parameters).parameters
		var budget := DungeonPopulationBudget.calculate(map_ref, parameters)
		assert(budget.ok)
		var geometry: DungeonPopulationGeometry = budget.geometry
		var total := 0.0
		var early := 0.0
		var elites := 0
		for seed_value in range(24):
			var result := DungeonPopulationService.generate(map_ref, parameters, seed_value)
			assert(result.ok)
			var danger := 0.0
			for encounter in result.draft.encounters:
				assert(geometry.is_candidate(encounter.cell))
				for id in encounter.party:
					assert(not AdventureBossEncounter.is_boss_id(id))
					var cost := float(costs[id])
					danger += cost
					if geometry.depth_at(encounter.cell) <= 0.5:
						early += cost
					if MonsterCatalog.definition(id).rank == MonsterDefinition.Rank.ELITE:
						elites += 1
			assert(danger <= budget.danger_budget + 0.00001)
			total += danger
		totals.append({"total": total, "early": early, "elites": elites})
	print("Population growth: ", totals)
	assert(totals[1].total > totals[0].total and totals[1].early > totals[0].early)
	assert(totals[0].elites == 0 and totals[1].elites > 0)


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var result := DungeonMap.create_blank(size.x, size.y)
	result.map_id = id
	assert(result.place_entity("player_spawn", 2, 2))
	assert(result.place_entity("stairs_down", 3, 2))
	return result


func _generated_map() -> DungeonMap:
	var params: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(24, 24), DungeonGenerationCatalog.DEFAULT_PROFILE_ID, 317).parameters
	var generated := DungeonGenerationService.generate(params)
	assert(generated.ok)
	var result: DungeonMap = generated.draft.map_data
	result.map_id = "progression_map"
	return result


func _session(profile: AdventureProfile, heroes: Array[String], raid_number: int, difficulty_id: String = "inferno") -> GameSession:
	var session := GameSession.create_adventure(profile, 42, difficulty_id)
	session.gold = 1000
	for id in heroes:
		assert(session.add_party_member(id))
	for index in range(1, raid_number):
		session.expedition._history.append({"raid_number": index, "map_id": "old_%d" % index, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	return session


func _compute(job: Dictionary) -> Dictionary:
	return ExpeditionPreparation.compute(ExpeditionPreparation.request(job))


func _test_party_independence(profile: AdventureProfile) -> void:
	var map_ref := _generated_map()
	var before := map_ref.to_dict()
	var solo := _session(profile, ["varg"], 8)
	var full := _session(profile, ["varg", "petushan", "burolom", "luma"], 8)
	full.gold = 9999
	full.hero.health = 1
	full.hero.energy = 0
	full.loot_victories = 10000
	assert(full._receive_item("potion", 3) == 3)
	var solo_before := solo.party_state_snapshot()
	var full_before := full.party_state_snapshot()
	var first := ExpeditionPreparation.create(solo, map_ref, "inferno")
	var second := ExpeditionPreparation.create(full, map_ref, "inferno")
	assert(not first.is_empty() and not second.is_empty())
	assert(first.party == second.party and first.progression == second.progression and first.difficulty_configuration == second.difficulty_configuration)
	assert(first.party != full.party_state_snapshot())
	var content_a := _compute(first)
	var content_b := _compute(second)
	assert(not content_a.is_empty() and not content_b.is_empty())
	assert(content_a.content == content_b.content)
	assert(not content_a.content.population.instances.is_empty())
	assert(map_ref.to_dict() == before and solo.party_state_snapshot() == solo_before and full.party_state_snapshot() == full_before)
	assert(not ExpeditionPreparation.decode_content(content_a.content, map_ref, int(first.seed), first.progression).is_empty())
	var json_job: Dictionary = JSON.parse_string(JSON.stringify(first, "", true, true))
	assert(not ExpeditionPreparation.restore(json_job, map_ref, "inferno", 8, solo.expedition.expedition_id).is_empty())
	var boss_session := _session(profile, ["varg"], 9)
	var boss_job := ExpeditionPreparation.create(boss_session, map_ref, "inferno")
	var boss_content := _compute(boss_job)
	assert(not boss_content.is_empty())
	var boss_seed := GameSession._floor_generation_seed(int(boss_job.seed), map_ref.map_id, "boss")
	assert(AdventureBossEncounter.matches(boss_content.content.population, map_ref, boss_job.progression.boss_id, boss_seed))
	var boss_id := AdventureBossEncounter.entity_id(boss_seed)
	var boss: Dictionary = boss_content.content.population.instances[boss_id]
	assert(Vector2i(boss.x, boss.y) == map_ref.find_entity_position("stairs_down"))
	assert(MonsterGroupMovement.for_entity(boss, map_ref).radius == 0)
	assert(not ExpeditionPreparation.decode_content(boss_content.content, map_ref, int(boss_job.seed), boss_job.progression).is_empty())
	boss_content.content.population.instances.erase(boss_id)
	assert(ExpeditionPreparation.decode_content(boss_content.content, map_ref, int(boss_job.seed), boss_job.progression).is_empty())


func _test_boss_cycle(profile: AdventureProfile) -> void:
	var custom := profile.duplicate() as AdventureProfile
	custom.size_profile = profile.size_profile.duplicate() as AdventureSizeProfile
	custom.size_profile.steps = []
	var session := _session(custom, ["varg"], 1, "quiet_descent")
	for raid in range(1, 4):
		assert(session.adventure_finish_hiring(session.expedition.revision))
		var maps: Array[DungeonMap] = [_map("raid_%d_a" % raid), _map("raid_%d_b" % raid), _map("raid_%d_c" % raid)]
		assert(session.adventure_publish_offers(session.expedition.revision, maps))
		assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id, "quiet_descent"))
		var request := session.expedition.generation_request()
		var computed := ExpeditionPreparation.compute(request)
		assert(not computed.is_empty())
		assert(session.adventure_publish_generation(session.expedition.revision, computed))
		assert(session.adventure_begin_exploration(session.expedition.revision))
		assert(session.expedition.active_progression().tier_id == "tier_1")
		if raid == 3:
			assert(not session.expedition.active_progression().boss_id.is_empty())
			var snap := session.progress_snapshot()
			var loaded := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snap)), {})
			assert(loaded != null)
			session = loaded
			assert(not session.move_by(1, 0) and session.has_pending_encounter())
			assert(not session.is_completed and not session.adventure_credit_exit(session.expedition.revision))
			assert(session.win_pending_encounter())
		else:
			assert(session.expedition.active_progression().boss_id.is_empty())
			assert(session.move_by(1, 0))
		assert(session.is_completed and session.adventure_credit_exit(session.expedition.revision))
		var loaded_credit := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot())), {})
		assert(loaded_credit != null)
		assert(session.adventure_next_raid(session.expedition.revision))
		assert(session.expedition.active_progression().is_empty())

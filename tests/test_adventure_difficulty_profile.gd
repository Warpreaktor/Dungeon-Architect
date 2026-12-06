extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var settings := AdventureProfile.default_profile().difficulty_settings
	assert(settings.is_valid() and settings.level_count == 4)
	var expected := {
		"quiet_descent": ["rustles", "crumbs", "creaking_floorboards"],
		"unfriendly_depths": ["restless", "stashes", "cunning_traps"],
		"cursed_catacombs": ["infested", "treasury", "toothed_dungeon"],
		"inferno": ["inferno", "dragon_hoard", "sapper_nightmare"],
	}
	var previous_density := -1.0
	var previous_reward_density := INF
	var previous_reward_budget := INF
	var previous_guarded := -1.0
	var previous_trap_density := -1.0
	for difficulty_id in expected:
		var profile := settings.profile(difficulty_id)
		assert(profile != null and profile.is_valid())
		var config := profile.generation_configuration()
		var population := DungeonPopulationConfiguration.from_metadata(config)
		var treasure := DungeonTreasureConfiguration.from_metadata(config)
		var traps := DungeonTrapConfiguration.from_metadata(config)
		assert(population.enabled and treasure.enabled and traps.enabled)
		var pop := population.parameters.to_dict()
		var loot := treasure.parameters.to_dict()
		var trap := traps.parameters.to_dict()
		assert([pop.profile_id, loot.profile_id, trap.profile_id] == expected[difficulty_id])
		assert(pop.settings.density > previous_density)
		assert(loot.settings.source_density < previous_reward_density)
		assert(loot.settings.budget_multiplier < previous_reward_budget)
		assert(loot.settings.guarded_probability > previous_guarded)
		previous_guarded = loot.settings.guarded_probability
		assert(trap.settings.density > previous_trap_density)
		previous_density = pop.settings.density
		previous_reward_density = loot.settings.source_density
		previous_reward_budget = loot.settings.budget_multiplier
		previous_trap_density = trap.settings.density
		assert(AdventureDifficultyProfile.restore_configuration(JSON.parse_string(JSON.stringify(config))) == config)
	assert(settings.profile("unknown") == null)
	_test_overrides(settings)
	_test_preparation(settings)
	print("Adventure difficulty profiles OK")
	quit()


func _test_overrides(settings: AdventureDifficultySettings) -> void:
	var original := settings.profiles[0]
	var original_configuration := original.generation_configuration()
	var custom := original.duplicate(true) as AdventureDifficultyProfile
	custom.difficulty_id = "custom"
	custom.population_overrides = {"density": 0.1}
	custom.treasure_overrides = {"budget_multiplier": 3.0}
	custom.trap_overrides = {"density": 0.1}
	var config := custom.generation_configuration()
	assert(config.random_population.parameters.settings.density == 0.1)
	assert(config.random_treasure.parameters.settings.budget_multiplier == 3.0)
	assert(config.random_traps.parameters.settings.density == 0.1)
	assert(original.generation_configuration() == original_configuration)
	assert(DungeonTreasureCatalog.definition(original.treasure_profile_id).budget_multiplier != 3.0)
	var invalid := settings.duplicate() as AdventureDifficultySettings
	invalid.profiles = [original, original]
	assert(not invalid.is_valid())
	invalid.profiles = [custom]
	assert(invalid.is_valid())
	custom.trap_profile_id = "unknown"
	assert(not invalid.is_valid())
	custom.trap_profile_id = original.trap_profile_id
	custom.population_overrides = {"unknown_setting": 1}
	assert(not invalid.is_valid())
	var damaged := config.duplicate(true)
	damaged.random_treasure.parameters.settings.budget_multiplier = -1.0
	assert(AdventureDifficultyProfile.restore_configuration(damaged).is_empty())


func _test_preparation(settings: AdventureDifficultySettings) -> void:
	var session := GameSession.create_adventure(null, 42, "inferno")
	assert(session != null and session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(24, 24), DungeonGenerationCatalog.DEFAULT_PROFILE_ID, 317).parameters
	var generated := DungeonGenerationService.generate(parameters)
	assert(generated.ok)
	var map_ref: DungeonMap = generated.draft.map_data
	map_ref.map_id = "difficulty_test"
	var before := map_ref.to_dict()
	var profile := settings.profile("inferno")
	var job := ExpeditionPreparation.create(session, map_ref, profile.difficulty_id)
	assert(job.difficulty_configuration == session.adventure_profile.progression_profile.tier_for_raid(1).configuration(profile))
	assert(job.progression.tier_id == "tier_1")
	var restored := ExpeditionPreparation.restore(JSON.parse_string(JSON.stringify(job, "", true, true)), map_ref, profile.difficulty_id, 1, session.expedition.expedition_id)
	assert(not restored.is_empty() and restored.difficulty_configuration == job.difficulty_configuration)
	var request := ExpeditionPreparation.request(job)
	var result := ExpeditionPreparation.compute(request)
	assert(not result.is_empty())
	assert(result.content.population.has("seed"))
	assert(result.content.rewards.has("seed"))
	assert(result.content.traps.has("seed"))
	assert(not ExpeditionPreparation.decode_content(result.content, map_ref, int(job.seed)).is_empty())
	assert(map_ref.to_dict() == before)
	var legacy := ExpeditionPreparation.create(session, map_ref, "legacy")
	assert(not legacy.has("difficulty_configuration"))
	assert(not ExpeditionPreparation.restore(legacy, map_ref, "legacy", 1, session.expedition.expedition_id).is_empty())

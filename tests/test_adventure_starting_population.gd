extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	var tier := profile.progression_profile.tier_for_raid(1)
	var parameters := {}
	var totals := {}
	var minima := {}
	var maxima := {}
	for difficulty in profile.difficulty_settings.profiles:
		var id := difficulty.difficulty_id
		parameters[id] = DungeonPopulationConfiguration.from_metadata(tier.configuration(difficulty)).parameters
		totals[id] = 0
		minima[id] = 1000000
		maxima[id] = 0
	var samples := 0
	for seed_value in range(1, 101):
		var session := GameSession.create_adventure(profile, seed_value, "cursed_catacombs")
		session.expedition.expedition_id = "expedition_%032x" % seed_value
		assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
		assert(session.adventure_finish_hiring(session.expedition.revision))
		var geometry := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
		assert(geometry.ok)
		for map_ref: DungeonMap in geometry.maps:
			assert(Vector2i(map_ref.width, map_ref.height) == profile.size_profile.minimum_size)
			assert(DungeonGenerationValidator.validate_skeleton(map_ref).ok)
			var population_seed := GameSession._floor_generation_seed(session._population_run_seed, map_ref.map_id)
			for id in parameters:
				var result := DungeonPopulationService.generate(map_ref, parameters[id], population_seed)
				assert(result.ok, str(result))
				var count: int = result.draft.placed_count
				assert(count > 0 or id in ["quiet_descent", "unfriendly_depths"], "%s seed %d: %s" % [id, seed_value, map_ref.map_id])
				totals[id] += count
				minima[id] = mini(minima[id], count)
				maxima[id] = maxi(maxima[id], count)
			samples += 1
	assert(totals.quiet_descent < totals.unfriendly_depths and totals.unfriendly_depths < totals.cursed_catacombs and totals.cursed_catacombs < totals.inferno)
	for id in totals:
		print(id, ": ", samples, " maps, min=", minima[id], " max=", maxima[id], " mean=", float(totals[id]) / samples)
	print("Adventure starting population OK")
	quit()

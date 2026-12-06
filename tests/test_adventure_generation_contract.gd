extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _roundtrip(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _legacy(job: Dictionary) -> Dictionary:
	var result := job.duplicate(true)
	for key in ["contract_version", "algorithm_versions", "expedition_id", "completed_count", "geometry", "input_hash"]:
		result.erase(key)
	result.result.erase("map")
	return result


func _generated_map() -> DungeonMap:
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(16, 16), DungeonGenerationCatalog.DEFAULT_PROFILE_ID, 317).parameters
	var generated := DungeonGenerationService.generate(parameters)
	assert(generated.ok)
	var result: DungeonMap = generated.draft.map_data
	result.map_id = "contract_map"
	return result


func _session(map_ref: DungeonMap, heroes: Array[String]) -> GameSession:
	var session := GameSession.create_adventure(null, 73945612124398173, "quiet_descent")
	assert(session != null)
	session.gold = 1000
	for id in heroes:
		assert(session.add_party_member(id))
	for index in range(1, 9):
		session.expedition._history.append({"raid_number": index, "map_id": "previous_%d" % index, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = [map_ref]
	for index in range(2):
		var other := DungeonMap.create_blank(16, 16)
		other.map_id = "alternative_%d" % index
		assert(other.place_entity("player_spawn", 2, 2))
		assert(other.place_entity("stairs_down", 3, 2))
		maps.append(other)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, map_ref.map_id))
	return session


func _run() -> void:
	var map_ref := _generated_map()
	var session := _session(map_ref, ["volcha"])
	var state := session.expedition
	var request := state.generation_request()
	var job: Dictionary = request.job
	assert(job.contract_version == ExpeditionPreparation.CONTRACT_VERSION)
	assert(job.algorithm_versions == ExpeditionPreparation.algorithm_versions())
	assert(job.expedition_id == state.expedition_id and request.expedition_id == state.expedition_id)
	assert(job.raid_number == 9 and job.completed_count == 8 and job.progression.tier_id == "tier_3")
	assert(job.seed == str(session._population_run_seed) and not job.progression.boss_id.is_empty())
	assert(_canonical(job.geometry) == _canonical(map_ref.to_dict()) and job.map_signature == ExpeditionPreparation._signature(job.geometry))
	assert(ExpeditionState._json_value(request) and job.input_hash == ExpeditionPreparation.input_signature(job))
	var untouched := _canonical(request)
	var copy := state.generation_request()
	copy.map.terrain[0][0] = "floor"
	copy.job.geometry.name = "Другой лабиринт"
	copy.job.party.gold = 99999
	copy.job.difficulty_configuration.random_population.parameters.settings.density = 0.0
	assert(_canonical(state.generation_request()) == untouched)
	assert(ExpeditionPreparation.compute(copy).is_empty())
	var other := _session(map_ref, ["volcha", "petushan", "burolom", "luma"])
	var other_request := other.expedition.generation_request()
	assert(other_request.job.party == job.party and other_request.job.progression == job.progression)
	assert(other_request.job.input_hash != job.input_hash and other_request.expedition_id != request.expedition_id)
	assert(ExpeditionPreparation.restore(job, map_ref, job.difficulty_id, job.raid_number, other.expedition.expedition_id).is_empty())
	var bad := request.duplicate(true)
	bad.expedition_id = other.expedition.expedition_id
	assert(ExpeditionPreparation.compute(bad).is_empty())
	bad = request.duplicate(true)
	bad.job.completed_count -= 1
	assert(ExpeditionPreparation.compute(bad).is_empty())
	bad = request.duplicate(true)
	bad.job.algorithm_versions.population += 1
	bad.job.input_hash = ExpeditionPreparation.input_signature(bad.job)
	assert(not ExpeditionPreparation.restore(bad.job, map_ref, job.difficulty_id, job.raid_number, state.expedition_id).is_empty())
	assert(ExpeditionPreparation.compute(bad).is_empty())
	for key in ["contract_version", "expedition_id", "map_id", "difficulty_id", "raid_number", "completed_count", "map_signature", "input_hash"]:
		var altered := request.duplicate(true)
		altered.job[key] = []
		assert(ExpeditionPreparation.compute(altered).is_empty(), key)
	for key in ["seed", "party", "progression", "geometry", "difficulty_configuration", "algorithm_versions"]:
		var altered := session.progress_snapshot()
		altered.expedition.generation.erase(key)
		assert(GameSession.from_progress_snapshot(altered, {}) == null, key)
	var migrated := session.progress_snapshot()
	migrated.expedition.generation = _legacy(job)
	var old_session := GameSession.from_progress_snapshot(_roundtrip(migrated), {})
	assert(old_session != null and _canonical(old_session.expedition.generation_request()) == untouched)
	var computed := ExpeditionPreparation.compute(request)
	assert(not computed.is_empty() and computed.content.has("map"))
	assert(_canonical(computed.content.map) == _canonical(job.geometry))
	assert(AdventureBossEncounter.matches(computed.content.population, map_ref, job.progression.boss_id, GameSession._floor_generation_seed(int(job.seed), map_ref.map_id, "boss")))
	assert(not other.adventure_publish_generation(other.expedition.revision, computed))
	for key in ["expedition_id", "map_id", "raid_number", "input_signature", "job_id"]:
		var rejected := computed.duplicate(true)
		rejected[key] = "foreign"
		assert(not session.adventure_publish_generation(state.revision, rejected), key)
	var rejected := computed.duplicate(true)
	rejected.content.map.name = "Другой лабиринт"
	assert(not session.adventure_publish_generation(state.revision, rejected))
	rejected = computed.duplicate(true)
	rejected.content.erase("map")
	assert(not session.adventure_publish_generation(state.revision, rejected))
	rejected = computed.duplicate(true)
	rejected.content.population.algorithm_version += 1
	assert(not session.adventure_publish_generation(state.revision, rejected))
	assert(_canonical(state.generation_request()) == untouched)

	var profile := session.adventure_profile
	var difficulty := profile.difficulty_settings.profile(job.difficulty_id)
	var tier := profile.progression_profile.tier_for_raid(job.raid_number)
	var previous_overrides := difficulty.population_overrides.duplicate(true)
	var previous_depth := tier.reward_depth
	var previous_victories := tier.reward_victories
	var previous_heal := tier.forecast.heal_target_fraction
	var previous_interval := profile.progression_profile.boss_interval
	difficulty.population_overrides["density"] = 0.0
	tier.reward_depth += 10
	tier.reward_victories += 10
	tier.forecast.heal_target_fraction = 0.0
	profile.progression_profile.boss_interval = 1000
	assert(profile.validation_error().is_empty())
	assert(tier.configuration(difficulty) != job.difficulty_configuration)
	session.hero.health = 1
	session.hero.energy = 0
	assert(session._receive_item("potion_energy_small", 1) == 1)
	assert(ShopTradeService.rest(session, ShopTradeService.rest_quote(session, session.hero.instance_id)))
	assert(_canonical(state.generation_request()) == untouched)
	var directory := "user://generation_contract_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	assert(store.save_game(session, {}, 1), store.last_error)
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and _canonical(restored.expedition.generation_request()) == untouched)
	assert(_canonical(restored.party_state_snapshot()) == _canonical(session.party_state_snapshot()))
	assert(_canonical(ExpeditionPreparation.compute(restored.expedition.generation_request())) == _canonical(computed))
	difficulty.population_overrides = previous_overrides
	tier.reward_depth = previous_depth
	tier.reward_victories = previous_victories
	tier.forecast.heal_target_fraction = previous_heal
	profile.progression_profile.boss_interval = previous_interval
	assert(restored.adventure_publish_generation(restored.expedition.revision, computed))
	var ready := restored.expedition.generation_request().job as Dictionary
	assert(ready.input_hash == job.input_hash and ready.status == ExpeditionPreparation.READY)
	assert(ExpeditionPreparation.compute(restored.expedition.generation_request()).is_empty())
	assert(store.save_game(restored, {}, 1), store.last_error)
	var loaded := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(loaded != null and _canonical(loaded.expedition.generation_request().job) == _canonical(ready))
	migrated = restored.progress_snapshot()
	migrated.expedition.generation = _legacy(ready)
	old_session = GameSession.from_progress_snapshot(_roundtrip(migrated), {})
	assert(old_session != null and _canonical(old_session.expedition.generation_request().job) == _canonical(ready))
	assert(loaded.adventure_begin_exploration(loaded.expedition.revision))
	assert(loaded.map_data.map_id == job.map_id and loaded.population_instances(job.map_id) == computed.content.population.instances)
	assert(loaded.expedition.generation_request().is_empty())
	print("Adventure generation contract: frozen input, ownership, versions, migration and ready snapshot OK")
	quit()

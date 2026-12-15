extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _corridor() -> DungeonMap:
	var map_ref := DungeonMap.create_blank(12, 8)
	map_ref.map_id = "validation_corridor"
	for y in range(map_ref.height):
		for x in range(map_ref.width):
			map_ref.set_terrain(x, y, "wall")
	for x in range(1, 11):
		map_ref.set_terrain(x, 3, "floor")
	assert(map_ref.place_entity("player_spawn", 1, 3, {}, "entry"))
	assert(map_ref.place_entity("stairs_down", 10, 3, {}, "exit"))
	return map_ref


func _test_geometry() -> void:
	var map_ref := _corridor()
	assert(DungeonFloorContentService.validate_geometry(map_ref).ok)
	var locked := map_ref.copy_for_population()
	assert(locked.place_entity("door", 5, 3, {"lock_id": "key"}, "lock"))
	assert(locked.place_entity("key", 7, 3, {}, "key"))
	assert(DungeonFloorContentService.validate_geometry(locked).error == "unreachable_exit")
	var valid := map_ref.copy_for_population()
	assert(valid.place_entity("door", 5, 3, {"lock_id": "key"}, "lock"))
	assert(valid.place_entity("key", 3, 3, {}, "key"))
	assert(DungeonFloorContentService.validate_geometry(valid).ok)
	assert(valid.place_entity("door", 8, 3, {"lock_id": "key"}, "second_lock"))
	assert(DungeonFloorContentService.validate_geometry(valid).error == "unreachable_exit")
	var secret := map_ref.copy_for_population()
	assert(secret.place_entity("door", 5, 3, {"lock_id": LockCatalog.UNLOCKED, "secret": true}, "secret"))
	assert(DungeonFloorContentService.validate_geometry(secret).error == "secret_required_exit")
	var disconnected := map_ref.copy_for_population()
	assert(disconnected.set_terrain(5, 3, "wall"))
	assert(DungeonFloorContentService.validate_geometry(disconnected).error == "unreachable_exit")
	var called: Array[int] = []
	assert(DungeonFloorContentService.generate(disconnected, 1, func(_seed: int, index: int) -> Dictionary:
		called.append(index)
		return {"ok": true, "content": {"unexpected": true}}
	).is_empty())
	assert(called.is_empty())


func _session() -> GameSession:
	var session := GameSession.create_adventure(null, 73945612124398173, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	for raid in range(1, 3):
		session.expedition._history.append({"raid_number": raid, "map_id": "previous_%d" % raid, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var map_ref := DungeonMap.create_blank(size.x, size.y)
	map_ref.map_id = "validation_selected"
	assert(map_ref.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(map_ref.place_entity("stairs_down", 9, 9, {}, "exit"))
	var maps: Array[DungeonMap] = [map_ref]
	for index in range(2):
		var other := map_ref.copy_for_population()
		other.map_id = "validation_other_%d" % index
		maps.append(other)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, map_ref.map_id))
	return session


func _test_retry() -> void:
	var session := _session()
	var request := session.expedition.generation_request()
	var map_ref := session.expedition.selected_map()
	var job: Dictionary = request.job
	assert(not session.progress_snapshot().is_empty())
	var before := ExpeditionPreparation._signature(session.progress_snapshot())
	var seeds: Array[int] = []
	var attempts: Array[int] = []
	var build := func(seed_value: int, attempt: int) -> Dictionary:
		seeds.append(seed_value)
		attempts.append(attempt)
		if attempt < 4:
			return {"ok": false, "error": "forced_validation_failure"}
		return ExpeditionPreparation._compute_attempt(seed_value, attempt, job, map_ref, null)
	seed(194)
	var expected_random := randi()
	seed(194)
	var result := DungeonFloorContentService.generate(map_ref, int(job.seed), build)
	assert(not result.is_empty())
	assert(attempts == [0, 1, 2, 3, 4] and result.attempt == 4)
	var unique := {}
	for index in range(seeds.size()):
		assert(seeds[index] == DungeonFloorContentService.attempt_seed(int(job.seed), map_ref.map_id, index))
		unique[seeds[index]] = true
	assert(unique.size() == seeds.size() and randi() == expected_random)
	var raw := ExpeditionPreparation.encode_content(result)
	assert(raw.attempt == 4 and raw.map.terrain == job.geometry.terrain)
	assert(AdventureBossEncounter.matches(raw.population, map_ref, job.progression.boss_id, GameSession._floor_generation_seed(int(job.seed), map_ref.map_id, "boss")))
	var second := ExpeditionPreparation._compute_attempt(seeds.back(), 4, job, map_ref, null)
	assert(second.ok and ExpeditionPreparation._signature(ExpeditionPreparation.encode_content(second.content)) == ExpeditionPreparation._signature(raw))
	var restored := ExpeditionPreparation.decode_job_content(job, JSON.parse_string(JSON.stringify(raw, "", true, true)), map_ref)
	assert(not restored.is_empty() and restored.attempt == 4)
	var invalid := raw.duplicate(true)
	invalid.attempt = 3
	assert(ExpeditionPreparation.decode_job_content(job, invalid, map_ref).is_empty())
	invalid = raw.duplicate(true)
	invalid.attempt = -1
	assert(ExpeditionPreparation.decode_job_content(job, invalid, map_ref).is_empty())
	invalid = raw.duplicate(true)
	invalid.population.instances.erase(AdventureBossEncounter.entity_id(GameSession._floor_generation_seed(int(job.seed), map_ref.map_id, "boss")))
	assert(ExpeditionPreparation.decode_job_content(job, invalid, map_ref).is_empty())
	var rejected := raw.duplicate(true)
	var checked_entrance := false
	for id in rejected.population.instances:
		var entity: Dictionary = rejected.population.instances[id]
		if not AdventureBossEncounter.is_guard(entity, map_ref):
			entity.x = 2
			entity.y = 1
			assert(ExpeditionPreparation.decode_job_content(job, rejected, map_ref).is_empty())
			checked_entrance = true
			break
	assert(checked_entrance)
	assert(ExpeditionPreparation._signature(session.progress_snapshot()) == before)
	var cancel := GenerationCancellation.new()
	var failed: Array[int] = []
	var cancelled := DungeonFloorContentService.generate(map_ref, int(job.seed), func(_seed_value: int, attempt: int) -> Dictionary:
		failed.append(attempt)
		if attempt == 5:
			cancel.cancel()
		return {"ok": false, "error": "forced_validation_failure"}, cancel)
	assert(cancelled.is_empty() and failed == [0, 1, 2, 3, 4, 5])
	var exhausted: Array[int] = []
	var exhausted_result := DungeonFloorContentService.generate(map_ref, int(job.seed), func(seed_value: int, attempt: int) -> Dictionary:
		assert(seed_value == DungeonFloorContentService.attempt_seed(int(job.seed), map_ref.map_id, attempt))
		exhausted.append(attempt)
		return {"ok": false, "error": "forced_validation_failure"})
	assert(exhausted_result.is_empty() and exhausted.size() == DungeonFloorContentService.MAX_ATTEMPTS)
	assert(exhausted.front() == 0 and exhausted.back() == DungeonFloorContentService.MAX_ATTEMPTS - 1)
	assert(ExpeditionPreparation._signature(session.progress_snapshot()) == before)
	var published := {"job_id": job.id, "expedition_id": job.expedition_id, "raid_number": job.raid_number,
		"map_id": job.map_id, "input_signature": job.input_hash, "content": raw}
	assert(session.adventure_publish_generation(session.expedition.revision, published))
	assert(session.expedition.generation_request().job.result.attempt == 4)
	var snapshot := JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)) as Dictionary
	var loaded := GameSession.from_progress_snapshot(snapshot, {})
	assert(loaded != null and loaded.expedition.generation_request().job.result.attempt == 4)
	assert(loaded.adventure_begin_exploration(loaded.expedition.revision))
	assert(not loaded.progress_snapshot().is_empty() and not loaded._adventure_boss_defeated())
	print("Validated deterministic retry after ", attempts.size() - 1, " failed attempts, saved boss identity and cancellable retries")


func _run() -> void:
	_test_geometry()
	_test_retry()
	print("Adventure generation final validation: OK")
	quit()

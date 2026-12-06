extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _session(seed_value: int) -> GameSession:
	var session := GameSession.create_adventure(null, seed_value, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	return session


func _roundtrip(session: GameSession) -> GameSession:
	return GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})


func _test_rejections() -> void:
	var session := _session(73)
	var job := session.adventure_offer_geometry_job()
	var result := AdventureGeometryAdapter.generate(job)
	assert(result.ok)
	var pristine := _canonical(session.progress_snapshot())
	var original: DungeonMap = result.maps[1]
	var variant: Dictionary = job.request.variants[1]
	for change in ["no_exit", "isolated_exit", "border", "monster"]:
		var invalid := DungeonMap.from_dict(original.to_dict())
		var exit := invalid.find_entity_position("stairs_down")
		match change:
			"no_exit":
				assert(invalid.erase_at(exit.x, exit.y))
			"isolated_exit":
				for direction in DungeonReachability.DIRECTIONS:
					var cell: Vector2i = exit + direction
					invalid.erase_at(cell.x, cell.y)
					invalid.set_terrain(cell.x, cell.y, "wall")
			"border":
				invalid.terrain[0][0] = "floor"
			"monster":
				invalid.entities = invalid.entities + [{"id": "invalid_monster", "type": "monster", "x": exit.x, "y": exit.y, "properties": {"monster_id": "skeleton"}}]
		AdventureOfferPassport.seal(invalid, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
		assert(not DungeonGenerationValidator.validate_skeleton(invalid).ok, change)
		assert(AdventureOfferPassport.matches_variant(invalid.to_dict(), variant, original.map_id))
		result.maps[1] = invalid
		assert(not session.adventure_publish_offer_geometry(result), change)
		assert(_canonical(session.progress_snapshot()) == pristine)
	result.maps[1] = original
	var oversized: Dictionary = job.request.duplicate(true)
	oversized.count = AdventureProfile.MAX_OFFER_COUNT + 1
	assert(not AdventureOfferParameters.valid_request(oversized))
	assert(AdventureGeometryAdapter.prepare(oversized, session.expedition.expedition_id, 1, session.expedition.revision).is_empty())
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var old_count := profile.secret_area_count
	var old_limit := profile.max_attempts
	profile.secret_area_count = 2
	profile.max_attempts = 3
	var impossible: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(12, 12), "catacombs", 42).parameters
	profile.secret_area_count = old_count
	profile.max_attempts = old_limit
	var broken := job.duplicate(true)
	broken.inputs[1].parameters = impossible
	var failure := AdventureGeometryAdapter.generate(broken)
	assert(not failure.ok and failure.offer_index == 1 and not failure.has("maps"))
	var first := DungeonGenerationService.generate(job.inputs[0].parameters)
	assert(failure.attempts == first.attempts + 3)
	assert(not session.adventure_publish_offer_geometry(failure))
	assert(_canonical(session.progress_snapshot()) == pristine)
	var cancellation := DungeonGenerationService.Cancellation.new()
	cancellation.cancel()
	var cancelled := AdventureGeometryAdapter.generate(job, cancellation)
	assert(not cancelled.ok and cancelled.error == "cancelled" and cancelled.attempts == 0 and not cancelled.has("maps"))
	assert(session.adventure_publish_offer_geometry(result))
	var snapshot := session.progress_snapshot()
	var disconnected := DungeonMap.from_dict(original.to_dict())
	var exit_cell := disconnected.find_entity_position("stairs_down")
	assert(disconnected.erase_at(exit_cell.x, exit_cell.y))
	AdventureOfferPassport.seal(disconnected, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	snapshot.expedition.offers[1] = disconnected.to_dict()
	assert(GameSession.from_progress_snapshot(snapshot, {}) == null)
	print("Offer validation: resealed invalid geometry, missing exit, invalid border, content, bounded retries and cancellation OK")


func _test_mandatory_secret() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	for y in range(1, 7):
		if y != 3:
			assert(dungeon.set_terrain(4, y, "wall"))
	assert(dungeon.place_entity("player_spawn", 2, 3))
	assert(dungeon.place_entity("stairs_down", 6, 3))
	assert(dungeon.place_entity("door", 4, 3, {"secret": true}))
	var reach := DungeonReachability.analyze(dungeon)
	assert(reach.possible.has(Vector2i(6, 3)) and not reach.reachable.has(Vector2i(6, 3)))
	assert(DungeonGenerationValidator.validate_skeleton(dungeon).error == "invalid_geometry_connectivity")
	print("Mandatory secret route rejected")


func _test_compaction(size: int) -> void:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = AdventureSizeProfile.new()
	profile.size_profile.minimum_size = Vector2i(size, size)
	profile.size_profile.maximum_size = Vector2i(size, size)
	var session := GameSession.create_adventure(profile, 17, "quiet_descent")
	assert(session != null and session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var generated := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	assert(generated.ok and session.adventure_publish_offer_geometry(generated))
	var all_offers := session.expedition.offers()
	var chosen: Dictionary = all_offers[2]
	assert(session.adventure_confirm_selection(session.expedition.revision, chosen.id))
	var saved := session.progress_snapshot()
	assert(saved.expedition.selected_map == {"id": chosen.id})
	assert(saved.expedition.offers.size() == 3)
	var legacy := saved.duplicate(true)
	legacy.expedition.selected_map = chosen.duplicate(true)
	var migrated := GameSession.from_progress_snapshot(legacy, {})
	assert(migrated != null and _canonical(migrated.progress_snapshot()) == _canonical(saved))
	session = _roundtrip(session)
	assert(session != null and session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(_canonical(session.expedition.offers()) == _canonical(all_offers))
	assert(session.adventure_confirm_selection(session.expedition.revision, all_offers[1].id))
	assert(session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(session.adventure_confirm_selection(session.expedition.revision, chosen.id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	var compact := session.progress_snapshot()
	assert(compact.expedition.offers.size() == 1 and compact.expedition.offers[0].id == chosen.id)
	assert(compact.expedition.selected_map == {"id": chosen.id})
	assert(not compact.expedition.selected_map.has("terrain"))
	legacy = compact.duplicate(true)
	legacy.expedition.offers = all_offers.duplicate(true)
	legacy.expedition.selected_map = chosen.duplicate(true)
	migrated = GameSession.from_progress_snapshot(legacy, {})
	assert(migrated != null and _canonical(migrated.progress_snapshot()) == _canonical(compact))
	assert(_canonical(migrated.expedition.selected_map().to_dict()) == _canonical(chosen))
	assert(JSON.stringify(compact.expedition).length() < JSON.stringify(legacy.expedition).length())
	assert(not migrated.adventure_back(migrated.expedition.revision, ExpeditionState.SELECTION))
	print("Offer compaction ", size, "x", size, ": reversible preparation, single geometry, legacy migration and exact restoration OK; bytes ", JSON.stringify(legacy.expedition).length(), " -> ", JSON.stringify(compact.expedition).length())


func _large_batch(seed_value: int) -> int:
	var profile := AdventureProfile.default_profile()
	var request := {"seed": str(seed_value), "count": profile.offer_count, "min_size": [64, 64], "max_size": [64, 64]}
	request["variants"] = AdventureOfferParameters.choose(request, profile.offer_profile)
	var state := ExpeditionState.create(seed_value)
	var job := AdventureGeometryAdapter.prepare(request, state.expedition_id, 1, 1)
	assert(not job.is_empty())
	var start := Time.get_ticks_usec()
	var result := AdventureGeometryAdapter.generate(job)
	var elapsed := Time.get_ticks_usec() - start
	assert(result.ok and result.maps.size() == profile.offer_count, str(result))
	var attempts_limit := 0
	var architectures := {}
	for index in range(result.maps.size()):
		var dungeon: DungeonMap = result.maps[index]
		var input: Dictionary = job.inputs[index]
		var metadata: Dictionary = input.parameters.to_dict()
		attempts_limit += int(metadata.settings.max_attempts)
		architectures[metadata.profile_id] = true
		assert(dungeon.width == 64 and dungeon.height == 64)
		assert(DungeonGenerationValidator.validate_skeleton(dungeon).ok)
		assert(AdventureOfferPassport.matches_variant(dungeon.to_dict(), request.variants[index], dungeon.map_id))
	assert(result.attempts >= profile.offer_count and result.attempts <= attempts_limit)
	assert(architectures.size() == profile.offer_count)
	print("Large offer batch: seed=", seed_value, " maps=", result.maps.size(), " attempts=", result.attempts, "/", attempts_limit, " generation_us=", elapsed)
	return elapsed


func _run() -> void:
	_test_rejections()
	_test_mandatory_secret()
	_test_compaction(8)
	_test_compaction(64)
	_large_batch(0)
	var baseline := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var orphan_baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var timings: Array[int] = []
	for seed_value in [1, 73, 113, 314, 999, 9007199254740993, -17, -999]:
		timings.append(_large_batch(seed_value))
		assert(int(Performance.get_monitor(Performance.OBJECT_COUNT)) == baseline)
		assert(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == orphan_baseline)
	print("Large batches: 9; maps: 27; object count stable: ", baseline, "; orphan nodes: ", orphan_baseline, "; max generation_us: ", timings.max())
	quit()

extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session(seed_value: int) -> GameSession:
	var session := GameSession.create_adventure(null, seed_value, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	return session


func _verify_maps(job: Dictionary, result: Dictionary) -> void:
	assert(result.ok, str(result))
	assert(result.maps.size() == job.request.count)
	var ids := {}
	for index in range(result.maps.size()):
		var dungeon: DungeonMap = result.maps[index]
		var input: Dictionary = job.inputs[index]
		var parameters: DungeonGenerationParameters = input.parameters
		var reference := DungeonGenerationService.generate(parameters)
		assert(reference.ok)
		var draft: DungeonGenerationDraft = reference.draft
		assert(dungeon.terrain == draft.map_data.terrain and dungeon.entities == draft.map_data.entities)
		assert(dungeon.metadata[DungeonGenerationParameters.METADATA_KEY] == parameters.to_dict())
		assert(dungeon.metadata.theme == draft.map_data.metadata.theme)
		assert(dungeon.width == parameters.to_dict().width and dungeon.height == parameters.to_dict().height)
		assert(not dungeon.map_id.is_empty() and not ids.has(dungeon.map_id))
		ids[dungeon.map_id] = true
		assert(AdventureOfferPassport.matches_materials(dungeon, input))
		for entity in dungeon.entities:
			assert(entity.type in ["player_spawn", "stairs_down", "door"])
			assert(DungeonMap.exit_target_id(entity).is_empty())
		var reachable := DungeonReachability.analyze(dungeon)
		assert(reachable.complete and reachable.reachable.has(dungeon.find_entity_position("stairs_down")))
		assert(not dungeon.random_population_configuration().enabled)
		assert(not dungeon.random_treasure_configuration().enabled)
		assert(not dungeon.random_trap_configuration().enabled)


func _snapshots(result: Dictionary) -> Array[Dictionary]:
	var snapshots: Array[Dictionary] = []
	for dungeon: DungeonMap in result.maps:
		snapshots.append(dungeon.to_dict().duplicate(true))
	return snapshots


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _roundtrip(session: GameSession) -> GameSession:
	return GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})


func _test_adapter() -> void:
	var count := 0
	for completed in [0, 1, 7, 23, 80, 105]:
		for seed_value in [0, 73, 9007199254740993]:
			var profile := AdventureProfile.default_profile()
			var previous := Vector2i.ZERO
			for index in range(completed):
				var next: Vector2i = profile.size_profile.range_after(previous).max_size
				if next == previous:
					break
				previous = next
			var bounds := profile.size_profile.range_after(previous)
			var request := {"seed": str(seed_value), "count": profile.offer_count, "min_size": [bounds.min_size.x, bounds.min_size.y], "max_size": [bounds.max_size.x, bounds.max_size.y], "size_policy": AdventureOfferParameters.SIZE_POLICY_BOUNDS}
			request["variants"] = AdventureOfferParameters.choose(request, profile.offer_profile)
			var state := ExpeditionState.create(seed_value)
			var job := AdventureGeometryAdapter.prepare(request, state.expedition_id, completed + 1, 1)
			assert(not job.is_empty())
			var result := AdventureGeometryAdapter.generate(job)
			_verify_maps(job, result)
			count += result.maps.size()
			if completed == 0:
				assert(_snapshots(result) == _snapshots(AdventureGeometryAdapter.generate(job)))
				var cancellation := DungeonGenerationService.Cancellation.new()
				cancellation.cancel()
				var cancelled := AdventureGeometryAdapter.generate(job, cancellation)
				assert(not cancelled.ok and cancelled.error == "cancelled" and not cancelled.has("maps"))
	print("Adapter geometry comparisons: ", count)


func _test_publication() -> void:
	var session := _session(73)
	var job := session.adventure_offer_geometry_job()
	var result := AdventureGeometryAdapter.generate(job)
	assert(result.ok)
	var invalid := job.duplicate(true)
	invalid.inputs[1].parameters = null
	var failed := AdventureGeometryAdapter.generate(invalid)
	assert(not failed.ok and failed.offer_index == 1 and not failed.has("maps"))
	assert(not session.adventure_publish_offer_geometry(failed))
	assert(session.expedition.offers().is_empty())
	var other := _session(73)
	assert(not other.adventure_publish_offer_geometry(result))
	assert(other.expedition.offers().is_empty())
	var gold_before := session.gold
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	var stale := result.duplicate()
	stale.revision = session.expedition.revision - 1
	assert(not session.adventure_publish_offer_geometry(stale))
	assert(session.expedition.offers().is_empty())
	assert(session.expedition.offer_request() == job.request)
	var restored := _roundtrip(session)
	assert(restored != null)
	var restored_job := restored.adventure_offer_geometry_job()
	var restored_result := AdventureGeometryAdapter.generate(restored_job)
	assert(_snapshots(result) == _snapshots(restored_result))
	assert(restored.adventure_publish_offer_geometry(restored_result))
	assert(not restored.adventure_publish_offer_geometry(restored_result))
	assert(restored.expedition.stage == ExpeditionState.SELECTION)
	assert(restored.expedition.offers() == _snapshots(restored_result))
	assert(restored.gold == gold_before and restored.map_data == null)
	var selected := _roundtrip(restored)
	assert(selected != null and _canonical(selected.expedition.offers()) == _canonical(restored.expedition.offers()))
	assert(selected.adventure_offer_geometry_job().is_empty())
	assert(not selected.adventure_back(selected.expedition.revision, ExpeditionState.HIRE))
	assert(not selected.adventure_finish_hiring(selected.expedition.revision))
	assert(selected.expedition.stage == ExpeditionState.SELECTION and selected.adventure_offer_geometry_job().is_empty())
	assert(_canonical(selected.expedition.offers()) == _canonical(restored.expedition.offers()))


func _run() -> void:
	_test_publication()
	_test_adapter()
	print("Adventure geometry adapter: common generator, materials, cancellation, snapshots and isolated publication OK")
	quit()

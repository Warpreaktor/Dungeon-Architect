extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _test_ranges(profile: AdventureSizeProfile) -> void:
	assert(profile.is_valid())
	assert(profile.range_after() == {"min_size": profile.minimum_size, "max_size": profile.minimum_size})
	assert(profile.range_after(Vector2i(-1, 0)).is_empty())
	var last := profile.minimum_size
	while true:
		var bounds := profile.range_after(last)
		assert(bounds.min_size == last)
		assert(profile.accepts_size(bounds.max_size))
		assert(bounds.max_size.x >= last.x and bounds.max_size.y >= last.y)
		if bounds.max_size == last:
			break
		last = bounds.max_size
	assert(profile.range_after(profile.maximum_size) == {"min_size": profile.maximum_size, "max_size": profile.maximum_size})


func _test_custom_resource() -> void:
	var custom := AdventureSizeProfile.new()
	custom.initial_side = 20
	custom.growth_percent = 10.0
	custom.maximum_side = 64
	assert(custom.range_after() == {"min_size": Vector2i(20, 20), "max_size": Vector2i(20, 20)})
	assert(custom.range_after(Vector2i(20, 20)) == {"min_size": Vector2i(20, 20), "max_size": Vector2i(22, 22)})
	assert(custom.range_after(Vector2i(21, 22)) == {"min_size": Vector2i(21, 22), "max_size": Vector2i(23, 24)})
	assert(custom.range_after(Vector2i(25, 30)).max_size == Vector2i(28, 33))
	assert(custom.range_after(Vector2i(63, 64)).max_size == Vector2i(64, 64))
	assert(custom.range_after(Vector2i(10, 10)) == custom.range_after())
	custom.initial_side = 40
	assert(custom.range_after().min_size == Vector2i(40, 40))
	assert(custom.range_after(Vector2i(40, 40)).max_size == Vector2i(44, 44))
	var path := "user://size_progression.tres"
	assert(ResourceSaver.save(custom, path) == OK)
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AdventureSizeProfile
	assert(loaded != null and loaded.is_valid())
	assert(loaded.range_after(Vector2i(40, 50)) == custom.range_after(Vector2i(40, 50)))
	loaded.maximum_side = 39
	assert(not loaded.is_valid() and loaded.range_after().is_empty())
	loaded.maximum_side = 64
	loaded.growth_percent = -1.0
	assert(not loaded.is_valid())
	loaded.growth_percent = 0.0
	assert(loaded.is_valid())
	assert(loaded.range_after(Vector2i(40, 50)).max_size == Vector2i(40, 50))
	assert(custom.is_valid())


func _map(id: String, size: Vector2i) -> DungeonMap:
	var map_ref := DungeonMap.create_blank(size.x, size.y)
	map_ref.map_id = id
	assert(map_ref.place_entity("player_spawn", 2, 2))
	assert(map_ref.place_entity("stairs_down", 3, 2))
	return map_ref


func _roundtrip(session: GameSession) -> GameSession:
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})
	assert(restored != null)
	return restored


func _finish_raid(session: GameSession, upper_choice: bool) -> void:
	var request := session.expedition.offer_request()
	var lower := Vector2i(int(request.min_size[0]), int(request.min_size[1]))
	var upper := Vector2i(int(request.max_size[0]), int(request.max_size[1]))
	var prefix := "size_raid_%d_" % session.expedition.next_raid_number
	var offers: Array[DungeonMap] = [_map(prefix + "small", lower), _map(prefix + "rectangle", Vector2i(lower.x, upper.y)), _map(prefix + "large", upper)]
	assert(not session.adventure_publish_offers(session.expedition.revision, [offers[0], offers[1], _map(prefix + "too_wide", upper + Vector2i(1, 0))]))
	assert(not session.adventure_publish_offers(session.expedition.revision, [offers[0], offers[1], _map(prefix + "too_short", lower - Vector2i(0, 1))]))
	assert(session.adventure_publish_offers(session.expedition.revision, offers))
	assert(session.adventure_confirm_selection(session.expedition.revision, offers[2 if upper_choice else 0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	if not session.expedition.active_progression().get("boss_id", "").is_empty():
		assert(not session.move_by(1, 0) and session.has_pending_encounter())
		assert(session.win_pending_encounter())
	else:
		assert(session.move_by(1, 0))
	assert(session.is_completed)
	assert(session.adventure_credit_exit(session.expedition.revision))
	assert(session.expedition.last_completed_size() == (upper if upper_choice else lower))
	assert(session.adventure_next_raid(session.expedition.revision))


func _test_expedition() -> void:
	var small := GameSession.create_adventure(null, 493, "quiet_descent")
	var large := GameSession.create_adventure(null, 493, "quiet_descent")
	assert(small.add_party_member(HeroCatalog.list_ids()[0]))
	assert(large.add_party_member(HeroCatalog.list_ids()[1]))
	large.gold += 500
	assert(large.add_party_member(HeroCatalog.list_ids()[2]))
	large.hero.health -= 1
	for completed in range(4):
		assert(small.expedition.completed_count == completed and large.expedition.completed_count == completed)
		assert(small.adventure_finish_hiring(small.expedition.revision))
		assert(large.adventure_finish_hiring(large.expedition.revision))
		var request := small.expedition.offer_request()
		for session in [small, large]:
			var current: Dictionary = session.expedition.offer_request()
			var bounds: Dictionary = session.adventure_profile.size_profile.range_after(session.expedition.last_completed_size())
			assert(current.min_size == [bounds.min_size.x, bounds.min_size.y])
			assert(current.max_size == [bounds.max_size.x, bounds.max_size.y])
		if small.expedition.last_completed_size() == large.expedition.last_completed_size():
			assert(request == large.expedition.offer_request())
		assert(not small.adventure_back(small.expedition.revision, ExpeditionState.HIRE))
		small = _roundtrip(small)
		assert(not small.adventure_finish_hiring(small.expedition.revision))
		assert(small.expedition.offer_request() == request)
		_finish_raid(small, false)
		_finish_raid(large, true)
		assert(small.expedition.last_completed_size() == small.adventure_profile.size_profile.minimum_size)
		var selected_size := large.expedition.last_completed_size()
		large = _roundtrip(large)
		assert(large.expedition.last_completed_size() == selected_size)
	assert(small.expedition.completed_count == 4 and large.expedition.completed_count == 4)
	if small.adventure_profile.size_profile.range_after(small.adventure_profile.size_profile.minimum_size).max_size != small.adventure_profile.size_profile.minimum_size:
		assert(large.expedition.last_completed_size().x > small.expedition.last_completed_size().x)


func _test_frozen_request() -> void:
	var session := GameSession.create_adventure(null, 842, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var original := session.expedition.offer_request()
	var snapshot := session.progress_snapshot()
	var cap := session.adventure_profile.size_profile.maximum_side
	snapshot.expedition.offer_request.max_size = [cap, cap]
	snapshot.expedition.offer_request.erase("size_policy")
	var legacy := GameSession.from_progress_snapshot(snapshot, {})
	assert(legacy != null and legacy.expedition.offer_request().max_size == [cap, cap])
	assert(not legacy.adventure_back(legacy.expedition.revision, ExpeditionState.HIRE))
	assert(not legacy.adventure_finish_hiring(legacy.expedition.revision))
	assert(legacy.expedition.offer_request().max_size == [cap, cap])
	var profile := session.adventure_profile.duplicate() as AdventureProfile
	profile.size_profile = profile.size_profile.duplicate() as AdventureSizeProfile
	profile.size_profile.growth_percent = 0.0
	session.adventure_profile = profile
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(session.expedition.offer_request() == original)
	assert(_roundtrip(session).expedition.offer_request() == original)


func _test_legacy_small_offers() -> void:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = AdventureSizeProfile.new()
	profile.size_profile.initial_side = 10
	profile.size_profile.maximum_side = profile.size_profile.initial_side
	var session := GameSession.create_adventure(profile, 841, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var original := session.expedition.offer_request()
	var restored := _roundtrip(session)
	assert(restored.expedition.offer_request() == original)
	assert(restored.adventure_profile.size_profile.minimum_size == AdventureProfile.default_profile().size_profile.minimum_size)
	var generated := AdventureGeometryAdapter.generate(restored.adventure_offer_geometry_job())
	assert(generated.ok)
	for map_ref: DungeonMap in generated.maps:
		assert(Vector2i(map_ref.width, map_ref.height) == profile.size_profile.minimum_size)
	assert(restored.adventure_publish_offers(restored.expedition.revision, generated.maps))
	restored = _roundtrip(restored)
	assert(ExpeditionPreparation._signature(restored.expedition.offer_request()) == ExpeditionPreparation._signature(original))
	assert(restored.adventure_confirm_selection(restored.expedition.revision, generated.maps[0].map_id))
	assert(ExpeditionPreparation._signature(_roundtrip(restored).expedition.offer_request()) == ExpeditionPreparation._signature(original))
	var next := _roundtrip(session)
	_finish_raid(next, false)
	assert(next.adventure_finish_hiring(next.expedition.revision))
	var base := next.adventure_profile.size_profile.initial_side
	assert(next.expedition.offer_request().min_size == [base, base])


func _test_invalid_profile() -> void:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = profile.size_profile.duplicate() as AdventureSizeProfile
	var session := GameSession.create_adventure(profile, 543, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	profile.size_profile.maximum_side = profile.size_profile.initial_side - 1
	var before := session.progress_snapshot()
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(session.progress_snapshot() == before)


func _run() -> void:
	_test_ranges(AdventureProfile.default_profile().size_profile)
	_test_custom_resource()
	_test_expedition()
	_test_frozen_request()
	_test_legacy_small_offers()
	_test_invalid_profile()
	print("Adventure size progression OK")
	quit()

extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _roundtrip(session: GameSession) -> GameSession:
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {})
	assert(restored != null)
	return restored


func _legacy(session: GameSession) -> Dictionary:
	var snapshot := session.progress_snapshot()
	snapshot.expedition.erase("difficulty_id")
	snapshot.expedition.erase("legacy_difficulty")
	return snapshot


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var result := DungeonMap.create_blank(size.x, size.y)
	result.map_id = id
	assert(result.place_entity("player_spawn", 2, 2))
	assert(result.place_entity("stairs_down", 3, 2))
	return result


func _offers(session: GameSession, prefix: String) -> void:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	assert(session.adventure_publish_offers(session.expedition.revision, [_map(prefix + "a"), _map(prefix + "b"), _map(prefix + "c")]))


func _test_lock() -> void:
	var session := GameSession.create_adventure(null, 123)
	var state := session.expedition
	var store := ProgressSaveStore.new("user://difficulty_lock_%d" % Time.get_ticks_usec(), "user://difficulty_lock_campaigns")
	assert(state.needs_difficulty() and state.difficulty_id.is_empty())
	assert(not store.save_game(session, {}, 1))
	assert(not session.adventure_hire(state.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(not session.adventure_finish_hiring(state.revision))
	assert(not session.adventure_confirm_difficulty(state.revision, "unknown"))
	assert(not session.adventure_confirm_difficulty(state.revision + 1, "inferno"))
	assert(session.adventure_confirm_difficulty(state.revision, "quiet_descent"))
	assert(not session.adventure_confirm_difficulty(state.revision, "quiet_descent"))
	assert(not session.adventure_confirm_difficulty(state.revision, "inferno"))
	assert(store.save_game(session, {}, 1), store.last_error)
	session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	state = session.expedition
	assert(state.difficulty_id == "quiet_descent" and not state.needs_difficulty())
	assert(session.adventure_hire(state.revision, HeroCatalog.DEFAULT_HERO_ID))
	_offers(session, "first_")
	var offers := state.offers()
	assert(not session.adventure_confirm_selection(state.revision, "first_a", "inferno"))
	assert(session.adventure_confirm_selection(state.revision, "first_a"))
	var first_job: Dictionary = state.generation_request().job
	assert(first_job.difficulty_id == state.difficulty_id and first_job.has("difficulty_configuration"))
	assert(state.shop_snapshot().initialized)
	var shop := state.shop_snapshot()
	assert(not session.adventure_back(state.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_difficulty(state.revision, "inferno"))
	assert(not session.adventure_confirm_selection(state.revision, "first_b", "inferno"))
	assert(not session.adventure_confirm_selection(state.revision, "first_b"))
	assert(state.generation_request().job.id == first_job.id)
	assert(state.generation_request().job.seed == first_job.seed)
	assert(state.offers() == offers and state.shop_snapshot() == shop)
	var invalid := session.progress_snapshot()
	invalid.expedition.difficulty_id = "inferno"
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	var ready := ExpeditionPreparation.compute(state.generation_request())
	assert(not ready.is_empty())
	assert(session.adventure_publish_generation(state.revision, ready))
	assert(not session.adventure_back(state.revision, ExpeditionState.HIRE))
	assert(not session.adventure_confirm_difficulty(state.revision, "inferno"))
	assert(not session.adventure_back(state.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_selection(state.revision, "first_b"))
	assert(state.generation_request().job.status == ExpeditionPreparation.READY)
	session = _roundtrip(session)
	state = session.expedition
	assert(session.adventure_begin_exploration(state.revision))
	assert(not session.adventure_confirm_difficulty(state.revision, "inferno"))
	assert(session.move_by(1, 0) and session.is_completed)
	assert(session.adventure_credit_exit(state.revision))
	assert(state.record_difficulty_id() == "quiet_descent")
	assert(session.adventure_next_raid(state.revision))
	assert(state.difficulty_id == "quiet_descent" and state.selected_difficulty_id.is_empty())
	assert(not state.needs_difficulty() and not session.adventure_confirm_difficulty(state.revision, "inferno"))
	assert(not state.shop_snapshot().initialized and state.generation_request().is_empty())
	session = _roundtrip(session)
	assert(session.expedition.record_difficulty_id() == "quiet_descent")


func _test_migration() -> void:
	var session := GameSession.create_adventure(null, 321, "unfriendly_depths")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	_offers(session, "old_")
	var old := _legacy(session)
	old.expedition.stage = ExpeditionState.HIRE
	var restored := GameSession.from_progress_snapshot(old, {})
	assert(restored != null and restored.expedition.needs_difficulty())
	assert(restored.expedition.stage == ExpeditionState.SELECTION and restored.party.size() == 1)
	assert(not restored.adventure_confirm_selection(restored.expedition.revision, "old_a"))
	assert(restored.adventure_confirm_difficulty(restored.expedition.revision, "inferno"))
	assert(restored.expedition.offers() == session.expedition.offers())
	assert(restored.adventure_confirm_selection(restored.expedition.revision, "old_b"))
	assert(restored.expedition.generation_request().difficulty_id == "inferno")
	assert(session.adventure_confirm_selection(session.expedition.revision, "old_a"))
	old = _legacy(session)
	restored = GameSession.from_progress_snapshot(old, {})
	assert(restored != null and restored.expedition.difficulty_id == "unfriendly_depths")
	assert(restored.expedition.record_difficulty_id() == "unfriendly_depths")
	assert(restored.expedition.generation_request() == session.expedition.generation_request())
	old.expedition.history = [{"raid_number": 1, "map_id": "completed_a", "difficulty_id": "quiet_descent", "statistics": {"steps": 4}}]
	old.expedition.completed_count = 1
	old.expedition.next_raid_number = 2
	old.expedition.offer_request = {}
	old.expedition.shop = ExpeditionShopState.empty(session.expedition._raid_seed("shop", 2))
	for key in ["contract_version", "algorithm_versions", "expedition_id", "completed_count", "geometry", "input_hash"]:
		old.expedition.generation.erase(key)
	old.expedition.generation.raid_number = 2
	restored = GameSession.from_progress_snapshot(old, {})
	assert(restored != null and restored.expedition.difficulty_id == "unfriendly_depths")
	assert(restored.expedition.record_difficulty_id().is_empty() and restored.expedition.history == ExpeditionState.restore_history(old.expedition.history))
	assert(not restored.adventure_confirm_difficulty(restored.expedition.revision, "quiet_descent"))
	assert(_roundtrip(restored).expedition.record_difficulty_id().is_empty())


func _run() -> void:
	_test_lock()
	_test_migration()
	print("Adventure difficulty lock: OK")
	quit()

extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session(seed_value: int, prefix: String) -> GameSession:
	var session := GameSession.create_adventure(null, seed_value, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "%s_%d" % [prefix, index]
		assert(map_ref.place_entity("player_spawn", 1, 1, {}, "entry"))
		assert(map_ref.place_entity("stairs_down", 6, 6, {}, "exit"))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	return session


func _wait_unpublished(worker: ExpeditionGenerationWorker) -> void:
	assert(worker.is_running())
	var deadline := Time.get_ticks_msec() + 30000
	while worker._thread.is_alive() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
	assert(not worker._thread.is_alive())
	assert(worker.is_running())


func _run() -> void:
	var folder := "user://generation_cancellation_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var first := _session(123, "cancel_first")
	var second := _session(456, "cancel_second")
	assert(store.save_game(first, {}, 1), store.last_error)
	assert(store.save_game(second, {}, 2), store.last_error)
	var menu: MainMenu = load("res://scenes/ui/menu/main_menu.tscn").instantiate()
	menu._save_store = store
	menu._maps_directory = folder.path_join("maps")
	root.add_child(menu)
	await menu.transition_finished
	await process_frame
	menu.set_process(false)
	var launches: Array[GameSession] = []
	menu.continue_game_requested.connect(func(session: GameSession) -> void: launches.append(session))
	menu._resume_session(first)
	var worker := menu._content_worker
	var original := first.expedition.generation_request()
	var shop := first.expedition.shop_snapshot()
	var party := first.party_state_snapshot()
	assert(not first.adventure_back(first.expedition.revision, ExpeditionState.SELECTION))
	assert(not first.adventure_confirm_selection(first.expedition.revision, "cancel_first_1"))
	assert(first.expedition.generation_request() == original and first.expedition.shop_snapshot() == shop)
	menu._start_adventure_from_shop()
	assert(first.expedition.departure_confirmed and menu._adventure_launch_requested)
	_wait_unpublished(worker)
	var old_scope := worker._scope.duplicate()
	assert(first.flush_autosave())
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.expedition.departure_confirmed)
	assert(restored.expedition.revision == first.expedition.revision)
	assert(ExpeditionPreparation._signature(restored.expedition.generation_request()) == ExpeditionPreparation._signature(original))
	var restored_party := restored.party_state_snapshot()
	party.erase("inventory_member_index")
	restored_party.erase("inventory_member_index")
	assert(restored.expedition.shop_snapshot() == shop and restored_party == party)
	menu._resume_session(restored)
	assert(worker._cancellation.is_cancelled() and menu._adventure_launch_requested)
	assert(not menu._shop_view.visible and menu._adventure_loading.visible)
	assert(not first.autosave_failed.is_connected(menu._on_stage_save_failed))
	assert(restored.autosave_failed.is_connected(menu._on_stage_save_failed))
	assert(old_scope.owner_id != menu._current_generation_scope().owner_id)
	menu._poll_adventure_generation()
	assert(worker.matches_scope(menu._current_generation_scope()) and launches.is_empty())
	assert(restored.expedition._generation.status == ExpeditionPreparation.PENDING)
	_wait_unpublished(worker)
	menu._resume_session(second)
	assert(worker._cancellation.is_cancelled() and not menu._adventure_launch_requested)
	menu._poll_adventure_generation()
	assert(worker.matches_scope(menu._current_generation_scope()))
	assert(second.expedition._generation.status == ExpeditionPreparation.PENDING and launches.is_empty())
	_wait_unpublished(worker)
	menu._leave_adventure_stage()
	assert(menu._adventure_stage_session == null and worker._cancellation.is_cancelled())
	menu._poll_adventure_generation()
	assert(not worker.is_running() and second.expedition._generation.status == ExpeditionPreparation.PENDING)
	var reopened := store.load_game({}, PlaythroughCategory.ADVENTURE, 2)
	assert(reopened != null and not reopened.expedition.departure_confirmed, store.last_error)
	menu._resume_session(reopened)
	assert(menu._shop_view.visible and worker.matches_scope(menu._current_generation_scope()))
	_wait_unpublished(worker)
	menu._poll_adventure_generation()
	assert(not worker.is_running() and reopened.expedition._generation.status == ExpeditionPreparation.READY and launches.is_empty())
	assert(reopened.flush_autosave())
	menu._resume_session(restored)
	assert(worker.is_running() and menu._adventure_launch_requested and not menu._shop_view.visible)
	assert(restored.flush_autosave())
	root.remove_child(menu)
	assert(not worker.is_running() and not menu._adventure_launch_requested)
	assert(restored.expedition._generation.status == ExpeditionPreparation.PENDING and launches.is_empty())
	menu.queue_free()
	await process_frame
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	print("Adventure generation cancellation: locked selection, confirmed departure, same-save replacement, foreign session, exit, reload, shutdown OK")
	quit()

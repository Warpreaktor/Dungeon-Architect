extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session(seed_value: int, prefix: String) -> GameSession:
	var session := GameSession.create_adventure(null, seed_value, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var map_ref := DungeonMap.create_blank(8, 8)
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
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	menu._save_store = store
	menu._maps_directory = folder.path_join("maps")
	root.add_child(menu)
	await menu.transition_finished
	await process_frame
	var launches: Array[GameSession] = []
	menu.continue_game_requested.connect(func(session: GameSession) -> void: launches.append(session))
	menu._resume_session(first)
	var worker := menu._content_worker
	var original := first.expedition.generation_request()
	var shop := first.expedition.shop_snapshot()
	var party := first.party_state_snapshot()
	menu._start_adventure_from_shop()
	assert(menu._adventure_launch_requested)
	# A finished, uncollected result is just as stale as a running task.
	_wait_unpublished(worker)
	menu._return_to_adventure_selection()
	assert(worker._cancellation.is_cancelled() and not menu._adventure_launch_requested)
	assert(first.expedition.stage == ExpeditionState.SELECTION)
	assert(first.adventure_confirm_selection(first.expedition.revision, "cancel_first_1"))
	menu._show_adventure_stage()
	assert(worker.is_running() and worker._scope.job_id == original.job.id)
	var intermediate := first.expedition.generation_request()
	assert(intermediate.job.id != original.job.id)
	menu._return_to_adventure_selection()
	assert(first.adventure_confirm_selection(first.expedition.revision, "cancel_first_0"))
	menu._show_adventure_stage()
	assert(worker._scope.job_id == original.job.id and worker._cancellation.is_cancelled())
	assert(first.expedition.generation_request().job.seed == original.job.seed)
	assert(first.expedition.shop_snapshot() == shop and first.party_state_snapshot() == party)
	menu._poll_adventure_generation()
	assert(worker.matches_scope(menu._current_generation_scope()))
	assert(first.expedition._generation.status == ExpeditionPreparation.PENDING and launches.is_empty())
	_wait_unpublished(worker)
	menu._start_adventure_from_shop()
	assert(not first.adventure_back(first.expedition.revision, ExpeditionState.HIRE))
	menu._return_to_adventure_selection()
	assert(worker._cancellation.is_cancelled() and not menu._adventure_launch_requested)
	menu._poll_adventure_generation()
	assert(not worker.is_running() and first.expedition.stage == ExpeditionState.SELECTION and launches.is_empty())
	assert(first.adventure_confirm_selection(first.expedition.revision, "cancel_first_0"))
	menu._show_adventure_stage()
	assert(first.flush_autosave())
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null, store.last_error)
	assert(restored.expedition.revision == first.expedition.revision)
	assert(ExpeditionPreparation._signature(restored.expedition.generation_request()) == ExpeditionPreparation._signature(first.expedition.generation_request()))
	var old_scope := worker._scope.duplicate()
	menu._start_adventure_from_shop()
	_wait_unpublished(worker)
	menu._resume_session(restored)
	assert(worker._cancellation.is_cancelled() and not menu._adventure_launch_requested)
	assert(not first.autosave_failed.is_connected(menu._on_stage_save_failed))
	assert(restored.autosave_failed.is_connected(menu._on_stage_save_failed))
	assert(old_scope.owner_id != menu._current_generation_scope().owner_id)
	menu._poll_adventure_generation()
	assert(worker.matches_scope(menu._current_generation_scope()) and launches.is_empty())
	assert(restored.expedition._generation.status == ExpeditionPreparation.PENDING)
	_wait_unpublished(worker)
	menu._start_adventure_from_shop()
	assert(restored.flush_autosave())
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
	assert(reopened != null, store.last_error)
	menu._resume_session(reopened)
	assert(worker.matches_scope(menu._current_generation_scope()))
	_wait_unpublished(worker)
	menu._poll_adventure_generation()
	assert(not worker.is_running() and reopened.expedition._generation.status == ExpeditionPreparation.READY and launches.is_empty())
	assert(reopened.flush_autosave())
	menu._resume_session(restored)
	assert(worker.is_running())
	menu._start_adventure_from_shop()
	assert(restored.flush_autosave())
	root.remove_child(menu)
	assert(not worker.is_running() and not menu._adventure_launch_requested)
	assert(restored.expedition._generation.status == ExpeditionPreparation.PENDING and launches.is_empty())
	menu.queue_free()
	await process_frame
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	print("Adventure generation cancellation: reselection, locked hiring, same-save replacement, foreign session, exit, reload, shutdown OK")
	quit()

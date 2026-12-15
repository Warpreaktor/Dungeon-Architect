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


func _wait_worker(menu: MainMenu) -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while menu._content_worker._thread.is_alive() and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(not menu._content_worker._thread.is_alive())


func _wait_save(session: GameSession) -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while session._autosave.has_pending_write() and Time.get_ticks_msec() < deadline:
		session.poll_autosave()
		await process_frame
	assert(not session._autosave.has_pending_write())
	assert(session._autosave.last_error.is_empty(), session._autosave.last_error)


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var folder := "user://generation_loading_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var session := _session(345, "loading")
	assert(store.save_game(session, {}, 1), store.last_error)
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	menu._save_store = store
	menu._maps_directory = folder.path_join("maps")
	root.add_child(menu)
	await menu.transition_finished
	menu.set_process(false)
	menu._resume_session(session)
	var screen := menu._adventure_loading
	var launches: Array[GameSession] = []
	var disk_before_launch: Array[Dictionary] = []
	menu.continue_game_requested.connect(func(run: GameSession) -> void:
		launches.append(run)
		disk_before_launch.append(store._read_snapshot(store.slot_path(PlaythroughCategory.ADVENTURE, run.save_slot_id())))
	)
	var worker := menu._content_worker
	var thread := worker._thread
	var request := session.expedition.generation_request()
	var shop := session.expedition.shop_snapshot()
	var party := session.party_state_snapshot()
	party.erase("inventory_member_index")
	assert(menu._shop_view.visible and not screen.visible and worker.is_running())
	menu._shop_view._shop_start.pressed.emit()
	assert(menu._shop_view._shop_confirmation.visible and not session.expedition.departure_confirmed)
	menu._shop_view._shop_confirmation.get_cancel_button().pressed.emit()
	assert(menu._shop_view.visible and not session.expedition.departure_confirmed)
	menu._shop_view._shop_start.pressed.emit()
	menu._shop_view._shop_confirmation.get_ok_button().pressed.emit()
	assert(screen.visible and not menu._shop_view.visible and menu._adventure_launch_requested)
	assert(session.expedition.departure_confirmed)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "loading_1"))
	assert(screen._timer.time_left > 0 and not screen._status.text.is_empty())
	var scope := menu._adventure_launch_scope.duplicate()
	menu._start_adventure_from_shop()
	assert(worker._thread == thread and menu._adventure_launch_scope == scope)
	var first_message := screen._status.text
	seed(18473)
	var expected_random := randi()
	seed(18473)
	screen._timer.timeout.emit()
	assert(screen._status.text != first_message and randi() == expected_random)
	assert(session.expedition.generation_request() == request)
	for dimensions in [Vector2i(1280, 800), Vector2i(640, 360), Vector2i(360, 640), Vector2i(600, 900)]:
		root.size = dimensions
		for frame in range(3):
			await process_frame
		var bounds := Rect2(Vector2.ZERO, Vector2(dimensions))
		assert(bounds.encloses(screen._status.get_global_rect()), str(dimensions))
		assert(bounds.encloses(screen._back.get_global_rect()), str(dimensions))
	assert(screen._back.text == "Сохранить и выйти")
	screen._back.pressed.emit()
	assert(not screen.visible and screen._timer.is_stopped() and not menu._shop_view.visible)
	assert(not menu._adventure_launch_requested and menu._adventure_stage_session == null)
	assert(worker._cancellation.is_cancelled())
	session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(session != null and session.expedition.departure_confirmed)
	assert(ExpeditionPreparation._signature(session.expedition.generation_request()) == ExpeditionPreparation._signature(request))
	menu._resume_session(session)
	assert(screen.visible and not menu._shop_view.visible and menu._adventure_launch_requested)
	await _wait_worker(menu)
	menu._poll_adventure_generation()
	assert(worker.is_running())
	await _wait_worker(menu)
	menu._poll_adventure_generation()
	assert(not worker.is_running() and session.expedition._generation.status == ExpeditionPreparation.READY)
	assert(session._autosave.has_pending_write())
	menu._try_finish_adventure_launch()
	assert(launches.is_empty() and screen.visible and session.map_data == null)
	await _wait_save(session)
	var ready := session.expedition.generation_request()
	var saved := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(saved != null and saved.expedition.departure_confirmed and ExpeditionPreparation._signature(saved.expedition.generation_request()) == ExpeditionPreparation._signature(ready))
	var party_after := session.party_state_snapshot()
	party_after.erase("inventory_member_index")
	assert(session.expedition.shop_snapshot() == shop and party_after == party)
	menu._try_finish_adventure_launch()
	assert(launches.size() == 1 and launches[0] == session and not screen.visible)
	assert(session.expedition.stage == ExpeditionState.EXPLORATION and session.map_data != null)
	assert(disk_before_launch[0].expedition.stage == ExpeditionState.PREPARATION)
	assert(disk_before_launch[0].expedition.generation.status == ExpeditionPreparation.READY)
	menu._try_finish_adventure_launch()
	menu._start_adventure_from_shop()
	assert(launches.size() == 1 and not worker.is_running())
	assert(session.flush_autosave())
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)

	var other := _session(678, "loading_ready")
	var result := ExpeditionPreparation.compute(other.expedition.generation_request())
	assert(other.adventure_publish_generation(other.expedition.revision, result))
	assert(store.save_game(other, {}, 2), store.last_error)
	other = store.load_game({}, PlaythroughCategory.ADVENTURE, 2)
	assert(other != null)
	menu._resume_session(other)
	assert(not worker.is_running() and menu._shop_view.visible)
	var loading_shows: Array[bool] = []
	screen.visibility_changed.connect(func() -> void:
		if screen.visible:
			loading_shows.append(true)
	)
	var saved_order := other._save_order
	assert(store.has_saved_preparation(other))
	menu._start_adventure_from_shop()
	assert(screen.visible and not menu._shop_view.visible and other.expedition.departure_confirmed)
	await _wait_save(other)
	menu._try_finish_adventure_launch()
	assert(launches.size() == 2 and launches[1] == other and not loading_shows.is_empty())
	assert(int(disk_before_launch[1].save_order) > saved_order and disk_before_launch[1].expedition.departure_confirmed)
	assert(other.flush_autosave())
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)

	var failure := _session(789, "loading_failure")
	assert(store.save_game(failure, {}, 3), store.last_error)
	menu._resume_session(failure)
	menu._start_adventure_from_shop()
	await _wait_worker(menu)
	await _wait_save(failure)
	var temp_path := store.slot_path(PlaythroughCategory.ADVENTURE, 3, ProgressSaveStore.TEMP_FILE)
	assert(ProgressSaveStore.reserve_writer(temp_path, 8123))
	menu._poll_adventure_generation()
	menu._try_finish_adventure_launch()
	assert(failure.expedition._generation.status == ExpeditionPreparation.READY and failure.map_data == null)
	assert(launches.size() == 2 and screen.visible and not menu._shop_view.visible and screen._retry.visible)
	var failed_ready := failure.expedition.generation_request()
	ProgressSaveStore.release_writer(temp_path, 8123)
	screen._retry.pressed.emit()
	assert(screen.visible and not worker.is_running() and failure.expedition.generation_request() == failed_ready)
	await _wait_save(failure)
	menu._try_finish_adventure_launch()
	assert(launches.size() == 3 and launches[2] == failure and failure.map_data != null)
	assert(failure.flush_autosave())
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await process_frame
	print("Adventure generation loading: confirmed departure, save and exit, timer, four layouts, persistence barrier, ready launch, save failure and retry OK")
	quit()

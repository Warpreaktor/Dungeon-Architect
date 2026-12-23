extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "user://lifecycle_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var map := DungeonMap.create_blank(12, 12)
	map.map_id = "lifecycle_floor"
	assert(map.place_entity("player_spawn", 2, 2))
	var maps := {map.map_id: map}
	var session := GameSession.start_for(map)
	assert(store.save_game(session, maps, 1))
	var neighbor := GameSession.start_for(map)
	assert(store.save_game(neighbor, maps, 2))
	var category := PlaythroughCategory.CAMPAIGN
	var other_token := store.slot_token(category, 2)
	session.enable_autosave(store, maps, true)
	var screen := (load("res://scenes/ui/editor/editor.tscn") as PackedScene).instantiate()
	assert(screen.configure_for_resume(session))
	screen._progress_save_store = store
	root.add_child(screen)
	await process_frame
	await process_frame
	assert(session.defer_cell_arrival)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_arrival())
	assert(store.load_game(maps, category, 1).player_pos == Vector2i(2, 2))
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var pending := store.load_game(maps, category, 1)
	assert(pending.has_pending_arrival() and pending.pending_arrival_cell() == Vector2i(3, 2))
	assert(GameActionResolver.complete_arrival(pending).accepted)
	assert(GameActionResolver.complete_arrival(session).accepted)
	assert(session.player_pos == pending.player_pos and session.steps == pending.steps)
	screen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var resumed := store.load_game(maps, category, 1)
	assert(resumed.player_pos == session.player_pos and resumed.steps == session.steps)
	assert(resumed.revealed == session.revealed)
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(store.load_game(maps, category, 1).player_pos == Vector2i(3, 2))
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert(store.load_game(maps, category, 1).player_pos == Vector2i(4, 2))
	var token := store.slot_token(category, 1)
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert(store.slot_token(category, 1) == token)

	session.gold += 5
	assert(session.checkpoint())
	assert(session._autosave._worker != null)
	assert(not store.save_game(session, maps))
	assert(not store.delete_slot(category, 1, store.slot_token(category, 1)))
	session.gold += 7
	assert(session.checkpoint())
	session.gold += 9
	assert(session.checkpoint())
	assert(session.flush_autosave())
	assert(session._autosave._worker == null and session._autosave._pending.is_empty())
	assert(store.load_game(maps, category, 1).gold == session.gold)
	assert(store.slot_token(category, 2) == other_token)
	assert(not FileAccess.file_exists(store.slot_path(category, 1, ProgressSaveStore.TEMP_FILE)))

	var adventure := GameSession.create_adventure(null, 42, "quiet_descent")
	assert(store.save_game(adventure, {}, 1))
	var menu: MainMenu = (load("res://scenes/ui/menu/main_menu.tscn") as PackedScene).instantiate()
	menu._save_store = store
	root.add_child(menu)
	await menu.transition_finished
	menu._resume_session(adventure)
	adventure.gold -= 5
	menu.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert(store.load_game({}, PlaythroughCategory.ADVENTURE, 1).gold == adventure.gold)
	adventure.gold -= 3
	menu._hero_selection._hire_exit_button.pressed.emit()
	assert(menu._home.visible and menu._adventure_stage_session == null)
	assert(store.load_game({}, PlaythroughCategory.ADVENTURE, 1).gold == adventure.gold)
	await _test_retry(store)
	menu.queue_free()
	await process_frame

	# The app's close request must use the same path as the in-game exit.
	var app := (load("res://scenes/app.tscn") as PackedScene).instantiate()
	root.add_child(app)
	root.remove_child(screen)
	app._show_screen(screen)
	assert(not auto_accept_quit)
	session.gold += 11
	var previous_dir := store.directory
	var blocker := folder.path_join("blocked")
	var writer := FileAccess.open(blocker, FileAccess.WRITE)
	assert(writer != null)
	writer.close()
	store.directory = blocker
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert(screen.game_session == session)
	await process_frame
	store.directory = previous_dir
	assert(store.load_game(maps, category, 1).gold != session.gold)
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert(store.load_game(maps, category, 1).gold == session.gold)
	print("Lifecycle saves: pause, focus loss, pending arrival, coalescing, slot isolation, stage exit and OS close OK")
	quit()


func _test_retry(store: ProgressSaveStore) -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "lifecycle_retry"
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("stairs_down", 3, 2))
	var maps := {map.map_id: map}
	var session := GameSession.start_for(map)
	assert(store.save_game(session, maps, 3))
	session.enable_autosave(store, maps, true)
	var screen := (load("res://scenes/ui/editor/editor.tscn") as PackedScene).instantiate()
	assert(screen.configure_for_resume(session))
	screen._progress_save_store = store
	root.add_child(screen)
	await process_frame
	await process_frame
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.is_completed)
	screen._show_victory_view()
	screen._victory_view.retry_requested.emit()
	var restarted: GameSession = screen.game_session
	assert(restarted != session and restarted.save_slot_id() == 4 and restarted._autosave != null)
	assert(store.load_game(maps, PlaythroughCategory.CAMPAIGN, 3).is_completed)
	assert(store.load_game(maps, PlaythroughCategory.CAMPAIGN, 4).steps == 0)
	assert(restarted._autosave.maps.has(map.map_id))
	screen.queue_free()
	await process_frame

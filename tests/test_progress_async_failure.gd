extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for category in [PlaythroughCategory.CAMPAIGN, PlaythroughCategory.ADVENTURE]:
		_test_retry(category)
	print("Asynchronous autosave: write failure, queued events, retry and backup recovery OK")
	quit()


func _test_retry(category: String) -> void:
	var folder := "user://async_failure_%s_%d" % [category, Time.get_ticks_usec()]
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var map_ref := DungeonMap.create_blank(8, 8)
	map_ref.map_id = "failure_floor"
	assert(map_ref.place_entity("player_spawn", 2, 2))
	var maps := {map_ref.map_id: map_ref} if category == PlaythroughCategory.CAMPAIGN else {}
	var session := GameSession.start_for(map_ref) if category == PlaythroughCategory.CAMPAIGN else GameSession.create_adventure(null, 91, "quiet_descent")
	session.gold = 10
	assert(store.save_game(session, maps, 1), store.last_error)
	session.gold = 20
	assert(store.save_game(session, maps), store.last_error)
	var primary := store.slot_path(category, 1)
	var backup := store.slot_path(category, 1, ProgressSaveStore.BACKUP_FILE)
	var temporary := store.slot_path(category, 1, ProgressSaveStore.TEMP_FILE)
	var before := FileAccess.get_file_as_string(primary)
	var previous := FileAccess.get_file_as_string(backup)
	assert(DirAccess.make_dir_absolute(temporary) == OK)
	session.enable_autosave(store, maps, true)
	var errors: Array[String] = []
	session.autosave_failed.connect(func(message: String): errors.append(message))
	session.gold = 30
	assert(session.checkpoint())
	session.gold = 40
	# The failed in-flight write may already have completed by this event.
	session.checkpoint()
	var deadline := Time.get_ticks_msec() + 30000
	while session._autosave.has_pending_write() and Time.get_ticks_msec() < deadline:
		session.poll_autosave()
		OS.delay_msec(5)
	assert(not errors.is_empty() and not session._autosave.last_error.is_empty())
	assert(FileAccess.get_file_as_string(primary) == before and FileAccess.get_file_as_string(backup) == previous)
	assert(store.load_game(maps, category, 1).gold == 20)
	assert(DirAccess.remove_absolute(temporary) == OK)
	assert(session.flush_autosave(), session._autosave.last_error)
	assert(session._autosave.last_error.is_empty() and not session._autosave.has_pending_write())
	assert(store.load_game(maps, category, 1).gold == 40)
	assert(FileAccess.get_file_as_string(backup) == before)
	assert(not FileAccess.file_exists(temporary))
	var file := FileAccess.open(primary, FileAccess.WRITE)
	assert(file != null)
	file.store_string("truncated")
	file.close()
	var recovered := store.load_game(maps, category, 1)
	assert(recovered != null and recovered.gold == 20)
	assert(store.save_game(recovered, maps), store.last_error)
	assert(store.load_game(maps, category, 1).gold == 20)
	print("Async failure recovery: ", category, " OK")

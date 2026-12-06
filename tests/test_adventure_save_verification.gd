extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "user://save_verification_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var session := GameSession.create_adventure(null, 42, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(store.save_game(session, {}, 1), store.last_error)
	var snapshot := session.progress_snapshot()
	store.prepare_metadata(snapshot, session, 1)
	var serialized := ProgressSaveStore.serialize_checked(snapshot)
	var verification := ProgressSaveStore.AdventureSaveVerification.verify(snapshot, serialized, 1)
	assert(verification != null and verification.matches(snapshot, serialized, 1))
	assert(not verification.matches(snapshot, serialized, 2))
	var altered := snapshot.duplicate(true)
	altered.expedition.stage = "invalid"
	var invalid := ProgressSaveStore.serialize_checked(altered)
	assert(not verification.matches(altered, serialized, 1))
	assert(not verification.matches(snapshot, invalid, 1))
	assert(ProgressSaveStore.AdventureSaveVerification.verify(altered, invalid, 1) == null)
	assert(store.save_game(session, {}, 1), store.last_error)
	var path := store.slot_path(PlaythroughCategory.ADVENTURE, 1)
	assert(store._validated_save_file(path, {}, PlaythroughCategory.ADVENTURE, 1))
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(invalid)
	file.close()
	assert(not store._validated_save_file(path, {}, PlaythroughCategory.ADVENTURE, 1))
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.expedition.expedition_id == session.expedition.expedition_id)
	print("Adventure save verification passed")
	quit()

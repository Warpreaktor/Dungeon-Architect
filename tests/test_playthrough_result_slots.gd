extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "user://result_slots_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder)
	var category := PlaythroughCategory.ADVENTURE
	var run := GameSession.create_adventure(null, 123, "quiet_descent")
	assert(store.save_game(run, {}, 1))
	assert(run.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(run.adventure_finish_hiring(run.expedition.revision))
	var offers: Array[DungeonMap] = []
	for index in range(run.adventure_profile.offer_count):
		var dungeon := DungeonMap.create_blank(8, 8)
		dungeon.map_id = "result_offer_%d" % index
		assert(dungeon.place_entity("player_spawn", 2, 2))
		assert(dungeon.place_entity("stairs_down", 6, 6))
		offers.append(dungeon)
	assert(run.adventure_publish_offers(run.expedition.revision, offers))
	assert(run.adventure_confirm_selection(run.expedition.revision, offers[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(run))
	assert(run.adventure_begin_exploration(run.expedition.revision))
	assert(store.save_game(run, {}), store.last_error)
	var other := GameSession.create_adventure(null, 456, "quiet_descent")
	assert(store.save_game(other, {}, 2))
	var other_token := store.slot_token(category, 2)
	var primary := store.slot_path(category, 1)
	var backup := store.slot_path(category, 1, ProgressSaveStore.BACKUP_FILE)
	var old_primary := FileAccess.get_file_as_string(primary)
	var old_backup := FileAccess.get_file_as_string(backup)
	var active_copy := store.load_game({}, category, 1)
	assert(active_copy != null)
	assert(not store.finalize_adventure(run))
	run.enable_autosave(store, {}, true)
	run.gold += 17
	assert(run.checkpoint() and run._autosave._worker != null)
	run.hero.health = 0
	run.record_casualties()
	assert(run.expedition.stage == ExpeditionState.RESULT)
	var result_directory := folder.path_join(ProgressSaveStore.RESULTS_DIRECTORY)
	_write(result_directory, "blocked")
	assert(not run.checkpoint())
	var pending_path := store.slot_path(category, 1, ProgressSaveStore.TEMP_FILE)
	assert(FileAccess.file_exists(pending_path))
	var pending_result := FileAccess.get_file_as_string(pending_path)
	var pending := JSON.parse_string(pending_result) as Dictionary
	assert(pending.stage == ExpeditionState.RESULT and pending.completed_count == 0)
	assert(AdventureRaidStatistics.valid_summary(pending.last_raid_statistics))
	var interrupted := ProgressSaveStore.new(folder)
	assert(interrupted.load_game({}, category, 1) == null)
	assert(interrupted.slot_occupied(category, 1))
	assert(not interrupted.save_game(active_copy, {}))
	assert(not interrupted.delete_slot(category, 1, interrupted.slot_token(category, 1)))
	assert(FileAccess.get_file_as_string(pending_path) == pending_result)
	assert(DirAccess.remove_absolute(result_directory) == OK)
	assert(interrupted.load_game({}, category, 1) == null)
	assert(interrupted.has_adventure_result(run.expedition.expedition_id))
	assert(FileAccess.get_file_as_string(interrupted.adventure_result_path(run.expedition.expedition_id)) == pending_result)
	assert(run.checkpoint(), run._autosave.last_error)
	assert(run._autosave._worker == null and run._autosave._pending.is_empty())
	run.poll_autosave()
	assert(not FileAccess.file_exists(store.slot_path(category, 1, ProgressSaveStore.TEMP_FILE)))
	var id := run.expedition.expedition_id
	assert(store.has_adventure_result(id))
	assert(not store.slot_occupied(category, 1) and store.first_free_slot(category) == 1)
	var result_path := store.adventure_result_path(id)
	var record_bytes := FileAccess.get_file_as_string(result_path)
	assert(JSON.parse_string(record_bytes).gold == run.gold)
	assert(JSON.parse_string(record_bytes).difficulty_id == "quiet_descent")
	assert(not JSON.parse_string(record_bytes).legacy_difficulty)
	assert(store.finalize_adventure(run))
	assert(FileAccess.get_file_as_string(result_path) == record_bytes)
	assert(store.slot_token(category, 2) == other_token)
	# Имитируем прерывание удаления после записи результата.
	_write(primary, old_primary)
	_write(backup, old_backup)
	var reopened := ProgressSaveStore.new(folder)
	assert(reopened.load_game({}, category, 1) == null)
	assert(not reopened.save_game(active_copy, {}))
	assert(not reopened.slot_occupied(category, 1))
	assert(not FileAccess.file_exists(primary) and not FileAccess.file_exists(backup))
	assert(reopened.save_game(GameSession.create_adventure(null, null, "quiet_descent"), {}, 1))
	assert(reopened.finalize_adventure(run))
	assert(reopened.slot_occupied(category, 1))
	assert(reopened.load_game({}, category, 1).expedition.expedition_id != id)
	assert(FileAccess.get_file_as_string(result_path) == record_bytes)
	print("Adventure result: durable record, slot removal, interrupted cleanup, stale save rejection and slot reuse OK")
	quit()


func _write(path: String, text: String) -> void:
	var writer := FileAccess.open(path, FileAccess.WRITE)
	assert(writer != null)
	writer.store_string(text)
	writer.close()

extends SceneTree

const CAMPAIGN := PlaythroughCategory.CAMPAIGN
const ADVENTURE := PlaythroughCategory.ADVENTURE

class CrashStore extends ProgressSaveStore:
	var phase := ""
	var marker := ""

	func _rename_file(source: String, destination: String) -> Error:
		var result_file := destination.get_base_dir().get_file() == RESULTS_DIRECTORY
		var backup := destination.ends_with(BACKUP_FILE)
		if (phase == "before_backup" and backup) or (phase == "first_publish" and not backup and not result_file) or (phase == "before_result" and result_file) or (phase == "replace_before" and not backup and not result_file):
			_stop()
		var error := super._rename_file(source, destination)
		if error == OK and ((phase == "after_backup" and backup) or (phase in ["after_publish", "replace_after"] and not backup and not result_file) or (phase == "after_result" and result_file)):
			_stop()
		return error

	func _publish_terminal_record(slot_id: int, record: Dictionary) -> bool:
		if phase == "intent_written_result":
			_stop()
		return super._publish_terminal_record(slot_id, record)

	func _remove_file(path: String) -> Error:
		var step := "intent" if path.ends_with(TEMP_FILE) else "backup" if path.ends_with(BACKUP_FILE) else "primary" if path.ends_with(SAVE_FILE) else ""
		if phase == "before_remove_%s_result" % step:
			_stop()
		var error := super._remove_file(path)
		if error == OK and phase == "after_remove_%s_result" % step:
			_stop()
		return error

	func _stop() -> void:
		var temporary := marker + ".tmp"
		assert(ProgressSaveStore.write_temporary(temporary, phase).is_empty())
		assert(DirAccess.rename_absolute(temporary, marker) == OK)
		OS.delay_msec(30000)


class FailedStore extends ProgressSaveStore:
	var fail_destination := ""

	func _rename_file(source: String, destination: String) -> Error:
		if destination == fail_destination:
			return ERR_FILE_CANT_WRITE
		return super._rename_file(source, destination)


func _initialize() -> void:
	call_deferred("_run")


func _map() -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var dungeon := DungeonMap.create_blank(size.x, size.y)
	dungeon.map_id = "atomic_floor"
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return dungeon


func _store(folder: String) -> ProgressSaveStore:
	return ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))


func _write(path: String, value: String) -> void:
	assert(ProgressSaveStore.write_temporary(path, value).is_empty())


func _ready_to_die(store: ProgressSaveStore) -> GameSession:
	var run := GameSession.create_adventure(null, 333, "quiet_descent")
	assert(store.save_game(run, {}, 1))
	assert(run.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(run.adventure_finish_hiring(run.expedition.revision))
	var offers: Array[DungeonMap] = []
	for index in range(run.adventure_profile.offer_count):
		var dungeon := _map()
		dungeon.map_id = "atomic_offer_%d" % index
		assert(dungeon.place_entity("stairs_down", 6, 6))
		offers.append(dungeon)
	assert(run.adventure_publish_offers(run.expedition.revision, offers))
	assert(run.adventure_confirm_selection(run.expedition.revision, offers[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(run))
	assert(run.adventure_begin_exploration(run.expedition.revision))
	assert(store.save_game(run, {}), store.last_error)
	return run


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "child":
		_child(args[1], args[2])
		quit(2)
		return
	var folder := "user://atomic_%d" % Time.get_ticks_usec()
	_test_integrity_and_stale(folder.path_join("integrity"))
	_test_failed_publication(folder.path_join("failure"))
	_test_result_recovery(folder.path_join("result_integrity"))
	if OS.has_feature("linux") or OS.has_feature("windows") or OS.has_feature("macos"):
		for phase in ["before_backup", "after_backup", "after_publish", "first_publish", "replace_before", "replace_after", "intent_written_result", "before_result", "after_result",
			"before_remove_intent_result", "after_remove_intent_result", "before_remove_backup_result",
			"after_remove_backup_result", "before_remove_primary_result", "after_remove_primary_result"]:
			_test_kill(folder.path_join(phase), phase)
	print("Atomic saves: integrity, revision ownership, failed writes and process interruptions OK")
	quit()


func _test_integrity_and_stale(folder: String) -> void:
	var store := _store(folder)
	var dungeon := _map()
	var maps := {dungeon.map_id: dungeon}
	var run := GameSession.start_for(dungeon)
	run.gold = 10
	assert(store.save_game(run, maps, 1), store.last_error)
	var stale := store.load_game(maps, CAMPAIGN, 1)
	run.gold = 20
	assert(store.save_game(run, maps))
	var primary := store.slot_path(CAMPAIGN, 1)
	var before := FileAccess.get_file_as_string(primary)
	stale.gold = 99
	assert(not store.save_game(stale, maps))
	assert(FileAccess.get_file_as_string(primary) == before)
	# A syntactically valid modification must fail the integrity check.
	var damaged := before.replace('"gold": 20', '"gold": 90')
	assert(damaged != before and JSON.parse_string(damaged) is Dictionary)
	_write(primary, damaged)
	var restored := store.load_game(maps, CAMPAIGN, 1)
	assert(restored != null and restored.gold == 10)
	assert(store.save_game(restored, maps))
	# A verified, complete temporary snapshot is the last usable copy if both committed copies are corrupt.
	restored.gold = 33
	var pending := restored.progress_snapshot()
	store.prepare_metadata(pending, restored, 1)
	_write(store.slot_path(CAMPAIGN, 1, ProgressSaveStore.TEMP_FILE), ProgressSaveStore.serialize_checked(pending))
	_write(primary, "broken")
	_write(store.slot_path(CAMPAIGN, 1, ProgressSaveStore.BACKUP_FILE), "broken")
	restored = store.load_game(maps, CAMPAIGN, 1)
	assert(restored != null and restored.gold == 33)
	assert(store.save_game(restored, maps))
	var token := store.slot_token(CAMPAIGN, 1)
	var replacement := GameSession.start_for(dungeon)
	replacement.gold = 77
	assert(store.save_game(replacement, maps, 1, token))
	assert(not store.save_game(restored, maps))
	assert(store.load_game(maps, CAMPAIGN, 1).gold == 77)
	assert(store.delete_slot(CAMPAIGN, 1, store.slot_token(CAMPAIGN, 1)))
	assert(not store.save_game(replacement, maps))
	assert(not store.slot_occupied(CAMPAIGN, 1))
	# A truncated first write does not consume a slot.
	_write(store.slot_path(CAMPAIGN, 1, ProgressSaveStore.TEMP_FILE), '{"storage_digest":"')
	assert(store.first_free_slot(CAMPAIGN) == 1)


func _test_failed_publication(folder: String) -> void:
	var store := FailedStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var dungeon := _map()
	var maps := {dungeon.map_id: dungeon}
	var run := GameSession.start_for(dungeon)
	run.gold = 10
	assert(store.save_game(run, maps, 1))
	run.gold = 20
	assert(store.save_game(run, maps))
	var primary := store.slot_path(CAMPAIGN, 1)
	var backup := store.slot_path(CAMPAIGN, 1, ProgressSaveStore.BACKUP_FILE)
	var temp := store.slot_path(CAMPAIGN, 1, ProgressSaveStore.TEMP_FILE)
	var original := FileAccess.get_file_as_string(primary)
	assert(DirAccess.make_dir_absolute(temp) == OK)
	run.gold = 30
	assert(not store.save_game(run, maps))
	assert(FileAccess.get_file_as_string(primary) == original)
	assert(DirAccess.remove_absolute(temp) == OK)
	store.fail_destination = backup
	assert(not store.save_game(run, maps))
	assert(FileAccess.get_file_as_string(primary) == original)
	store.fail_destination = primary
	assert(not store.save_game(run, maps))
	assert(store.load_game(maps, CAMPAIGN, 1).gold == 20)
	store.fail_destination = ""
	assert(store.save_game(run, maps))
	assert(store.load_game(maps, CAMPAIGN, 1).gold == 30)


func _test_result_recovery(folder: String) -> void:
	var store := _store(folder)
	var run := _ready_to_die(store)
	var primary := store.slot_path(ADVENTURE, 1)
	var backup := store.slot_path(ADVENTURE, 1, ProgressSaveStore.BACKUP_FILE)
	var before := FileAccess.get_file_as_string(primary)
	var previous := FileAccess.get_file_as_string(backup)
	var stale := store.load_game({}, ADVENTURE, 1)
	run.gold += 5
	assert(store.save_game(run, {}))
	stale.hero.health = 0
	stale.record_casualties()
	assert(not store.finalize_adventure(stale))
	run.hero.health = 0
	run.record_casualties()
	assert(store.finalize_adventure(run))
	var id := run.expedition.expedition_id
	var result_path := store.adventure_result_path(id)
	var record := FileAccess.get_file_as_string(result_path)
	_write(primary, before)
	_write(backup, previous)
	var malformed_legacy := {"record_version": 1, "expedition_id": id, "stage": ExpeditionState.RESULT,
		"completed_count": 1, "history": [{"raid_number": 2, "map_id": "invalid", "difficulty_id": "quiet_descent", "statistics": {}}]}
	_write(result_path, ProgressSaveStore.serialize_checked(malformed_legacy))
	assert(not store.has_adventure_result(id))
	assert(store.load_adventure_result(id).is_empty())
	assert(store.load_game({}, ADVENTURE, 1) == null)
	assert(FileAccess.get_file_as_string(primary) == before and FileAccess.get_file_as_string(backup) == previous)
	_write(result_path, "corrupted result")
	assert(not store.has_adventure_result(id))
	assert(store.load_game({}, ADVENTURE, 1) == null)
	assert(store.slot_occupied(ADVENTURE, 1))
	_write(result_path + ".tmp", record)
	assert(store.load_game({}, ADVENTURE, 1) == null)
	assert(store.has_adventure_result(id))
	assert(not store.slot_occupied(ADVENTURE, 1))
	assert(FileAccess.get_file_as_string(result_path) == record)


func _test_kill(folder: String, phase: String) -> void:
	var store := _store(folder)
	var dungeon := _map()
	var maps := {dungeon.map_id: dungeon}
	var result_phase := phase.ends_with("result")
	var initial := ""
	if result_phase:
		initial = _ready_to_die(store).expedition.expedition_id
	elif phase != "first_publish":
		var run := GameSession.start_for(dungeon)
		run.gold = 10
		assert(store.save_game(run, maps, 1))
		run.gold = 20
		assert(store.save_game(run, maps))
		initial = run._save_storage_id
	var other := GameSession.start_for(dungeon)
	other.gold = 55
	assert(store.save_game(other, maps, 2))
	var other_run := GameSession.create_adventure(null, 555, "quiet_descent")
	assert(store.save_game(other_run, {}, 2))
	var campaign_token := store.slot_token(CAMPAIGN, 2)
	var adventure_token := store.slot_token(ADVENTURE, 2)
	_write(folder.path_join("map.json"), JSON.stringify(dungeon.to_dict()))
	var marker := folder.path_join("crash.ready")
	var child_args := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_progress_atomic_recovery.gd", "--", "child", folder, phase])
	var pid := OS.create_process(OS.get_executable_path(), child_args)
	assert(pid > 0)
	var deadline := Time.get_ticks_msec() + 15000
	while not FileAccess.file_exists(marker) and Time.get_ticks_msec() < deadline and OS.is_process_running(pid):
		OS.delay_msec(10)
	var reached := FileAccess.get_file_as_string(marker) == phase if FileAccess.file_exists(marker) else false
	var killed := OS.kill(pid)
	assert(reached and killed == OK, "Crash phase not reached: %s (marker=%s, kill=%s)" % [phase, reached, killed])
	var reopened := _store(folder)
	if result_phase:
		assert(reopened.load_game({}, ADVENTURE, 1) == null)
		assert(reopened.has_adventure_result(initial))
		assert(not reopened.slot_occupied(ADVENTURE, 1))
		assert(reopened.first_free_slot(ADVENTURE) == 1)
		for filename in [ProgressSaveStore.SAVE_FILE, ProgressSaveStore.BACKUP_FILE, ProgressSaveStore.TEMP_FILE]:
			assert(not FileAccess.file_exists(reopened.slot_path(ADVENTURE, 1, filename)), phase)
		var record_path := reopened.adventure_result_path(initial)
		var record_bytes := FileAccess.get_file_as_string(record_path)
		var records := reopened.list_adventure_results()
		assert(records.size() == 1 and records[0].expedition_id == initial, phase)
		var details := reopened.load_adventure_result(initial)
		assert(details.statistics.achievement_ids.has("first_defeat") and details.statistics.heroes_lost == 1, phase)
		assert(reopened.save_game(GameSession.create_adventure(null, 998, "inferno"), {}, 1))
		assert(reopened.load_game({}, ADVENTURE, 1).expedition.expedition_id != initial)
		assert(FileAccess.get_file_as_string(record_path) == record_bytes)
	else:
		var restored := reopened.load_game(maps, CAMPAIGN, 1)
		assert(restored != null, phase)
		var new_snapshot := phase in ["after_publish", "first_publish", "replace_after"]
		assert(restored.gold == (30 if new_snapshot else 20), phase)
		if phase.begins_with("replace"):
			assert((restored._save_storage_id != initial) == new_snapshot)
		else:
			assert(phase == "first_publish" or restored._save_storage_id == initial)
		assert(reopened.save_game(restored, maps), reopened.last_error)
	assert(reopened.slot_token(CAMPAIGN, 2) == campaign_token)
	assert(reopened.slot_token(ADVENTURE, 2) == adventure_token)
	print("Crash recovery: ", phase, " OK")


func _child(folder: String, phase: String) -> void:
	var store := CrashStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	store.phase = phase
	store.marker = folder.path_join("crash.ready")
	var dungeon := DungeonMap.from_dict(JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("map.json"))))
	assert(dungeon != null)
	var maps := {dungeon.map_id: dungeon}
	if phase.ends_with("result"):
		var run := store.load_game({}, ADVENTURE, 1)
		assert(run != null)
		run.hero.health = 0
		run.record_casualties()
		assert(run.expedition.stage == ExpeditionState.RESULT)
		store.finalize_adventure(run)
	elif phase.begins_with("replace") or phase == "first_publish":
		var run := GameSession.start_for(dungeon)
		run.gold = 30
		store.save_game(run, maps, 1, store.slot_token(CAMPAIGN, 1) if phase.begins_with("replace") else "")
	else:
		var run := store.load_game(maps, CAMPAIGN, 1)
		assert(run != null)
		run.gold = 30
		store.save_game(run, maps)

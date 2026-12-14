extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _write(path: String, data: Dictionary) -> void:
	var writer := FileAccess.open(path, FileAccess.WRITE)
	assert(writer != null)
	writer.store_string(ProgressSaveStore.serialize_checked(data))
	writer.close()


func _legacy_record(difficulty: String, number: int) -> Dictionary:
	var id := PlaythroughIdentity.create("expedition_")
	return {"record_version": 1, "expedition_id": id, "stage": ExpeditionState.RESULT, "completed_count": 1,
		"history": [{"raid_number": 1, "map_id": "legacy_%d" % number, "difficulty_id": difficulty,
			"statistics": {"width": 8, "height": 16, "map_name": "Архив", "tier_id": "tier_1"}}],
		"difficulty_id": difficulty, "selected_difficulty_id": difficulty, "ended_at": number + 1}


func _test_generated_names() -> void:
	var names := {}
	seed(43)
	var next_random := randi()
	seed(43)
	for index in range(128):
		var id := "expedition_%032x" % index
		var generated := ExpeditionState.default_name(id)
		assert(ExpeditionState.valid_name(generated))
		assert(generated == ExpeditionState.default_name(id))
		assert(generated.split(" ", false).size() >= 2)
		names[generated] = true
	assert(names.size() > 1)
	assert(randi() == next_random)
	var state := ExpeditionState.create(512)
	assert(state.expedition_name == ExpeditionState.default_name(state.expedition_id))
	var rng := RandomNumberGenerator.new()
	rng.seed = 512
	assert(state.random.state == rng.state)
	var restored := ExpeditionState.from_snapshot(JSON.parse_string(JSON.stringify(state.to_snapshot())))
	assert(restored != null and restored.expedition_name == state.expedition_name)


func _run() -> void:
	_test_generated_names()
	var state := ExpeditionState.create(512)
	assert(state.started_at > 0 and ExpeditionState.valid_name(state.expedition_name))
	assert(not state._confirm_difficulty("quiet_descent", "\n"))
	assert(not state._confirm_difficulty("quiet_descent", "а".repeat(ExpeditionState.MAX_NAME_LENGTH + 1)))
	assert(not state._confirm_difficulty("quiet_descent", "имя\nэкспедиции"))
	assert(state._confirm_difficulty("quiet_descent", "  Орден дырявого щита  "))
	assert(state.expedition_name == "Орден дырявого щита")
	assert(not state._confirm_difficulty("inferno", "Новое имя"))
	var snapshot := state.to_snapshot()
	var restored := ExpeditionState.from_snapshot(JSON.parse_string(JSON.stringify(snapshot)))
	assert(restored != null and restored.expedition_name == state.expedition_name and restored.started_at == state.started_at)
	var invalid := snapshot.duplicate(true)
	invalid.expedition_name = ""
	assert(ExpeditionState.from_snapshot(invalid) == null)
	invalid = snapshot.duplicate(true)
	invalid.started_at = -1
	assert(ExpeditionState.from_snapshot(invalid) == null)
	snapshot.erase("expedition_name")
	snapshot.erase("started_at")
	restored = ExpeditionState.from_snapshot(snapshot)
	assert(restored != null and restored.expedition_name == ExpeditionState.default_name(state.expedition_id) and restored.started_at == 0)
	var store := ProgressSaveStore.new("user://record_catalog_%d" % Time.get_ticks_usec())
	var active := GameSession.create_adventure(null, 1, "quiet_descent", "Орден дырявого щита")
	assert(store.save_game(active, {}, 1))
	assert(store.list_adventure_results().is_empty())
	var folder := store.directory.path_join(ProgressSaveStore.RESULTS_DIRECTORY)
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var ids: Array[String] = []
	var difficulties := AdventureProfile.default_profile().difficulty_settings.profiles
	for number in range(24):
		var record := _legacy_record(difficulties[number % difficulties.size()].difficulty_id, number)
		if number < 2:
			record["expedition_name"] = active.expedition.expedition_name
		ids.append(record.expedition_id)
		_write(store.adventure_result_path(record.expedition_id), record)
		if number == 0:
			_write(store.adventure_result_path(record.expedition_id) + ".tmp", record)
	var mixed := _legacy_record("quiet_descent", 24)
	mixed.selected_difficulty_id = "inferno"
	mixed["statistics"] = {"partial": false, "completed_area": 999, "monsters_defeated": 12}
	_write(store.adventure_result_path(mixed.expedition_id), mixed)
	var unknown := _legacy_record("unknown_difficulty", 25)
	_write(store.adventure_result_path(unknown.expedition_id), unknown)
	var recovered := _legacy_record("inferno", 26)
	_write(store.adventure_result_path(recovered.expedition_id) + ".tmp", recovered)
	var invalid_record := _legacy_record("quiet_descent", 27)
	invalid_record.completed_count = 2
	_write(store.adventure_result_path(invalid_record.expedition_id), invalid_record)
	_write(folder.path_join("foreign.json"), recovered)
	var reopened := ProgressSaveStore.new(store.directory)
	var rows := reopened.list_adventure_results()
	assert(rows.size() == 27 and FileAccess.file_exists(reopened.adventure_result_path(recovered.expedition_id)))
	var by_id := {}
	for row in rows:
		assert(not by_id.has(row.expedition_id) and row.expedition_id != active.expedition.expedition_id)
		assert(row.completed_area == 128 and row.completed_count == 1 and not row.has("history"))
		by_id[row.expedition_id] = row
	assert(by_id[mixed.expedition_id].difficulty_id.is_empty() and by_id[unknown.expedition_id].difficulty_id.is_empty())
	assert(by_id[mixed.expedition_id].partial and by_id[mixed.expedition_id].monsters_defeated == 12)
	assert(by_id[ids[0]].expedition_name == by_id[ids[1]].expedition_name and ids[0] != ids[1])
	assert(by_id[ids[2]].expedition_name == ExpeditionState.default_name(ids[2]) and by_id[ids[2]].started_at == 0)
	assert(by_id[ids[0]].difficulty_id == difficulties[0].difficulty_id and by_id[ids[1]].difficulty_id == difficulties[1].difficulty_id)
	var details := reopened.load_adventure_result(ids[2])
	assert(details.history.size() == 1 and details.history[0].result == "completed" and details.statistics.partial)
	assert(details.statistics.completed_area == by_id[ids[2]].completed_area)
	assert(reopened.load_adventure_result("../foreign").is_empty() and reopened.load_adventure_result(invalid_record.expedition_id).is_empty())
	assert(reopened.delete_slot(PlaythroughCategory.ADVENTURE, 1, reopened.slot_token(PlaythroughCategory.ADVENTURE, 1)))
	assert(reopened.list_adventure_results().size() == 27)
	print("Expedition record catalog: names, dates, legacy, four difficulties, independent records and temporary recovery OK")
	quit()

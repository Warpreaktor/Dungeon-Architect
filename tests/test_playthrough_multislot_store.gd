extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_interrupted_first_write_ownership()
	var folder := "user://multislot_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var campaign := PlaythroughCategory.CAMPAIGN
	var adventure := PlaythroughCategory.ADVENTURE
	assert(store.slot_limit(campaign) == 8 and store.slot_limit(adventure) == 9)
	assert(not store.supports_category(PlaythroughCategory.EDITOR_TEST))
	assert(store.slot_path("../bad", 1).is_empty() and store.slot_path(campaign, 9).is_empty())
	assert(store.slot_path(adventure, 1, "../escape").is_empty())
	assert(store.first_free_slot(campaign) == 1 and store.first_free_slot(adventure) == 1)
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var dungeon := DungeonMap.create_blank(size.x, size.y)
	dungeon.map_id = "multislot_map"
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 6, 6))
	var maps := {dungeon.map_id: dungeon}
	var source_map := JSON.stringify(dungeon.to_dict())
	var legacy := GameSession.start_for(dungeon)
	legacy.gold = 42
	legacy.steps = 17
	var legacy_snapshot := legacy.progress_snapshot()
	legacy_snapshot.erase("playthrough_category")
	assert(DirAccess.make_dir_recursive_absolute(store.directory) == OK)
	var legacy_path := store.slot_path(campaign, 1)
	_write(legacy_path, JSON.stringify(legacy_snapshot))
	var original := FileAccess.get_file_as_string(legacy_path)
	var migrated := store.load_game(maps, campaign)
	assert(migrated != null and migrated.save_slot_id() == 1 and migrated.gold == 42 and migrated.steps == 17)
	assert(FileAccess.get_file_as_string(legacy_path) == original)
	assert(store.latest_slot_id(maps, campaign) == 1 and store.latest_slot_id({}, adventure) == 0)
	assert(store.first_free_slot(campaign) == 2)
	var second := GameSession.start_for(dungeon)
	second.gold = 88
	assert(store.save_game(second, maps, 2), store.last_error)
	assert(second.save_slot_id() == 2 and store.latest_slot_id(maps, campaign) == 2)
	assert(FileAccess.get_file_as_string(legacy_path) == original)
	assert(not store.save_game(second, maps, 3))
	assert(not store.save_game(GameSession.start_for(dungeon), maps, 2))
	var third := GameSession.start_for(dungeon)
	assert(store.save_game(third, maps) and third.save_slot_id() == 3)
	assert(store.latest_slot_id(maps, campaign) == 3)
	migrated.gold = 44
	assert(store.save_game(migrated, maps), store.last_error)
	assert(store.latest_slot_id(maps, campaign) == 1)
	assert(store.load_game(maps, campaign, 2).gold == 88)
	assert(JSON.parse_string(FileAccess.get_file_as_string(legacy_path)).save_slot_id == 1)
	var first_run := GameSession.create_adventure(null, 12, "quiet_descent")
	var second_run := GameSession.create_adventure(null, 12, "quiet_descent")
	assert(first_run.expedition.expedition_id != second_run.expedition.expedition_id)
	assert(not store.save_game(first_run, {}))
	assert(not store.save_game(first_run, {}, 10))
	assert(store.save_game(first_run, {}, 1), store.last_error)
	assert(store.save_game(second_run, {}, 9), store.last_error)
	assert(store.latest_slot_id({}, adventure) == 9 and store.latest_slot_id(maps, campaign) == 1)
	assert(not store.save_game(first_run, {}, 9))
	var copy := GameSession.from_progress_snapshot(first_run.progress_snapshot(), {})
	assert(not store.save_game(copy, {}, 3))
	var resumed := store.load_game({}, adventure, 1)
	assert(resumed.save_slot_id() == 1 and resumed.party.is_empty() and resumed.expedition.stage == ExpeditionState.HIRE)
	assert(resumed.gold == first_run.gold and resumed.expedition.expedition_id == first_run.expedition.expedition_id)
	assert(resumed.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	resumed.gold -= 10
	assert(store.save_game(resumed, {}), store.last_error)
	assert(store.latest_slot_id({}, adventure) == 1)
	var reopened := ProgressSaveStore.new(store.directory, folder.path_join("campaigns"))
	assert(reopened.latest_slot_id({}, adventure) == 1 and reopened.latest_slot_id(maps, campaign) == 1)
	assert(reopened.load_game({}, adventure).gold == resumed.gold)
	assert(reopened.load_game({}, adventure, 9).expedition.expedition_id == second_run.expedition.expedition_id)
	var campaign_bytes := FileAccess.get_file_as_string(legacy_path)
	var primary := reopened.slot_path(adventure, 1)
	var backup := reopened.slot_path(adventure, 1, ProgressSaveStore.BACKUP_FILE)
	_write(primary, "broken")
	assert(reopened.load_game({}, adventure, 1).party.is_empty())
	assert(reopened.latest_slot_id({}, adventure) == 9)
	assert(FileAccess.get_file_as_string(legacy_path) == campaign_bytes)
	assert(reopened.save_game(resumed, {}), reopened.last_error)
	assert(FileAccess.file_exists(backup))
	assert(reopened.latest_slot_id({}, adventure) == 1)
	_write(reopened.slot_path(adventure, 3), FileAccess.get_file_as_string(primary))
	assert(not reopened.has_valid_save({}, adventure, 3))
	assert(reopened.load_game({}, adventure, 3) == null)
	assert(reopened.save_game(resumed, {}), reopened.last_error)
	var wrong_order: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(primary))
	wrong_order.save_slot_id = 4
	wrong_order.save_order = "invalid"
	_write(reopened.slot_path(adventure, 4), JSON.stringify(wrong_order))
	assert(not reopened.has_valid_save({}, adventure, 4))
	var custom := store.profile.duplicate() as PlaythroughSaveProfile
	custom.campaign_slots = 3
	custom.adventure_slots = 1
	var limited := ProgressSaveStore.new(store.directory, folder.path_join("campaigns"), custom)
	assert(limited.first_free_slot(campaign) == 0 and limited.first_free_slot(adventure) == 0)
	assert(not limited.save_game(GameSession.start_for(dungeon), maps))
	assert(limited.load_game({}, adventure, 9) == null)
	assert(limited.load_game({}, adventure).expedition.expedition_id == first_run.expedition.expedition_id)
	assert(reopened.load_game({}, adventure, 9) != null)
	assert(second_run.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(second_run.adventure_finish_hiring(second_run.expedition.revision))
	var offers: Array[DungeonMap] = []
	for index in range(3):
		var offer := DungeonMap.from_dict(dungeon.to_dict())
		offer.map_id = "multislot_offer_%d" % index
		offers.append(offer)
	assert(second_run.adventure_publish_offers(second_run.expedition.revision, offers))
	assert(second_run.adventure_confirm_selection(second_run.expedition.revision, offers[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(second_run))
	assert(second_run.adventure_begin_exploration(second_run.expedition.revision))
	assert(reopened.save_game(second_run, {}), reopened.last_error)
	var active_copy := reopened.load_game({}, adventure, 9)
	assert(active_copy.map_data.map_id == offers[0].map_id and active_copy.save_slot_id() == 9)
	second_run.hero.health = 0
	second_run.record_casualties()
	assert(second_run.expedition.stage == ExpeditionState.RESULT)
	assert(not reopened.save_game(second_run, {}))
	var terminal := second_run.progress_snapshot()
	assert(not terminal.is_empty())
	var terminal_path := reopened.slot_path(adventure, 9)
	var previous: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(terminal_path))
	terminal.save_slot_id = previous.save_slot_id
	terminal.save_order = previous.save_order
	_write(terminal_path, JSON.stringify(terminal))
	assert(reopened.load_game({}, adventure, 9) == null)
	assert(reopened.latest_slot_id({}, adventure) == 1)
	assert(not reopened.save_game(active_copy, {}))
	var editor := GameSession.start_for_party(dungeon, [HeroCatalog.DEFAULT_HERO_ID], false, null, true)
	assert(not reopened.save_game(editor, maps, 1))
	assert(JSON.stringify(dungeon.to_dict()) == source_map)
	for filename in DirAccess.get_files_at(store.directory):
		assert(DirAccess.remove_absolute(store.directory.path_join(filename)) == OK)
	assert(DirAccess.remove_absolute(store.directory) == OK)
	assert(DirAccess.remove_absolute(folder) == OK)
	print("Multislot store: limits, legacy slot, independent categories, binding, order, backup and full capacity OK")
	quit()


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(content)
	file.close()


func _test_interrupted_first_write_ownership() -> void:
	var folder := "user://multislot_pending_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder)
	var category := PlaythroughCategory.ADVENTURE
	var run := GameSession.create_adventure(null, 52, "quiet_descent")
	var snapshot := run.progress_snapshot()
	store.prepare_metadata(snapshot, run, 1)
	snapshot.save_order = int(Time.get_unix_time_from_system() * 1000) + 3600000
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var temporary := store.slot_path(category, 1, ProgressSaveStore.TEMP_FILE)
	_write(temporary, ProgressSaveStore.serialize_checked(snapshot))
	var token := store.slot_token(category, 1)
	assert(not token.is_empty())
	assert(not store.save_game(run, {}, 2), "Interrupted first write already owns the expedition ID")
	assert(store.slot_token(category, 1) == token and not store.slot_occupied(category, 2))
	var neighbor := GameSession.create_adventure(null, 52, "quiet_descent")
	assert(store.save_game(neighbor, {}, 2))
	var restored := store.load_game({}, category, 1)
	assert(restored != null and restored.expedition.expedition_id == run.expedition.expedition_id)
	assert(not FileAccess.file_exists(temporary))
	assert(store.latest_slot_id({}, category) == 2)
	assert(store.save_game(restored, {}), store.last_error)
	assert(store.latest_slot_id({}, category) == 1)
	assert(not store.save_game(run, {}, 3))

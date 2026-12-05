extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(PlaythroughCategory.CAMPAIGN == "campaign")
	assert(PlaythroughCategory.ADVENTURE == "adventure")
	assert(PlaythroughCategory.EDITOR_TEST == "editor_test")
	assert(PlaythroughCategory.is_persistent(PlaythroughCategory.CAMPAIGN))
	assert(PlaythroughCategory.is_persistent(PlaythroughCategory.ADVENTURE))
	assert(not PlaythroughCategory.is_persistent(PlaythroughCategory.EDITOR_TEST))
	assert(not PlaythroughCategory.is_valid("unknown"))
	var dungeon := DungeonMap.create_blank(8, 8)
	dungeon.map_id = "category_test"
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 6, 6))
	var maps := {dungeon.map_id: dungeon}
	var campaign := GameSession.start_for(dungeon)
	assert(campaign != null)
	assert(campaign.playthrough_category() == PlaythroughCategory.CAMPAIGN)
	assert(not campaign.is_editor_test)
	var snapshot := campaign.progress_snapshot()
	assert(not snapshot.is_empty())
	assert(snapshot["playthrough_category"] == PlaythroughCategory.CAMPAIGN)
	assert(snapshot["campaign_id"].is_empty())
	var restored := GameSession.from_progress_snapshot(snapshot, maps)
	assert(restored != null and restored.playthrough_category() == PlaythroughCategory.CAMPAIGN)
	var legacy := snapshot.duplicate(true)
	legacy.erase("playthrough_category")
	var legacy_restored := GameSession.from_progress_snapshot(legacy, maps)
	assert(legacy_restored != null and legacy_restored.playthrough_category() == PlaythroughCategory.CAMPAIGN)
	assert(legacy_restored.progress_snapshot()["playthrough_category"] == PlaythroughCategory.CAMPAIGN)
	for category in [PlaythroughCategory.ADVENTURE, PlaythroughCategory.EDITOR_TEST, "unknown", null, 0, {}]:
		var invalid := snapshot.duplicate(true)
		invalid["playthrough_category"] = category
		assert(GameSession.from_progress_snapshot(invalid, maps) == null)
	var trial := GameSession.start_for_party(dungeon, [HeroCatalog.DEFAULT_HERO_ID], false, null, true)
	assert(trial != null and trial.is_editor_test)
	assert(trial.playthrough_category() == PlaythroughCategory.EDITOR_TEST)
	assert(trial.progress_snapshot().is_empty())
	var adventure := GameSession.new(PlaythroughCategory.ADVENTURE)
	adventure.map_data = dungeon.copy_for_play()
	adventure.player_pos = campaign.player_pos
	assert(adventure.restore_party_state(campaign.party_state_snapshot()))
	assert(not adventure.is_party_defeated())
	assert(adventure.playthrough_category() == PlaythroughCategory.ADVENTURE)
	assert(not adventure.is_editor_test)
	adventure.is_editor_test = true
	assert(adventure.playthrough_category() == PlaythroughCategory.ADVENTURE)
	assert(adventure.progress_snapshot().is_empty())
	assert(not campaign.is_editor_test)
	var store := ProgressSaveStore.new("user://category_test/saves", "user://category_test/campaigns")
	assert(store.save_game(campaign, maps))
	var save_path := store.directory.path_join(ProgressSaveStore.SAVE_FILE)
	var original := FileAccess.get_file_as_string(save_path)
	assert(not store.save_game(trial, maps))
	assert(not store.save_game(adventure, maps))
	assert(FileAccess.get_file_as_string(save_path) == original)
	for category in [PlaythroughCategory.ADVENTURE, PlaythroughCategory.EDITOR_TEST, "unknown"]:
		assert(not store.has_valid_save(maps, category))
		assert(store.load_game(maps, category) == null)
	assert(FileAccess.get_file_as_string(save_path) == original)
	var loaded := store.load_game(maps)
	assert(loaded != null and loaded.playthrough_category() == PlaythroughCategory.CAMPAIGN)
	print("Playthrough category OK")
	quit()

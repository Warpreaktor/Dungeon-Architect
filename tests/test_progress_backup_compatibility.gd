extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String) -> DungeonMap:
	var result := DungeonMap.create_blank(8, 8)
	result.map_id = id
	assert(result.place_entity("player_spawn", 2, 2))
	return result


func _run() -> void:
	var first := _map("backup_first")
	var second := _map("backup_second")
	assert(first.place_entity("stairs_down", 3, 2, {}, "backup_stairs"))
	assert(first.set_exit_target("backup_stairs", second.map_id))
	var maps := {first.map_id: first, second.map_id: second}
	var folder := "user://backup_compatibility_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var session := GameSession.start_for(first)
	session.gold = 10
	assert(store.save_game(session, maps))
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.is_completed)
	assert(session.execute(GameAction.enter_floor(second)).accepted)
	session.gold = 20
	assert(store.save_game(session, maps))
	var path := store.slot_path(PlaythroughCategory.CAMPAIGN, 1)
	var backup := store.slot_path(PlaythroughCategory.CAMPAIGN, 1, ProgressSaveStore.BACKUP_FILE)
	var primary_bytes := FileAccess.get_file_as_string(path)
	var backup_bytes := FileAccess.get_file_as_string(backup)
	assert(store.load_game(maps).gold == 20)
	assert(store.load_game({first.map_id: first}) == null, "Missing later floor must not roll back to the earlier floor")
	var changed := DungeonMap.from_dict(second.to_dict())
	assert(changed.set_terrain(5, 5, "wall"))
	assert(store.load_game({first.map_id: first, changed.map_id: changed}) == null)
	assert(FileAccess.get_file_as_string(path) == primary_bytes and FileAccess.get_file_as_string(backup) == backup_bytes)
	assert(store.load_game(maps).map_data.map_id == second.map_id)
	var newer := store._read_snapshot(path)
	newer.erase("storage_digest")
	newer.version = ProgressSnapshotCodec.FORMAT_VERSION + 1
	assert(ProgressSaveStore.write_temporary(path, ProgressSaveStore.serialize_checked(newer)).is_empty())
	assert(store.load_game(maps) == null, "An intact newer format must not resume an older backup")
	assert(FileAccess.get_file_as_string(backup) == backup_bytes)
	assert(ProgressSaveStore.write_temporary(path, "truncated").is_empty())
	var recovered := store.load_game(maps)
	assert(recovered != null and recovered.map_data.map_id == first.map_id and recovered.gold == 10)
	assert(store.save_game(recovered, maps), store.last_error)
	assert(store.load_game(maps).gold == 10)
	print("Backup recovery: intact primary, missing/changed maps, future version and corrupt primary OK")
	quit()

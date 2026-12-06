extends SceneTree

const PREPARE := preload("res://tests/adventure_test_preparation.gd")
const CAMPAIGN := PlaythroughCategory.CAMPAIGN
const ADVENTURE := PlaythroughCategory.ADVENTURE


func _initialize() -> void:
	call_deferred("_run")


func _write_map(directory: String, dungeon: DungeonMap) -> String:
	var path := directory.path_join(dungeon.map_id + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(dungeon.to_dict()))
	file.close()
	return path


func _slot_bytes(store: ProgressSaveStore, category: String) -> Dictionary:
	var result := {}
	for filename in [ProgressSaveStore.SAVE_FILE, ProgressSaveStore.BACKUP_FILE, ProgressSaveStore.TEMP_FILE]:
		var path := store.slot_path(category, 1, filename)
		if FileAccess.file_exists(path):
			result[filename] = FileAccess.get_file_as_bytes(path)
	return result


func _assert_wallet(session: GameSession, expected: int) -> void:
	assert(session.gold == expected)
	var before := session.party_state_snapshot()
	assert(before.gold == expected)
	var old_member := session.inventory_member
	for member in session.party:
		session.inventory_member = member
		assert(session.gold == expected)
		assert(session.party_state_snapshot().gold == expected)
	for member in before.active_heroes:
		assert(not member.has("gold"))
	session.inventory_member = old_member
	assert(session.party_state_snapshot() == before)


func _run() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	assert(DirAccess.make_dir_recursive_absolute(storage.directory) == OK)
	var author := DungeonMap.create_blank(8, 8)
	author.map_id = "cross_mode_author"
	assert(author.place_entity("player_spawn", 2, 2))
	assert(author.place_entity("chest", 3, 2, {}, "author_chest"))
	assert(author.set_chest_contents("author_chest", ["gold"], 37, false, false, {"gold": 37}))
	assert(author.place_entity("stairs_down", 6, 6))
	var author_path := _write_map(storage.directory, author)
	var original := FileAccess.get_file_as_bytes(author_path)
	var files := DirAccess.get_files_at(storage.directory)
	var maps := SavedMapLibrary.load_all(storage.directory)
	var store := ProgressSaveStore.new(storage.directory + "_saves", storage.directory + "_campaigns")
	var campaign := store.campaign_library.create_campaign("Авторская кампания", author.map_id, maps)
	assert(campaign != null)
	var manual := GameSession.start_for_party(maps[author.map_id], ["volcha", "petushan"])
	assert(manual != null and manual.set_campaign(campaign))
	assert(manual.move_by(1, 0))
	_assert_wallet(manual, 37)
	assert(manual._receive_item("potion", 1) == 1)
	assert(store.save_game(manual, maps, 1), store.last_error)
	var campaign_bytes := _slot_bytes(store, CAMPAIGN)
	assert(not campaign_bytes.is_empty())

	var adventure := GameSession.create_adventure(null, 84217, "quiet_descent")
	assert(adventure.adventure_hire(adventure.expedition.revision, "volcha"))
	assert(adventure._receive_item("gold", adventure.adventure_profile.hire_price("petushan")) > 0)
	assert(adventure.adventure_hire(adventure.expedition.revision, "petushan"))
	assert(adventure.adventure_finish_hiring(adventure.expedition.revision))
	var geometry := AdventureGeometryAdapter.generate(adventure.adventure_offer_geometry_job())
	assert(geometry.ok)
	var offers: Array[DungeonMap] = geometry.maps
	assert(adventure.adventure_publish_offers(adventure.expedition.revision, offers))
	assert(adventure.adventure_confirm_selection(adventure.expedition.revision, offers[0].map_id))
	var wallet := adventure.gold
	var bought := false
	adventure.inventory_member = adventure.party[1]
	for entry: Dictionary in adventure.expedition.shop_snapshot().stock:
		var quote := ShopTradeService.buy_quote(adventure, "stock", entry.id)
		if quote.available:
			assert(ShopTradeService.buy(adventure, quote))
			wallet -= int(quote.price)
			bought = true
			break
	assert(bought)
	_assert_wallet(adventure, wallet)
	assert(PREPARE.prepare(adventure))
	assert(adventure.adventure_begin_exploration(adventure.expedition.revision))
	assert(store.save_game(adventure, maps, 1), store.last_error)
	var adventure_bytes := _slot_bytes(store, ADVENTURE)
	assert(not adventure_bytes.is_empty() and _slot_bytes(store, CAMPAIGN) == campaign_bytes)
	var loaded := store.load_game(maps, ADVENTURE, 1)
	assert(loaded != null and loaded.map_data.map_id == offers[0].map_id)
	_assert_wallet(loaded, wallet)
	assert(DirAccess.get_files_at(storage.directory) == files)
	assert(FileAccess.get_file_as_bytes(author_path) == original)
	assert(SavedMapLibrary.load_all(storage.directory).keys() == [author.map_id])

	var editor: Control = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	editor.set("_progress_save_store", store)
	editor.set("_progress_maps_directory", storage.directory)
	root.add_child(editor)
	await process_frame
	editor.call("_set_map", maps[author.map_id], author_path)
	editor.call("_start_play_mode")
	var trial: GameSession = editor.get("game_session")
	assert(trial != null and trial.playthrough_category() == PlaythroughCategory.EDITOR_TEST)
	trial.defer_cell_arrival = false
	assert(trial.move_by(1, 0))
	_assert_wallet(trial, 37)
	assert(trial._receive_item("gold", 20) == 20)
	assert(trial.progress_snapshot().is_empty())
	assert(not store.save_game(trial, maps, 1))
	editor.call("_stop_play_mode", false)
	assert(editor.get("game_session") == null and not editor.get("is_play_mode"))
	assert(_slot_bytes(store, CAMPAIGN) == campaign_bytes and _slot_bytes(store, ADVENTURE) == adventure_bytes)
	assert(FileAccess.get_file_as_bytes(author_path) == original and DirAccess.get_files_at(storage.directory) == files)
	editor.queue_free()
	await process_frame
	var restored := store.load_game(SavedMapLibrary.load_all(storage.directory), CAMPAIGN, 1)
	assert(restored != null and restored.campaign_id == campaign.campaign_id)
	_assert_wallet(restored, 37)
	assert(restored.is_chest_open(author.entities_at(3, 2)[0]))
	assert(int(restored.carried_items.get("potion", 0)) == 1)
	_assert_wallet(store.load_game(maps, ADVENTURE, 1), wallet)
	storage.cleanup()
	print("Campaign, editor and adventure: isolated maps, same-numbered slots and shared wallets OK")
	quit()

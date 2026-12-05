extends SceneTree

var _root_dir: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_root_dir = "user://da_506_%d" % Time.get_ticks_usec()
	var maps_dir: String = _root_dir.path_join("maps")
	var saves_dir: String = _root_dir.path_join("saves")
	assert(DirAccess.make_dir_recursive_absolute(maps_dir) == OK)
	var dungeon: DungeonMap = DungeonMap.create_blank(8, 8)
	dungeon.map_id = "resume_test_floor"
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var original_map: String = JSON.stringify(dungeon.to_dict())
	var writer: FileAccess = FileAccess.open(maps_dir.path_join(dungeon.map_id + ".json"), FileAccess.WRITE)
	assert(writer != null)
	writer.store_string(original_map)
	writer = null
	var maps: Dictionary = SavedMapLibrary.load_all(maps_dir)
	assert(maps.size() == 1 and maps.has(dungeon.map_id))
	var store := ProgressSaveStore.new(saves_dir)
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate() as MainMenu
	menu._maps_directory = maps_dir
	menu._save_store = store
	menu._campaign_library = CampaignLibrary.new(_root_dir.path_join("campaigns"))
	root.add_child(menu)
	await _wait_transition(menu)
	await process_frame
	assert(menu._home.visible and not menu._play_actions.visible)
	assert(menu.get_node("%AudioSettingsButton") is StoneMenuButton)
	assert(not menu._continue_game_button.is_visible_in_tree())
	var editor_requests: Array[bool] = []
	menu.editor_requested.connect(func() -> void: editor_requests.append(true))
	(menu.get_node("%EditorButton") as Button).pressed.emit()
	assert(editor_requests.size() == 1)
	(menu.get_node("%PlayButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(not menu._home.visible and menu._play_actions.visible)
	assert(not menu._continue_game_button.is_visible_in_tree())
	var campaign: CampaignDefinition = menu._campaign_library.create_campaign("История", dungeon.map_id, maps)
	assert(campaign != null)
	(menu.get_node("%CampaignButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._mode_actions.visible and menu._continue_game_button.disabled)
	menu._new_game_button.pressed.emit()
	await _wait_transition(menu)
	assert(menu._slots.visible)
	menu._slots._primary.pressed.emit()
	await _wait_transition(menu)
	assert(menu._library.visible and not menu._play_actions.visible)
	assert(menu._library_mode == MainMenu.LIBRARY_CAMPAIGNS)
	assert(menu._library_entries.size() == 1 + OfficialCampaignLibrary.load_definitions().size())
	assert(menu._library_entries[0].get_theme_constant("icon_max_width") == 82)
	assert(menu._selected_library_index == 0 and not menu._start_button.disabled)
	assert(menu._preview_image.texture == MainMenu.DEFAULT_CAMPAIGN_COVER and menu._preview_name.text == campaign.display_name)
	assert(menu._library_entries[0].icon == MainMenu.DEFAULT_CAMPAIGN_COVER)
	for index in range(menu._campaigns.size()):
		var definition: CampaignDefinition = menu._campaigns[index]
		if definition.campaign_id == "official_varg":
			menu._select_library_index(index)
			assert(menu._preview_image.texture.resource_path == definition.cover_image)
			assert(menu._library_entries[index].icon == menu._preview_image.texture)
			assert(menu._preview_image.texture != MainMenu.DEFAULT_CAMPAIGN_COVER)
			assert(menu._preview_meta.text == "1 глава")
			menu._start_button.pressed.emit()
			assert(menu._hero_selection.visible)
			assert(menu._hero_selection.selected_party() == ["volcha"])
			assert(not menu._hero_selection._start_button.disabled)
			var launched: Array = []
			menu.continue_game_requested.connect(func(game: GameSession) -> void:
				var ids: Array[String] = []
				for member in game.party_members():
					ids.append(member.definition.hero_id)
				launched.append(ids))
			menu._hero_selection._confirm_party()
			assert(launched == [["volcha"]])
			assert(store.delete_slot(PlaythroughCategory.CAMPAIGN, 1, store.slot_token(PlaythroughCategory.CAMPAIGN, 1)))
			menu._hero_selection.back_requested.emit()
			break
	menu._select_library_index(0)
	(menu.get_node("%BackButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._mode_actions.visible and not menu._library.visible)
	(menu.get_node("%ModeBackButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._play_actions.visible)
	assert(DirAccess.remove_absolute(menu._campaign_library.directory.path_join(campaign.campaign_id + CampaignLibrary.FILE_SUFFIX)) == OK)
	assert(DirAccess.remove_absolute(menu._campaign_library.directory) == OK)
	(menu.get_node("%PersonalMapsButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._library.visible and not menu._play_actions.visible)
	assert(menu._library_mode == MainMenu.LIBRARY_PERSONAL)
	assert(menu._library_entries.size() == 1)
	assert(menu._library_entries[0].get_theme_constant("icon_max_width") == 82)
	assert(menu._preview_image.texture == MainMenu.DEFAULT_CAMPAIGN_COVER and not menu._start_button.disabled)
	assert(menu._library_entries[0].icon == MainMenu.DEFAULT_CAMPAIGN_COVER)
	menu._start_button.pressed.emit()
	assert(menu._hero_selection.visible and not menu._library.visible)
	assert(menu._hero_selection.selected_party().is_empty())
	assert(not (menu._hero_selection._catalog.tiles["petushan"] as Button).disabled)
	assert(not menu.get_node("SafeArea").visible)
	menu._hero_selection.back_requested.emit()
	assert(menu._library.visible and not menu._hero_selection.visible)
	assert(menu.get_node("SafeArea").visible)
	(menu.get_node("%BackButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._play_actions.visible and not menu._library.visible)
	(menu.get_node("%PlayBackButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._home.visible and not menu._play_actions.visible)
	var session: GameSession = GameSession.start_for_party(dungeon, ["petushan", "volcha"])
	assert(session != null)
	session.steps = 19
	session.party[1].health -= 5
	assert(session._receive_item("shield", 2, [4, 12]) == 2)
	assert(store.save_game(session, maps))
	(menu.get_node("%PlayButton") as Button).pressed.emit()
	await _wait_transition(menu)
	(menu.get_node("%CampaignButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._continue_game_button.is_visible_in_tree() and not menu._continue_game_button.disabled)
	assert(not menu._load_game_button.disabled)
	var resumed: Array[GameSession] = []
	menu.continue_game_requested.connect(func(game: GameSession) -> void: resumed.append(game))
	menu._continue_game_button.pressed.emit()
	assert(resumed.size() == 1)
	assert(resumed[0] != session and resumed[0].steps == 19)
	assert(resumed[0].party.size() == 2 and resumed[0].party[1].health == session.party[1].health)
	assert(resumed[0].inventory_slot_ids() == session.inventory_slot_ids())
	var new_game: GameSession = GameSession.start_for(dungeon)
	assert(new_game != resumed[0] and new_game.steps == 0)
	assert(store.load_game(maps).steps == 19)
	menu._load_game_button.pressed.emit()
	await _wait_transition(menu)
	menu._slots._primary.pressed.emit()
	assert(resumed.size() == 2 and resumed[1].steps == 19)
	menu._slots._back.pressed.emit()
	await _wait_transition(menu)
	(menu.get_node("%ModeBackButton") as Button).pressed.emit()
	await _wait_transition(menu)
	(menu.get_node("%AdventureButton") as Button).pressed.emit()
	await _wait_transition(menu)
	assert(menu._continue_game_button.disabled and menu._load_game_button.disabled)
	menu._continue_game_button.pressed.emit()
	menu._load_game_button.pressed.emit()
	assert(resumed.size() == 2 and store.load_game(maps).steps == 19)
	menu.queue_free()
	await process_frame

	var game: Control = load("res://scenes/editor.tscn").instantiate() as Control
	game.call("configure_for_resume", resumed[0])
	game.set("_progress_save_store", store)
	game.set("_progress_maps_directory", maps_dir)
	root.add_child(game)
	await process_frame
	assert(game.get("standalone_game"))
	assert(game.get("game_session") == resumed[0])
	var game_session: GameSession = game.get("game_session") as GameSession
	assert(game_session.steps == 19)
	game.call("_open_game_system_menu")
	var system_menu: GameSystemMenu = game.get("_game_system_menu") as GameSystemMenu
	assert(system_menu.get_node_or_null("%SaveButton") == null)
	assert(system_menu._leave_button.text == "Сохранить и выйти")
	var left: Array[bool] = []
	game.menu_requested.connect(func() -> void: left.append(true))
	game_session.steps = 27
	# Refuse to leave while the current slot cannot be written.
	var previous_directory := store.directory
	store.directory = maps_dir.path_join(dungeon.map_id + ".json")
	system_menu._leave_button.pressed.emit()
	assert(system_menu._save_error.visible and game.game_session == game_session and left.is_empty())
	store.directory = previous_directory
	assert(store.load_game(maps).steps == 19)
	system_menu._leave_button.pressed.emit()
	assert(not system_menu.visible and game.game_session == null and left.size() == 1)
	assert(store.load_game(maps).steps == 27)
	game.queue_free()
	await process_frame

	var test_editor: Control = load("res://scenes/editor.tscn").instantiate() as Control
	test_editor.set("_progress_save_store", store)
	test_editor.set("_progress_maps_directory", maps_dir)
	root.add_child(test_editor)
	await process_frame
	test_editor.call("_set_map", dungeon)
	test_editor.call("_start_play_mode")
	assert(not test_editor.get("standalone_game"))
	test_editor.call("_open_game_system_menu")
	var test_menu: GameSystemMenu = test_editor.get("_game_system_menu") as GameSystemMenu
	assert(test_menu.get_node_or_null("%SaveButton") == null)
	test_editor.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert(store.load_game(maps).steps == 27)
	test_editor.queue_free()
	await process_frame

	var primary_path: String = saves_dir.path_join(ProgressSaveStore.SAVE_FILE)
	var broken: FileAccess = FileAccess.open(primary_path, FileAccess.WRITE)
	assert(broken != null)
	broken.store_string("invalid JSON")
	broken = null
	var restored_backup: GameSession = store.load_game(maps)
	assert(restored_backup != null and restored_backup.steps == 19)
	var backup_menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate() as MainMenu
	backup_menu._maps_directory = maps_dir
	backup_menu._save_store = store
	root.add_child(backup_menu)
	await _wait_transition(backup_menu)
	await process_frame
	assert(not backup_menu._continue_game_button.is_visible_in_tree())
	(backup_menu.get_node("%PlayButton") as Button).pressed.emit()
	await _wait_transition(backup_menu)
	(backup_menu.get_node("%CampaignButton") as Button).pressed.emit()
	await _wait_transition(backup_menu)
	assert(backup_menu._continue_game_button.is_visible_in_tree() and not backup_menu._continue_game_button.disabled)
	backup_menu.queue_free()
	await process_frame
	var broken_backup: FileAccess = FileAccess.open(saves_dir.path_join(ProgressSaveStore.BACKUP_FILE), FileAccess.WRITE)
	assert(broken_backup != null)
	broken_backup.store_string("invalid backup")
	broken_backup = null
	var invalid_menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate() as MainMenu
	invalid_menu._maps_directory = maps_dir
	invalid_menu._save_store = store
	root.add_child(invalid_menu)
	await _wait_transition(invalid_menu)
	await process_frame
	(invalid_menu.get_node("%PlayButton") as Button).pressed.emit()
	await _wait_transition(invalid_menu)
	(invalid_menu.get_node("%CampaignButton") as Button).pressed.emit()
	await _wait_transition(invalid_menu)
	assert(invalid_menu._continue_game_button.is_visible_in_tree() and invalid_menu._continue_game_button.disabled)
	invalid_menu.queue_free()
	await process_frame
	assert(FileAccess.get_file_as_string(maps_dir.path_join(dungeon.map_id + ".json")) == original_map)
	_cleanup(saves_dir, [ProgressSaveStore.SAVE_FILE, ProgressSaveStore.BACKUP_FILE, ProgressSaveStore.TEMP_FILE])
	_cleanup(maps_dir, [dungeon.map_id + ".json"])
	DirAccess.remove_absolute(_root_dir)
	print("Stage 5: main-menu continuation, in-game save, test isolation, backup and unchanged map OK")
	quit()


func _wait_transition(menu: MainMenu) -> void:
	if menu._transitioning:
		await menu.transition_finished


func _cleanup(directory: String, names: Array[String]) -> void:
	for filename in names:
		var path: String = directory.path_join(filename)
		if FileAccess.file_exists(path):
			assert(DirAccess.remove_absolute(path) == OK)
	assert(DirAccess.remove_absolute(directory) == OK)

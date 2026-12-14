extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var folder := "user://slots_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var adventure := PlaythroughCategory.ADVENTURE
	var campaign := PlaythroughCategory.CAMPAIGN
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "slot_test"
	assert(map.place_entity("player_spawn", 2, 2))
	var maps_dir := folder.path_join("maps")
	assert(DirAccess.make_dir_recursive_absolute(maps_dir) == OK)
	var writer := FileAccess.open(maps_dir.path_join(map.map_id + ".json"), FileAccess.WRITE)
	writer.store_string(JSON.stringify(map.to_dict()))
	writer = null
	var maps := SavedMapLibrary.load_for_game(maps_dir)
	var campaign_session := GameSession.start_for(map)
	assert(store.save_game(campaign_session, maps, 2), store.last_error)
	var first := GameSession.create_adventure(null, 123, "quiet_descent")
	assert(store.save_game(first, {}, 1), store.last_error)
	first.gold += 17
	assert(store.save_game(first, {}), store.last_error)
	var last := GameSession.create_adventure(null, 456, "quiet_descent")
	assert(store.save_game(last, {}, 9), store.last_error)
	var other_token := store.slot_token(adventure, 9)
	var campaign_token := store.slot_token(campaign, 2)
	var old_token := store.slot_token(adventure, 1)
	var entries := store.list_slots({}, adventure)
	assert(entries.size() == store.slot_limit(adventure) and entries[0].available and entries[0].heroes.is_empty())
	assert(entries[0].raid == 1 and entries[0].stage == ExpeditionState.HIRE)
	assert(entries[1].token.is_empty() and not entries[1].available)
	assert(not store.delete_slot(adventure, 1, "stale"))
	assert(not store.save_game(GameSession.create_adventure(null, null, "quiet_descent"), {}, 1, "stale"))
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	menu._maps_directory = maps_dir
	menu._save_store = store
	root.add_child(menu)
	await menu.transition_finished
	menu._open_mode_menu(adventure)
	assert(not menu._continue_game_button.disabled and not menu._new_game_button.disabled)
	menu._continue_saved_game()
	assert(menu._adventure_stage_session.expedition.expedition_id == last.expedition.expedition_id)
	menu._open_mode_menu(adventure)
	menu._open_slots(false)
	assert(menu._slots._buttons.size() == 9)
	menu._slots._select(0)
	menu._slots._primary.pressed.emit()
	assert(menu._adventure_stage_session.expedition.expedition_id == first.expedition.expedition_id)
	assert(menu._adventure_stage_session.gold == first.gold)
	menu._open_mode_menu(adventure)
	menu._open_slots(true)
	assert(menu._slots._selected == 1)
	for dimensions in [Vector2i(640, 360), Vector2i(800, 480), Vector2i(1280, 800), Vector2i(600, 900), Vector2i(1920, 1080)]:
		root.size = dimensions
		for frame in range(5):
			await process_frame
		var area := Rect2(Vector2.ZERO, menu.size).grow(1.0)
		assert(area.encloses(menu._slots.get_global_rect()))
		for button in [menu._slots._primary, menu._slots._delete, menu._slots._back]:
			assert(area.encloses(button.get_global_rect()), str(button.get_global_rect()))
			assert(button.size.y >= 48)
	menu._slots._select(0)
	await process_frame
	await _mouse_click(menu._slots._primary)
	assert(menu._slots._confirm.visible)
	menu._slots._confirm.canceled.emit()
	menu._slots._confirm.hide()
	assert(store.slot_token(adventure, 1) == old_token)
	menu._slots._primary.pressed.emit()
	menu._slots._confirm.hide()
	menu._slots._confirm.confirmed.emit()
	assert(store.slot_token(adventure, 1) == old_token)
	assert(menu._adventure_stage_session.expedition.needs_difficulty())
	assert(menu._adventure_continue.disabled)
	var canceled_name := menu._adventure_name.text
	assert(ExpeditionState.valid_name(canceled_name))
	menu._adventure_name.text = canceled_name + "!" if canceled_name.length() < ExpeditionState.MAX_NAME_LENGTH else "Отменённая экспедиция"
	menu._adventure_name.text_changed.emit(menu._adventure_name.text)
	var profiles := menu._adventure_stage_session.adventure_profile.difficulty_settings.profiles
	menu._adventure_difficulty_picker.select_difficulty(profiles.back().difficulty_id)
	assert(not menu._adventure_continue.disabled)
	assert(store.slot_token(adventure, 1) == old_token)
	menu._leave_adventure_stage()
	assert(store.slot_token(adventure, 1) == old_token)
	menu._slots._select(0)
	menu._slots._primary.pressed.emit()
	menu._slots._confirm.hide()
	menu._slots._confirm.confirmed.emit()
	_choose_difficulty(menu)
	var replaced := store.load_game({}, adventure, 1)
	assert(replaced != null and replaced.expedition.expedition_id != first.expedition.expedition_id)
	assert(replaced.expedition.expedition_name == menu._adventure_name.text.strip_edges())
	assert(replaced.gold == replaced.adventure_profile.starting_gold and replaced.party_members().is_empty())
	assert(not FileAccess.file_exists(store.slot_path(adventure, 1, ProgressSaveStore.BACKUP_FILE)))
	assert(menu._adventure_stage_session.expedition.expedition_id == replaced.expedition.expedition_id)
	menu._open_mode_menu(adventure)
	menu._open_slots(true)
	menu._slots._select(1)
	await process_frame
	Input.emulate_mouse_from_touch = true
	await _touch_tap(menu._slots._primary)
	assert(menu._adventure_stage_session.save_slot_id() == 0)
	assert(not store.slot_occupied(adventure, 2))
	_choose_difficulty(menu)
	assert(menu._adventure_stage_session.save_slot_id() == 2)
	assert(store.load_game({}, adventure, 2).party_members().is_empty())
	menu._open_mode_menu(adventure)
	menu._open_slots(false)
	menu._slots._select(0)
	menu._slots._delete.pressed.emit()
	assert(menu._slots._confirm.visible)
	menu._slots._confirm.canceled.emit()
	menu._slots._confirm.hide()
	assert(store.slot_occupied(adventure, 1))
	menu._slots._delete.pressed.emit()
	menu._slots._confirm.hide()
	menu._slots._confirm.confirmed.emit()
	assert(not store.slot_occupied(adventure, 1))
	assert(store.slot_token(adventure, 9) == other_token and store.slot_token(campaign, 2) == campaign_token)
	menu._open_mode_menu(campaign)
	menu._open_slots(false)
	assert(menu._slots._buttons.size() == 8 and menu._slots._selected == 1)
	assert(menu._slots._entries[1].hero_ids.size() == 1)
	assert(menu._slots._entries[1].map_name == map.display_name)
	for slot_id in range(1, store.slot_limit(adventure) + 1):
		if not store.slot_occupied(adventure, slot_id):
			assert(store.save_game(GameSession.create_adventure(null, null, "quiet_descent"), {}, slot_id))
	assert(store.first_free_slot(adventure) == 0)
	menu._open_mode_menu(adventure)
	menu._open_slots(true)
	assert(menu._slots._primary.text == "Перезаписать")
	var before := store.slot_token(adventure, 1)
	menu._slots._primary.pressed.emit()
	assert(menu._slots._confirm.visible and store.slot_token(adventure, 1) == before)
	menu._slots._confirm.hide()
	menu._slots._confirm.canceled.emit()
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await process_frame
	print("Save slots: creation, confirmation, overwrite, deletion, latest, category isolation, responsive layout OK")
	quit()


func _choose_difficulty(menu: MainMenu) -> void:
	assert(menu._adventure_difficulty_picker.visible and menu._adventure_difficulty_picker.get_child_count() == menu._adventure_stage_session.adventure_profile.difficulty_settings.level_count)
	var picker := menu._adventure_difficulty_picker
	var profiles := menu._adventure_stage_session.adventure_profile.difficulty_settings.profiles
	assert(picker.selected_id.is_empty() and menu._adventure_continue.disabled)
	for button in picker._buttons.values():
		assert(not button.button_pressed)
	var name := menu._adventure_name.text
	assert(ExpeditionState.valid_name(name))
	picker.select_difficulty(profiles.back().difficulty_id)
	assert(not menu._adventure_continue.disabled)
	menu._adventure_name.text = "   "
	menu._adventure_name.text_changed.emit(menu._adventure_name.text)
	assert(menu._adventure_continue.disabled)
	menu._adventure_name.text = name
	menu._adventure_name.text_changed.emit(name)
	picker.select_difficulty(profiles.front().difficulty_id)
	assert(picker.selected_id == profiles.front().difficulty_id)
	for id in picker._buttons:
		assert(picker._buttons[id].button_pressed == (id == picker.selected_id))
	assert(not menu._adventure_continue.disabled)
	menu._adventure_continue.pressed.emit()
	assert(menu._adventure_stage_session.expedition.expedition_name == name)
	assert(menu._adventure_stage_session.expedition.difficulty_id == profiles.front().difficulty_id)


func _mouse_click(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame


func _touch_tap(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = button.get_global_rect().get_center()
		event.index = 0
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame

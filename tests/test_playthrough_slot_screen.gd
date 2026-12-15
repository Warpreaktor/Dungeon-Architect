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
	assert(gallery._selected_slot == 9 and gallery._cards.front().button_pressed)
	assert(root.gui_get_focus_owner() == gallery._cards.front())
	var stale_entry: Dictionary = gallery._entries.back().duplicate(true)
	first.gold += 11
	assert(store.save_game(first, {}), store.last_error)
	old_token = store.slot_token(adventure, 1)
	gallery._choose(stale_entry)
	assert(gallery.visible and menu._adventure_stage_session == null and gallery._error.visible)
	assert(store.slot_token(adventure, 1) == old_token)
	assert(gallery._entries.front().slot_id == 1)
	gallery._choose(stale_entry)
	assert(gallery.visible and menu._adventure_stage_session == null)
	gallery._continue_buttons[1].pressed.emit()
	assert(menu._adventure_stage_session.expedition.expedition_id == first.expedition.expedition_id)
	assert(menu._adventure_stage_session.gold == first.gold)
	menu._open_mode_menu(adventure)
	for dimensions in [Vector2i(640, 360), Vector2i(800, 480), Vector2i(1280, 800), Vector2i(360, 640), Vector2i(1920, 1080)]:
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
	assert(not store.slot_occupied(adventure, 2))
	var canceled_name := menu._adventure_name.text
	assert(ExpeditionState.valid_name(canceled_name))
	menu._adventure_name.text = canceled_name + "!" if canceled_name.length() < ExpeditionState.MAX_NAME_LENGTH else "Отменённая экспедиция"
	menu._adventure_name.text_changed.emit(menu._adventure_name.text)
	var profiles := menu._adventure_stage_session.adventure_profile.difficulty_settings.profiles
	menu._adventure_difficulty_picker.select_difficulty(profiles.back().difficulty_id)
	assert(not menu._adventure_continue.disabled)
	menu._leave_adventure_stage()
	assert(not store.slot_occupied(adventure, 2) and gallery._entries.size() == 2)
	await process_frame
	Input.emulate_mouse_from_touch = true
	var competing_slot := store.first_free_slot(adventure)
	var competing := GameSession.create_adventure(null, null, "quiet_descent")
	assert(store.save_game(competing, {}, competing_slot), store.last_error)
	var competing_token := store.slot_token(adventure, competing_slot)
	await _touch_tap(gallery._new_card)
	assert(menu._adventure_stage_session.save_slot_id() == 0)
	assert(menu.save_before_exit())
	var occupied_during_creation := store.first_free_slot(adventure)
	assert(store.save_game(GameSession.create_adventure(null, null, "quiet_descent"), {}, occupied_during_creation))
	var occupied_token := store.slot_token(adventure, occupied_during_creation)
	var created_slot := store.first_free_slot(adventure)
	_choose_difficulty(menu)
	assert(menu._adventure_stage_session.save_slot_id() == created_slot)
	assert(store.load_game({}, adventure, created_slot).party_members().is_empty())
	assert(store.slot_token(adventure, competing_slot) == competing_token)
	assert(store.slot_token(adventure, occupied_during_creation) == occupied_token)
	assert(store.delete_slot(adventure, competing_slot, competing_token))
	assert(store.delete_slot(adventure, occupied_during_creation, occupied_token))
	assert(store.slot_token(adventure, 1) == old_token)
	menu._open_mode_menu(adventure)
	assert(gallery._entries[0].slot_id == created_slot)
	var entry: Dictionary = {}
	for candidate in gallery._entries:
		if candidate.slot_id == 1:
			entry = candidate
	assert(not entry.is_empty())
	var manage := gallery._menus[1] as MenuButton
	manage.grab_focus()
	await process_frame
	await _mouse_click(manage)
	assert(manage.get_popup().visible and not gallery._confirm.visible)
	assert(store.slot_token(adventure, 1) == old_token)
	_activate_manage_item(manage.get_popup())
	assert(gallery._confirm.visible and gallery._pending.slot_id == 1)
	assert(first.expedition.expedition_name in gallery._confirm.dialog_text)
	assert(gallery._confirm.get_cancel_button().has_focus())
	gallery._confirm.get_cancel_button().pressed.emit()
	assert(not gallery._confirm.visible and gallery._pending.is_empty())
	assert(manage.has_focus() and store.slot_token(adventure, 1) == old_token)
	await _touch_tap(manage)
	assert(manage.get_popup().visible)
	_activate_manage_item(manage.get_popup())
	assert(gallery._confirm.visible)
	gallery._confirm.get_close_button().pressed.emit()
	assert(not gallery._confirm.visible and gallery._pending.is_empty())
	assert(store.slot_token(adventure, 1) == old_token)
	gallery._request_delete(entry, manage)
	assert(gallery._confirm.visible)
	first.gold += 1
	assert(store.save_game(first, {}), store.last_error)
	old_token = store.slot_token(adventure, 1)
	gallery._confirm.get_ok_button().pressed.emit()
	assert(gallery.visible and gallery._error.visible and not gallery._confirm.visible)
	assert(store.slot_token(adventure, 1) == old_token)
	manage.get_popup().id_pressed.emit(0)
	assert(not gallery._confirm.visible and gallery._pending.is_empty())
	manage = gallery._menus[1] as MenuButton
	manage.get_popup().id_pressed.emit(0)
	assert(gallery._confirm.visible)
	menu._open_mode_menu(campaign)
	assert(not gallery._confirm.visible and gallery._pending.is_empty())
	gallery._confirm.confirmed.emit()
	manage.get_popup().id_pressed.emit(0)
	assert(not gallery._confirm.visible and store.slot_token(campaign, 2) == campaign_token)
	assert(store.slot_token(adventure, 1) == old_token)
	menu._open_mode_menu(adventure)
	manage = gallery._menus[1] as MenuButton
	manage.get_popup().id_pressed.emit(0)
	assert(gallery._confirm.visible)
	gallery.hide()
	assert(not gallery._confirm.visible and gallery._pending.is_empty())
	gallery._confirm.confirmed.emit()
	assert(store.slot_token(adventure, 1) == old_token)
	menu._open_mode_menu(adventure)
	manage = gallery._menus[1] as MenuButton
	manage.get_popup().id_pressed.emit(0)
	assert(gallery._confirm.visible)
	gallery._confirm.get_ok_button().pressed.emit()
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
	print("Save slots: gallery creation, no overwrite, deletion, latest, category isolation, responsive layout OK")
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

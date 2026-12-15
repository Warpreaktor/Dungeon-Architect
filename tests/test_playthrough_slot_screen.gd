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
	var campaign_definition := store.campaign_library.create_campaign("Кампания проверки галереи", map.map_id, maps)
	assert(campaign_definition != null and campaign_session.set_campaign(campaign_definition))
	assert(store.save_game(campaign_session, maps, 2), store.last_error)
	var first := GameSession.create_adventure(null, 123, "quiet_descent")
	assert(store.save_game(first, {}, 1), store.last_error)
	first.gold += 17
	assert(store.save_game(first, {}), store.last_error)
	var long_name := "Братство " + "невероятноотважных".repeat(3)
	long_name = long_name.substr(0, ExpeditionState.MAX_NAME_LENGTH)
	var last := GameSession.create_adventure(null, 456, "quiet_descent", long_name)
	var hero_ids := last.adventure_profile.available_hero_ids().slice(0, last.adventure_profile.max_party_size)
	for hero_id in hero_ids:
		last.gold += last.adventure_profile.hire_price(hero_id)
		assert(last.adventure_hire(last.expedition.revision, hero_id))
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
	menu._campaign_library = store.campaign_library
	root.add_child(menu)
	await menu.transition_finished
	menu._open_mode_menu(adventure)
	var gallery := menu._slots
	assert(gallery._entries.size() == 2 and gallery._new_card != null)
	assert(gallery._entries[0].slot_id == 9 and gallery._entries[1].slot_id == 1)
	assert(gallery._list.get_child_count() == 3 and gallery._list.get_child(2) == gallery._new_card)
	var full_card := gallery._cards.front() as Button
	assert(full_card.get_node("Content/Heading").text == last.expedition.expedition_name)
	assert(full_card.get_node("Content/Stage").text == PlaythroughGalleryModel.stage_name(last.expedition.stage))
	assert(not full_card.get_node("Content/Location").visible)
	var portraits := full_card.get_node("Content/Portraits")
	assert(portraits.get_child_count() == last.party_members().size())
	for index in range(hero_ids.size()):
		assert(portraits.get_child(index).texture == HeroCatalog.get_hero(hero_ids[index]).portrait)
	assert(not gallery._cards.back().get_node("Content/Portraits").visible)
	assert(full_card.get_node("Content/SavedAt").text == PlaythroughGalleryModel.saved_at(gallery._entries.front()))
	root.size = Vector2i(1280, 800)
	for frame in range(5):
		await process_frame
	assert(gallery._selected_slot == 0)
	full_card.grab_focus()
	await process_frame
	assert(gallery._selected_slot == 0 and menu._adventure_stage_session == null)
	await _mouse_click(full_card)
	assert(gallery._selected_slot == 9 and full_card.button_pressed)
	assert(gallery.visible and menu._adventure_stage_session == null)
	Input.emulate_mouse_from_touch = true
	await _touch_tap(gallery._cards.back())
	assert(gallery._selected_slot == 1 and not full_card.button_pressed)
	assert(gallery.visible and menu._adventure_stage_session == null)
	await _mouse_click(gallery._continue_buttons[9])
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
		assert(area.encloses(gallery.get_global_rect()), str(dimensions) + " " + str(gallery.get_global_rect()))
		assert(area.encloses(gallery._back.get_global_rect()))
		assert(gallery._scroll.size.y > 0)
		for card in gallery._list.get_children():
			assert(card.get_global_rect().end.x <= gallery._scroll.get_global_rect().end.x + 1)
			var content := card.get_node_or_null("Content") as VBoxContainer
			if content != null:
				for child: Control in content.get_children():
					if child.visible:
						assert(card.get_global_rect().grow(1.0).encloses(child.get_global_rect()), str(dimensions) + " " + str(child.name))
	root.size = Vector2i(1280, 800)
	for frame in range(5):
		await process_frame
	await _mouse_click(gallery._new_card)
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
	assert(gallery._entries.size() == 2 and gallery._new_card != null and not gallery._menus.has(1))
	assert(root.gui_get_focus_owner() in gallery._cards)
	gallery._confirm.confirmed.emit()
	assert(store.slot_token(adventure, 9) == other_token and store.slot_token(campaign, 2) == campaign_token)
	menu._open_mode_menu(campaign)
	assert(gallery._entries.size() == 1 and gallery._entries[0].slot_id == 2)
	assert(gallery._selected_slot == 0)
	gallery._choose(stale_entry)
	assert(gallery.visible and menu._adventure_stage_session == null and gallery._selected_slot == 0)
	assert(gallery._entries[0].hero_ids.size() == 1)
	assert(gallery._entries[0].map_name == map.display_name)
	assert(gallery._cards[0].get_node("Content/Heading").text == campaign_definition.display_name)
	assert(gallery._cards[0].get_node("Content/Location").text == map.display_name)
	var resumed_campaigns: Array[GameSession] = []
	menu.continue_game_requested.connect(func(session: GameSession) -> void: resumed_campaigns.append(session))
	gallery._continue_buttons[2].pressed.emit()
	assert(resumed_campaigns.size() == 1 and resumed_campaigns[0].save_slot_id() == 2)
	assert(resumed_campaigns[0].map_data.map_id == map.map_id)
	menu._open_mode_menu(adventure)
	gallery._select_entry(gallery._entries.front())
	var selected_adventure := gallery._selected_slot
	menu._open_mode_menu(campaign)
	assert(gallery._selected_slot == 2 and gallery._cards.front().button_pressed)
	var map_path := maps_dir.path_join(map.map_id + ".json")
	var hidden_map_path := map_path + ".hidden"
	assert(DirAccess.rename_absolute(map_path, hidden_map_path) == OK)
	gallery._continue_buttons[2].pressed.emit()
	assert(resumed_campaigns.size() == 1 and gallery.visible and gallery._error.visible)
	assert(store.slot_token(campaign, 2) == campaign_token)
	assert(DirAccess.rename_absolute(hidden_map_path, map_path) == OK)
	menu._open_mode_menu(campaign)
	assert(not gallery._error.visible and not gallery._continue_buttons[2].disabled)
	gallery._continue_buttons[2].pressed.emit()
	assert(resumed_campaigns.size() == 2 and resumed_campaigns.back().save_slot_id() == 2)
	menu._open_mode_menu(campaign)
	var campaign_free := store.first_free_slot(campaign)
	gallery._new_card.pressed.emit()
	await menu.transition_finished
	assert(menu._library.visible and not store.slot_occupied(campaign, campaign_free))
	menu._animate_library_back()
	await menu.transition_finished
	assert(gallery.visible and not store.slot_occupied(campaign, campaign_free))
	gallery._new_card.pressed.emit()
	await menu.transition_finished
	for index in range(menu._campaigns.size()):
		if menu._campaigns[index].campaign_id == campaign_definition.campaign_id:
			menu._select_library_index(index)
			break
	menu._start_selected()
	assert(menu._hero_selection.visible)
	var competing_campaign := GameSession.start_for(map)
	assert(competing_campaign.set_campaign(campaign_definition))
	assert(store.save_game(competing_campaign, maps, campaign_free), store.last_error)
	var competing_campaign_token := store.slot_token(campaign, campaign_free)
	var campaign_created_slot := store.first_free_slot(campaign)
	menu._launch_selected_party(["varg"])
	assert(resumed_campaigns.size() == 3 and resumed_campaigns.back().save_slot_id() == campaign_created_slot)
	assert(store.slot_token(campaign, campaign_free) == competing_campaign_token)
	assert(store.slot_token(campaign, 2) == campaign_token)
	menu._launch_selected_party(["varg"])
	assert(resumed_campaigns.size() == 3)
	menu._open_mode_menu(adventure)
	assert(gallery._selected_slot == selected_adventure)
	gallery._new_card.pressed.emit()
	var draft := menu._adventure_stage_session
	assert(draft != null and draft.save_slot_id() == 0)
	for slot_id in range(1, store.slot_limit(adventure) + 1):
		if not store.slot_occupied(adventure, slot_id):
			assert(store.save_game(GameSession.create_adventure(null, null, "quiet_descent"), {}, slot_id))
	assert(store.first_free_slot(adventure) == 0)
	var tokens := {}
	for slot_id in range(1, store.slot_limit(adventure) + 1):
		tokens[slot_id] = store.slot_token(adventure, slot_id)
	_choose_difficulty(menu)
	assert(draft.save_slot_id() == 0 and draft._autosave == null)
	assert(menu._adventure_stage.visible and menu._adventure_stage_title.visible)
	assert(menu._creating_playthrough and menu.save_before_exit())
	var stale_new_card := gallery._new_card
	for slot_id in tokens:
		assert(store.slot_token(adventure, slot_id) == tokens[slot_id])
	var retry_slot := 1
	assert(store.delete_slot(adventure, retry_slot, tokens[retry_slot]))
	var original_directory := store.directory
	var blocked_directory := folder.path_join("blocked_save_directory")
	var blocker := FileAccess.open(blocked_directory, FileAccess.WRITE)
	assert(blocker != null)
	blocker.store_string("blocked")
	blocker = null
	store.directory = blocked_directory
	menu._adventure_continue.pressed.emit()
	assert(draft.save_slot_id() == 0 and draft._autosave == null and menu._adventure_stage.visible)
	store.directory = original_directory
	assert(not store.slot_occupied(adventure, retry_slot))
	menu._adventure_continue.pressed.emit()
	assert(draft.save_slot_id() == retry_slot and draft._autosave != null)
	assert(store.load_game({}, adventure, retry_slot).expedition.expedition_id == draft.expedition.expedition_id)
	for slot_id in tokens:
		if slot_id != retry_slot:
			assert(store.slot_token(adventure, slot_id) == tokens[slot_id])
	menu._open_mode_menu(adventure)
	assert(gallery._new_card == null and gallery._entries.size() == store.slot_limit(adventure))
	var before := store.slot_token(adventure, retry_slot)
	stale_new_card.pressed.emit()
	assert(gallery.visible and menu._adventure_stage_session == null)
	menu._create_playthrough(adventure)
	assert(store.slot_token(adventure, retry_slot) == before and gallery.visible and gallery._error.visible)
	menu._open_records()
	assert(menu._record_board.visible and not gallery.visible)
	var record_return_session := store.load_game({}, adventure, retry_slot)
	assert(record_return_session != null)
	record_return_session.gold += 1
	assert(store.save_game(record_return_session, {}), store.last_error)
	var record_return_token := store.slot_token(adventure, retry_slot)
	menu._record_board._close()
	assert(gallery.visible and not menu._record_board.visible)
	assert(gallery._entries.front().slot_id == retry_slot and gallery._entries.front().token == record_return_token)
	assert(gallery._records.has_focus())
	var incomplete: Array[Dictionary] = [{"slot_id": 1, "token": "old", "available": true, "hero_ids": ["unknown_hero"], "expedition_name": null, "map_name": null}, {"slot_id": 2, "token": "old2", "available": false}]
	gallery.configure(adventure, incomplete, false)
	var old_portraits := gallery._cards[0].get_node("Content/Portraits")
	assert(old_portraits.get_child_count() == 1 and old_portraits.get_child(0).texture == null)
	assert(not gallery._cards[0].get_node("Content/SavedAt").visible)
	assert(not gallery._cards[0].get_node("Content/Location").visible)
	assert(not gallery._cards[1].get_node("Content/Portraits").visible)
	assert(gallery._continue_buttons[2].disabled)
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


func _activate_manage_item(popup: PopupMenu) -> void:
	popup.hide()
	popup.id_pressed.emit(popup.get_item_id(0))

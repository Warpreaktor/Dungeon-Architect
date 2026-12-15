extends SceneTree

const ADVENTURE := PlaythroughCategory.ADVENTURE
const CAMPAIGN := PlaythroughCategory.CAMPAIGN
const SAME_NAME := "Братство невероятноотважныхневероятноотважныхневероятноотважных"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "child":
		await _check_gallery(args[1])
		quit()
		return
	var folder := "user://gallery_acceptance_%d" % Time.get_ticks_usec()
	var store := _store(folder)
	for slot_id in range(1, store.slot_limit(ADVENTURE) + 1):
		var suffix := " %d" % slot_id if slot_id > 2 else ""
		var name := SAME_NAME.substr(0, ExpeditionState.MAX_NAME_LENGTH - suffix.length()) + suffix
		var session := GameSession.create_adventure(null, slot_id, "quiet_descent", name)
		assert(session != null)
		session.gold += slot_id
		if slot_id % 2 == 0:
			assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
		assert(store.save_game(session, {}, slot_id), store.last_error)
	var broken_slot := store.slot_limit(ADVENTURE)
	var file := FileAccess.open(store.slot_path(ADVENTURE, broken_slot), FileAccess.WRITE)
	assert(file != null)
	file.store_string("broken save")
	file = null
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "acceptance_campaign"
	map.display_name = "Катакомбы"
	assert(map.place_entity("player_spawn", 2, 2))
	assert(DirAccess.make_dir_recursive_absolute(folder.path_join("maps")) == OK)
	file = FileAccess.open(folder.path_join("maps").path_join(map.map_id + ".json"), FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(map.to_dict()))
	file = null
	var campaign := GameSession.start_for(map)
	assert(store.save_game(campaign, {map.map_id: map}, 1), store.last_error)
	var output: Array = []
	var child_args := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_playthrough_gallery_acceptance.gd", "--", "child", folder])
	var code := OS.execute(OS.get_executable_path(), child_args, output, true)
	var log := "".join(output)
	print(log)
	if code != 0 or log.contains("SCRIPT ERROR:") or not log.contains("Gallery acceptance OK"):
		quit(1)
		return
	assert(not _store(folder).slot_occupied(ADVENTURE, broken_slot))
	assert(_store(folder).slot_occupied(CAMPAIGN, 1))
	quit()


func _store(folder: String) -> ProgressSaveStore:
	return ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))


func _check_gallery(folder: String) -> void:
	var store := _store(folder)
	var tokens := {}
	for slot_id in range(1, store.slot_limit(ADVENTURE) + 1):
		tokens[slot_id] = store.slot_token(ADVENTURE, slot_id)
		assert(not str(tokens[slot_id]).is_empty())
	var campaign_token := store.slot_token(CAMPAIGN, 1)
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	menu._maps_directory = folder.path_join("maps")
	menu._save_store = store
	menu._campaign_library = store.campaign_library
	root.add_child(menu)
	await menu.transition_finished
	menu._open_mode_menu(ADVENTURE)
	var gallery := menu._slots
	assert(gallery._entries.size() == store.slot_limit(ADVENTURE))
	assert(gallery._new_card == null)
	var broken_slot := store.slot_limit(ADVENTURE)
	assert(gallery._continue_buttons[broken_slot].disabled)
	for entry in gallery._entries:
		if entry.available and int(entry.slot_id) > 2:
			assert(str(entry.heading).ends_with(" %d" % int(entry.slot_id)))
	for dimensions in [Vector2i(320, 568), Vector2i(360, 640), Vector2i(640, 360), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		root.size = dimensions
		await _settle()
		var bounds := Rect2(Vector2.ZERO, Vector2(root.size)).grow(1.0)
		assert(bounds.encloses(gallery.get_global_rect()), str(dimensions) + " gallery " + str(gallery.get_global_rect()))
		assert(bounds.encloses(gallery._back.get_global_rect()) and bounds.encloses(gallery._records.get_global_rect()))
		for card in gallery._cards:
			assert(card.get_global_rect().end.x <= gallery._scroll.get_global_rect().end.x + 1)
			var content := card.get_node("Content") as VBoxContainer
			var heading := content.get_node("Heading") as Label
			assert(heading.get_visible_line_count() == heading.get_line_count(), str(dimensions) + " clipped title " + heading.text)
			assert(card.accessibility_name == heading.text)
			for child: Control in content.get_children():
				if child.visible:
					assert(card.get_global_rect().grow(1.0).encloses(child.get_global_rect()), str(dimensions) + " " + str(child.name))
		if dimensions.x <= 360:
			assert(gallery._list.columns == 1)
		if dimensions.x >= 1024:
			assert(gallery._list.columns > 1)
	var chosen_slot := 1
	var expected := store.load_game({}, ADVENTURE, chosen_slot)
	assert(expected != null)
	gallery._continue_buttons[chosen_slot].grab_focus()
	await _settle()
	await _key(KEY_ENTER)
	assert(menu._adventure_stage_session != null)
	assert(menu._adventure_stage_session.expedition.expedition_id == expected.expedition.expedition_id)
	assert(menu._adventure_stage_session.gold == expected.gold)
	menu._open_mode_menu(ADVENTURE)
	assert(gallery._selected_slot == chosen_slot)
	gallery._menus[broken_slot].grab_focus()
	await _settle()
	await _key(KEY_ENTER)
	assert(gallery._menus[broken_slot].get_popup().visible)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	assert(gallery._confirm.visible and gallery._pending.slot_id == broken_slot)
	await _key(KEY_ESCAPE)
	assert(not gallery._confirm.visible and gallery._menus[broken_slot].has_focus())
	assert(store.slot_token(ADVENTURE, broken_slot) == tokens[broken_slot])
	await _key(KEY_ENTER)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	assert(gallery._confirm.visible)
	gallery._confirm.get_ok_button().grab_focus()
	await _key(KEY_ENTER)
	assert(not store.slot_occupied(ADVENTURE, broken_slot))
	assert(gallery._new_card != null and gallery._list.get_child(gallery._list.get_child_count() - 1) == gallery._new_card)
	assert(root.gui_get_focus_owner() in gallery._cards)
	for slot_id in tokens:
		if slot_id != broken_slot:
			assert(store.slot_token(ADVENTURE, slot_id) == tokens[slot_id])
	assert(store.slot_token(CAMPAIGN, 1) == campaign_token)
	menu._open_mode_menu(CAMPAIGN)
	assert(gallery._entries.size() == 1 and gallery._entries[0].token == campaign_token)
	assert(not gallery._records.visible)
	menu._open_mode_menu(ADVENTURE)
	assert(gallery._entries.size() == tokens.size() - 1)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await process_frame
	print("Gallery acceptance OK")


func _settle() -> void:
	for frame in range(6):
		await process_frame


func _key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame

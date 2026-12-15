extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _settle() -> void:
	for frame in range(8):
		await process_frame


func _click(button: Button, touch: bool = false) -> void:
	var point := button.get_global_rect().get_center()
	for down in [true, false]:
		if touch:
			var event := InputEventScreenTouch.new()
			event.position = point
			event.index = 0
			event.pressed = down
			Input.parse_input_event(event)
		else:
			var event := InputEventMouseButton.new()
			event.position = point
			event.global_position = point
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			Input.parse_input_event(event)
		await process_frame


func _assert_layout(menu: MainMenu, picker: AdventureOfferSelection, expected_columns: int) -> void:
	var bounds := Rect2(Vector2.ZERO, menu.size).grow(1)
	for node in [menu._adventure_stage_title, picker._difficulty, picker._scroll, menu._adventure_stage_back]:
		assert(bounds.encloses(node.get_global_rect()), "%s outside %s: %s" % [node.name, bounds, node.get_global_rect()])
	assert(picker._grid.columns == expected_columns, str(picker._grid.columns))
	assert(picker._scroll.size.y >= 48)
	assert(picker._scroll.get_h_scroll_bar().max_value <= picker._scroll.get_h_scroll_bar().page + 1)
	for card in picker._buttons.values():
		assert(card.size.y >= AdventureOfferSelection.CARD_MIN_HEIGHT)
		assert(card.get_global_rect().position.x >= picker._scroll.get_global_rect().position.x - 1)
		assert(card.get_global_rect().end.x <= picker._scroll.get_global_rect().end.x + 1)


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var folder := "user://offer_screen_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var session := GameSession.create_adventure(null, 42, "cursed_catacombs")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var result := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	assert(result.ok and session.adventure_publish_offer_geometry(result))
	assert(store.save_game(session, {}, 1), store.last_error)
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	menu._save_store = store
	menu._maps_directory = folder.path_join("maps")
	root.add_child(menu)
	await menu.transition_finished
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	menu._slots._choose(menu._slots._entries[0])
	await _settle()
	session = menu._adventure_stage_session
	var picker := menu._adventure_offer_selection
	var passports := session.expedition.offer_passports()
	assert(picker.is_visible_in_tree() and picker._buttons.size() == session.adventure_profile.offer_count)
	assert(picker._difficulty.text == "Сложность: " + session.adventure_profile.difficulty_settings.profile(session.expedition.difficulty_id).display_name)
	assert(picker.selected_map_id.is_empty())
	for passport in passports:
		var button: Button = picker._buttons[passport.id]
		var architecture := DungeonGenerationCatalog.definition(passport.architecture_id)
		var theme := AdventureThemeCatalog.definition(passport.theme_id)
		assert(button.text == "%s\n%d × %d\nАрхитектура: %s\nСтиль: %s" % [passport.name, passport.width, passport.height, architecture.display_name, theme.display_name])
		assert(button.icon == null and button.tooltip_text.is_empty() and button.get_child_count() == 0)
	var original := session.expedition.to_snapshot()
	for scenario in [[Vector2i(1280, 800), 3], [Vector2i(640, 360), 2], [Vector2i(360, 640), 1], [Vector2i(600, 900), 2], [Vector2i(1920, 1080), 3]]:
		root.size = scenario[0]
		await _settle()
		_assert_layout(menu, picker, scenario[1])
	root.size = Vector2i(360, 640)
	await _settle()
	var last_card: Button = picker._buttons[passports[2].id]
	last_card.grab_focus()
	await _settle()
	assert(picker._scroll.scroll_vertical > 0)
	assert(picker._scroll.get_global_rect().grow(1).encloses(last_card.get_global_rect()))
	assert(picker.selected_map_id.is_empty())
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
	assert(picker.selected_map_id == passports[2].id)
	root.size = Vector2i(1280, 800)
	await _settle()
	assert(picker.selected_map_id == passports[2].id and last_card.button_pressed)
	await _click(picker._buttons[passports[1].id])
	assert(picker.selected_map_id == passports[1].id and picker._buttons[passports[1].id].button_pressed)
	Input.emulate_mouse_from_touch = true
	await _click(picker._buttons[passports[2].id], true)
	assert(picker.selected_map_id == passports[2].id and not picker._buttons[passports[1].id].button_pressed)
	assert(session.expedition.to_snapshot() == original)
	var difficulty := session.adventure_profile.difficulty_settings.profiles[2]
	assert(not menu._adventure_continue.disabled)
	menu._adventure_continue.pressed.emit()
	assert(session.expedition.stage == ExpeditionState.PREPARATION and session.expedition.selected_map_id == passports[2].id)
	assert(not picker.visible and menu._shop_view.visible)
	var shop_before := session.expedition.shop_snapshot()
	var job_before := session.expedition.generation_request()
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_confirm_selection(session.expedition.revision, passports[0].id))
	assert(menu._shop_view.visible and not picker.visible and session.expedition.stage == ExpeditionState.PREPARATION)
	assert(session.expedition.shop_snapshot() == shop_before and session.expedition.generation_request() == job_before)
	assert(session.flush_autosave())
	menu._leave_adventure_stage()
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	menu._slots._choose(menu._slots._entries[0])
	await _settle()
	assert(menu._shop_view.visible and not picker.visible and not menu._hero_selection.visible)
	var hiring_session := menu._adventure_stage_session
	assert(hiring_session.expedition.stage == ExpeditionState.PREPARATION and hiring_session.expedition.selected_map_id == passports[2].id)
	assert(hiring_session.expedition.offer_passports() == passports)
	assert(hiring_session.expedition.selected_difficulty_id == difficulty.difficulty_id)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await process_frame
	assert(not hiring_session._autosave.has_pending_write())
	var saved := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(saved != null and saved.expedition.stage == ExpeditionState.PREPARATION)
	assert(saved.expedition.expedition_id == hiring_session.expedition.expedition_id)
	print("Adventure offer screen: passport fields, responsive cards, keyboard/mouse/touch, saved selection, read-only difficulty and navigation OK")
	quit()

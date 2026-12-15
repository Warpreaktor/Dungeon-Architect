extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _settle() -> void:
	for frame in range(6):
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


func _wait_flight(picker: HeroSelection) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while picker._drag_layer.card != null and Time.get_ticks_msec() < deadline:
		await process_frame
	await _settle()
	assert(picker._drag_layer.card == null)


func _drag(picker: HeroSelection, from: Vector2, to: Vector2, touch: bool) -> void:
	if touch:
		var start := InputEventScreenTouch.new()
		start.index = 0
		start.position = from
		start.pressed = true
		Input.parse_input_event(start)
		await process_frame
		await create_timer(float(HeroSelection.TOUCH_HOLD_MS + 20) / 1000.0).timeout
		var motion := InputEventScreenDrag.new()
		motion.index = 0
		motion.position = to
		motion.relative = to - from
		Input.parse_input_event(motion)
		await process_frame
		var finish := InputEventScreenTouch.new()
		finish.index = 0
		finish.position = to
		Input.parse_input_event(finish)
	else:
		var start := InputEventMouseButton.new()
		start.button_index = MOUSE_BUTTON_LEFT
		start.position = from
		start.pressed = true
		Input.parse_input_event(start)
		await process_frame
		var motion := InputEventMouseMotion.new()
		motion.position = to
		motion.relative = to - from
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(motion)
		await process_frame
		var finish := InputEventMouseButton.new()
		finish.button_index = MOUSE_BUTTON_LEFT
		finish.position = to
		Input.parse_input_event(finish)
	await process_frame


func _assert_layout(menu: MainMenu, picker: HeroSelection) -> void:
	var area := Rect2(Vector2.ZERO, menu.size).grow(1.0)
	assert(area.encloses(picker.get_global_rect()), str(picker.get_global_rect()))
	for node in [picker._hire_budget, picker._start_button, picker._hire_exit_button, picker._preview.catalog_button, picker._party_bar]:
		if node.is_visible_in_tree():
			assert(area.encloses(node.get_global_rect()), "%s %s outside %s" % [node.name, node.get_global_rect(), area])
			if node is Button and node != picker._preview.catalog_button:
				assert(node.size.y >= 48.0, str(node.name))


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var folder := "user://hire_screen_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var menu: MainMenu = load("res://scenes/main_menu.tscn").instantiate()
	menu._save_store = store
	menu._maps_directory = folder.path_join("maps")
	root.add_child(menu)
	await menu.transition_finished
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	menu._slots._new_card.pressed.emit()
	await _settle()
	assert(menu._adventure_difficulty_picker.visible and not menu._hero_selection.visible)
	assert(not store.slot_occupied(PlaythroughCategory.ADVENTURE, 1))
	assert(menu._adventure_continue.disabled and menu._adventure_difficulty_picker.get_child_count() == menu._adventure_stage_session.adventure_profile.difficulty_settings.level_count)
	await _click(menu._adventure_difficulty_picker._buttons["unfriendly_depths"])
	assert(menu._adventure_difficulty_picker.selected_id == "unfriendly_depths")
	assert(menu._adventure_name.visible)
	for dimensions in [Vector2i(640, 360), Vector2i(600, 900), Vector2i(1280, 800)]:
		root.size = dimensions
		await _settle()
		var area := Rect2(Vector2.ZERO, menu.size).grow(1.0)
		for control in [menu._adventure_name, menu._adventure_difficulty_picker, menu._adventure_continue]:
			assert(area.encloses(control.get_global_rect()), str(control.get_global_rect()))
	menu._adventure_name.text = "   "
	menu._adventure_name.text_changed.emit(menu._adventure_name.text)
	assert(menu._adventure_continue.disabled)
	menu._adventure_name.text = "Орден дырявого щита"
	menu._adventure_name.text_changed.emit(menu._adventure_name.text)
	assert(not menu._adventure_continue.disabled)
	await _click(menu._adventure_continue)
	await _settle()
	assert(store.slot_occupied(PlaythroughCategory.ADVENTURE, 1))
	assert(menu._adventure_stage_session.expedition.difficulty_id == "unfriendly_depths")
	assert(menu._adventure_stage_session.expedition.expedition_name == "Орден дырявого щита")
	assert(store.load_game({}, PlaythroughCategory.ADVENTURE, 1).expedition.expedition_name == "Орден дырявого щита")
	var session := menu._adventure_stage_session
	var picker := menu._hero_selection
	var ids := HeroCatalog.list_ids()
	assert(picker.visible and session != null and session.expedition.stage == ExpeditionState.HIRE)
	assert(picker.selected_party().is_empty() and picker._start_button.disabled)
	assert(picker._hire_budget.text.contains(str(session.gold)))
	assert(picker._catalog.tiles.size() == ids.size())
	for id in ids:
		assert((picker._catalog.tiles[id] as HeroCatalogTile)._hire_price == session.adventure_profile.hire_price(id))
	picker._confirm_party()
	assert(session.expedition.stage == ExpeditionState.HIRE)
	for dimensions in [Vector2i(640, 360), Vector2i(800, 480), Vector2i(1280, 800), Vector2i(600, 900), Vector2i(360, 640), Vector2i(1920, 1080)]:
		root.size = dimensions
		picker._show_catalog()
		await _settle()
		_assert_layout(menu, picker)
		var priced_tile := picker._catalog.tiles[ids[0]] as HeroCatalogTile
		assert(priced_tile.get_global_rect().grow(1.0).encloses(priced_tile._price_row.get_global_rect()))
		assert(priced_tile._price_row.get_child(0).texture == StatIconCatalog.icon("gold"))
		if picker._separate_page:
			var tile := picker._catalog.tiles[ids[0]] as HeroCatalogTile
			assert(picker._catalog.scroll.get_global_rect().grow(2.0).encloses(tile.get_global_rect()), str(tile.get_global_rect()))
		picker._focus_hero(ids[0])
		await _settle()
		_assert_layout(menu, picker)
		if picker._separate_page:
			assert(picker._preview.scroll.size.y >= 120.0)
			assert(not picker._party_row.visible)
	root.size = Vector2i(360, 640)
	picker._show_catalog()
	await _settle()
	var touch_tile := picker._catalog.tiles[ids[0]] as HeroCatalogTile
	await _click(touch_tile, true)
	await _click(touch_tile, true)
	await _wait_flight(picker)
	assert(session.party.size() == 1 and picker._catalog.visible)
	await _click(picker._party_bar._buttons[0], true)
	await _click(picker._party_bar._buttons[0], true)
	await _wait_flight(picker)
	assert(session.party.is_empty() and session.gold == session.adventure_profile.starting_gold and picker._catalog.visible)
	root.size = Vector2i(1280, 800)
	picker._show_catalog()
	await _settle()
	var candidate := picker._catalog.tiles[ids[0]] as HeroCatalogTile
	await _click(candidate)
	assert(picker._focused_id == ids[0] and session.party.is_empty())
	var price := session.adventure_profile.hire_price(ids[0])
	assert(picker.get_node_or_null("%HireButton") == null)
	assert(candidate._price_row.visible and candidate._price_label.text == str(price))
	await _click(candidate)
	await _wait_flight(picker)
	assert(session.party.size() == 1 and session.gold == session.adventure_profile.starting_gold - price)
	assert(picker.selected_party() == [ids[0]] and not picker._start_button.disabled)
	assert(session.hero.equipped_instance_ids.is_empty())
	var cancelled_id := session.hero.instance_id
	await _drag(picker, picker._party_bar.target_rect(0).get_center(), picker._catalog.scroll.get_global_rect().get_center(), false)
	await _wait_flight(picker)
	assert(session.party.is_empty() and session.hero == null and session.gold == session.adventure_profile.starting_gold)
	assert(picker._start_button.disabled)
	await _drag(picker, picker._catalog.tiles[ids[0]].get_global_rect().get_center(), picker._party_bar.target_rect(0).get_center(), false)
	await _wait_flight(picker)
	assert(session.party.size() == 1 and session.hero.instance_id != cancelled_id)
	var instance_id := session.hero.instance_id
	Input.emulate_mouse_from_touch = true
	await _click(picker._catalog.tiles[ids[1]], true)
	await _click(picker._catalog.tiles[ids[1]], true)
	assert(session.party.size() == 1 and session.gold == session.adventure_profile.starting_gold - price)
	session.gold += session.adventure_profile.hire_price(ids[1])
	picker._refresh_selection()
	await _drag(picker, picker._catalog.tiles[ids[1]].get_global_rect().get_center(), picker._party_bar.target_rect(1).get_center(), true)
	await _wait_flight(picker)
	assert(session.party.size() == 2 and picker.selected_party() == [ids[0], ids[1]])
	assert(session.gold == session.adventure_profile.starting_gold - price)
	var member_button := picker._party_bar._buttons[1]
	await _click(member_button, true)
	await _click(member_button, true)
	await _wait_flight(picker)
	assert(session.party.size() == 1 and session.gold == session.adventure_profile.starting_gold - price + session.adventure_profile.hire_price(ids[1]))
	picker._catalog.hero_add_requested.emit(ids[1])
	await _wait_flight(picker)
	assert(session.party.size() == 2 and session.gold == session.adventure_profile.starting_gold - price)
	assert(session.flush_autosave())
	var saved := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(saved != null and saved.gold == session.gold and saved.hero.instance_id == instance_id)
	assert(picker._hire_exit_button.artwork == picker._start_button.artwork)
	await _click(picker._start_button, true)
	assert(picker._hire_confirmation.visible and session.expedition.stage == ExpeditionState.HIRE)
	assert(picker._hire_confirmation.dialog_text == "Подтверждаете состав отряда?")
	picker._hire_confirmation.get_cancel_button().pressed.emit()
	assert(not picker._hire_confirmation.visible and picker.visible and session.expedition.stage == ExpeditionState.HIRE)
	assert(session.gold == saved.gold and picker._can_remove_hero(ids[0]))
	await _settle()
	await _click(picker._hire_exit_button)
	assert(menu._home.visible and menu._adventure_stage_session == null and not picker.visible)
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	menu._slots._choose(menu._slots._entries[0])
	await _settle()
	assert(picker.visible and picker.selected_party() == [ids[0], ids[1]])
	assert(menu._adventure_stage_session.hero.instance_id == instance_id)
	var resumed := menu._adventure_stage_session
	picker._confirm_party()
	assert(picker._hire_confirmation.visible)
	picker._hire_confirmation.get_ok_button().pressed.emit()
	assert(resumed.expedition.stage in [ExpeditionState.OFFERS, ExpeditionState.SELECTION] and not picker.visible)
	var request := resumed.expedition.offer_request()
	assert(not resumed.adventure_back(resumed.expedition.revision, ExpeditionState.HIRE))
	assert(not resumed.adventure_cancel_hire(resumed.expedition.revision, ids[0]))
	assert(resumed.hero.instance_id == instance_id and resumed.gold == saved.gold)
	menu._leave_adventure_stage()
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	menu._slots._choose(menu._slots._entries[0])
	await _settle()
	resumed = menu._adventure_stage_session
	assert(not picker.visible and resumed.expedition.stage in [ExpeditionState.OFFERS, ExpeditionState.SELECTION])
	assert(not resumed.adventure_back(resumed.expedition.revision, ExpeditionState.HIRE))
	var deadline := Time.get_ticks_msec() + 10000
	while resumed.expedition.stage == ExpeditionState.OFFERS and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(resumed.expedition.stage == ExpeditionState.SELECTION)
	assert(resumed.expedition.offers().size() == resumed.adventure_profile.offer_count)
	assert(menu._offer_thread == null and menu._offer_job.is_empty())
	assert(resumed.expedition.offer_request() == request)
	assert(resumed.flush_autosave())
	var with_offers := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(with_offers != null and JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(with_offers.expedition.offers()), "", true, true) == JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(resumed.expedition.offers()), "", true, true))
	assert(SavedMapLibrary.load_all(menu._maps_directory).is_empty())
	menu._leave_adventure_stage()
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.starting_gold = 210
	profile.default_hire_price = 73
	profile.hero_hire_prices[ids[0]] = 42
	profile.unavailable_hero_ids = [ids[2]]
	profile.max_party_size = 2
	var custom := GameSession.create_adventure(profile, 42, "quiet_descent")
	picker.configure_adventure(custom)
	picker.show()
	picker._focus_hero(ids[0])
	assert((picker._catalog.tiles[ids[0]] as HeroCatalogTile)._price_label.text == "42")
	assert(picker._hire_budget.text.contains("210") and picker._party_bar.count.text == "Отряд: 0 / 2")
	assert(not picker._catalog.tiles.has(ids[2]))
	assert((picker._catalog.tiles[ids[1]] as HeroCatalogTile)._hire_price == 73)
	picker.configure_party_rules(HeroPartyRules.new())
	picker.show()
	assert(not picker._hire_budget.visible and not picker._hire_exit_button.visible)
	picker._catalog.hero_add_requested.emit(ids[0])
	assert(picker.selected_party() == [ids[0]])
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await process_frame
	print("Adventure hire screen: resource prices, mouse/touch, saved roster, navigation, responsive layout and campaign reuse OK")
	quit()

extends SceneTree

var _confirmed: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(1000, 650)
	root.size = Vector2i(1000, 650)
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := DungeonMap.create_blank(24, 12)
	assert(source.place_entity("player_spawn", 1, 5, {}, "start"))
	assert(source.place_entity("stairs_down", 22, 5, {}, "exit"))
	assert(source.place_entity("monster", 10, 5, {"monster_id": "skeleton"}, "guard"))
	assert(source.place_entity("chest", 4, 5, {}, "author"))
	assert(source.set_chest_contents("author", ["key", "gold"], 10))
	assert(source.place_entity("chest", 7, 2, {}, "automatic"))
	assert(source.set_chest_contents("automatic", ["gold"], 1))
	source.entities_at(7, 2)[0].properties[DungeonRewardSourceOrigin.KEY] = DungeonRewardSourceOrigin.EDITOR
	editor.call("_set_map", source)
	editor.call("_on_message_saved", Vector2i(2, 2), "Авторская карта")
	editor.call("_on_message_saved", Vector2i(3, 3), "Правка")
	editor.call("_undo_edit")
	source = editor.get("map_data")
	var before := source.to_dict().duplicate(true)
	var undo: Array = editor.get("_undo_stack").duplicate(true)
	var redo: Array = editor.get("_redo_stack").duplicate(true)
	var path: String = editor.call("_current_map_save_path")
	var saved := FileAccess.get_file_as_string(path)
	var files := DirAccess.get_files_at(storage.directory)
	var menu: MenuButton = editor.get("_generator_menu")
	var commands := menu.get_popup()
	var command_id := -1
	for index in range(commands.item_count):
		if commands.get_item_text(index) == "Наполнить объектами":
			assert(not commands.is_item_disabled(index))
			command_id = commands.get_item_id(index)
	assert(command_id >= 0)
	editor.reward_draft_confirmed.connect(_on_confirmed)
	commands.id_pressed.emit(command_id)
	var popup: DungeonRewardPopup = editor.get("_reward_popup")
	assert(popup.visible and popup._confirm.disabled)
	await _wait(popup)
	assert(not popup._confirm.disabled, popup._status.text)
	assert(popup._preview._retained.size() == 2 and popup._preview._replaced.is_empty())
	assert(popup._preview.map_data != source)
	for id in DungeonTreasureCatalog.list_ids():
		popup._profiles[id].pressed.emit()
		await _wait(popup)
		assert(not popup._confirm.disabled and popup._parameters.to_dict() == DungeonTreasureParameters.prepare(id).parameters.to_dict(), str([id, popup._status.text, popup._parameters.to_dict()]))
	popup._mode.select(1)
	popup._mode.item_selected.emit(1)
	await _wait(popup)
	assert(popup._draft.replace_ids == ["automatic"])
	assert(popup._preview._replaced.has(Vector2i(7, 2)))
	assert(popup._preview._retained.has(Vector2i(4, 5)))
	popup._advanced_toggle.set_pressed_no_signal(true)
	popup._advanced_toggle.pressed.emit()
	assert(popup._advanced.visible)
	popup._seed.text = "invalid"
	popup._seed.text_changed.emit("invalid")
	assert(popup._confirm.disabled and popup._draft.is_empty())
	popup._request_generation()
	assert(popup._confirm.disabled and popup._status.visible)
	popup._seed.text = "-9223372036854775808"
	popup._settings_form._fields["source_density"].get_line_edit().text = "0.2"
	popup._settings_form._fields["budget_multiplier"].get_line_edit().text = "4"
	popup._settings_form._fields["max_sources"].get_line_edit().text = "8"
	for id in popup._settings_form._sources:
		popup._settings_form._sources[id].button_pressed = id == "chest"
	for id in popup._settings_form._categories:
		popup._settings_form._categories[id].get_line_edit().text = "1" if id == "consumable" else "0"
	popup._request_generation()
	await _wait(popup)
	assert(not popup._confirm.disabled and not popup._draft.placements.is_empty(), popup._status.text)
	for placement in popup._draft.placements:
		assert(placement.source_id == "chest")
		for reward in placement.rewards:
			assert(ItemCatalog.get_item(reward.item_id).category == ItemDefinition.Category.CONSUMABLE)
	var fixed := popup._draft.duplicate(true)
	assert(fixed.seed == -9223372036854775807 - 1 and fixed.source_ids == ["chest"])
	popup._repeat_seed()
	await _wait(popup)
	assert(fixed == popup._draft)
	DungeonPopulationSettingsForm.select_distribution(popup._distribution, "uniform")
	popup._distribution.item_selected.emit(popup._distribution.selected)
	await _wait(popup)
	assert(popup._draft.distribution_id == "uniform" and popup._draft != fixed)
	DungeonPopulationSettingsForm.select_distribution(popup._difficulty, "inferno")
	popup._difficulty.item_selected.emit(popup._difficulty.selected)
	await _wait(popup)
	assert(popup._draft.population_profile_id == "inferno")
	popup._another_variant()
	await _wait(popup)
	assert(popup._draft.seed != fixed.seed)
	var current := popup._draft.duplicate(true)
	for dimensions in [Vector2i(1024, 600), Vector2i(768, 1024), Vector2i(640, 360), Vector2i(480, 320), Vector2i(360, 640)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		for i in range(5):
			await process_frame
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1)
		assert(bounds.encloses(Rect2(Vector2(popup.position), Vector2(popup.size))), str([dimensions, popup.position, popup.size]))
		var local := Rect2(Vector2.ZERO, Vector2(popup.size)).grow(1)
		for button: Button in popup._actions.get_children():
			assert(local.encloses(button.get_global_rect()), str([dimensions, button.text, button.get_global_rect()]))
		assert(popup._preview.size.x >= 80 and popup._preview.size.y >= 60, str([dimensions, popup._preview.size]))
		assert(popup._draft == current)
		print("Reward layout: ", dimensions, " preview ", popup._preview.size)
	if not current.placements.is_empty():
		var cell: Vector2i = current.placements[0].cell
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = popup._preview.size * 0.5
		mouse.pressed = true
		popup._preview._gui_input(mouse)
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(30, 20)
		motion.position = mouse.position + motion.relative
		var offset := popup._preview.camera_offset
		popup._preview._gui_input(motion)
		mouse.position = motion.position
		mouse.pressed = false
		popup._preview._gui_input(mouse)
		assert(popup._preview.visible and popup._preview.camera_offset.is_equal_approx(offset + motion.relative))
		popup._fit_preview()
		mouse.position = popup._preview.camera_offset + (Vector2(cell) + Vector2.ONE * 0.5) * DungeonCanvas.TILE_SIZE * popup._preview.zoom
		mouse.pressed = true
		popup._preview._gui_input(mouse)
		mouse.pressed = false
		popup._preview._gui_input(mouse)
		assert(popup._detail_panel.visible and popup._detail_text.text == DungeonRewardPreview.describe_reward(current.placements[0]))
		popup._show_map()
		var touch := InputEventScreenTouch.new()
		touch.position = popup._preview.camera_offset + (Vector2(cell) + Vector2.ONE * 0.5) * DungeonCanvas.TILE_SIZE * popup._preview.zoom
		touch.pressed = true
		popup._preview._gui_input(touch)
		touch.pressed = false
		popup._preview._gui_input(touch)
		assert(popup._detail_panel.visible and not popup._preview.visible)
		assert(popup._detail_text.text == DungeonRewardPreview.describe_reward(current.placements[0]))
		popup._show_map()
	assert(source.to_dict() == before and editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(FileAccess.get_file_as_string(path) == saved and DirAccess.get_files_at(storage.directory) == files)
	var expected := popup._preview.map_data.to_dict().duplicate(true)
	popup._confirm.pressed.emit()
	assert(_confirmed.size() == 1 and _confirmed[0] == current)
	popup._confirm.pressed.emit()
	assert(_confirmed.size() == 1)
	assert(source.to_dict() == expected and editor.get("_undo_stack").size() == undo.size() + 1 and editor.get("_redo_stack").is_empty())
	await process_frame
	commands.id_pressed.emit(command_id)
	assert(popup.visible)
	popup._profiles["dragon_hoard"].pressed.emit()
	popup._profiles["crumbs"].pressed.emit()
	await _wait(popup)
	assert(popup.visible and popup._parameters != null and popup._parameters.to_dict().profile_id == "crumbs", str([popup.visible, popup._status.text, popup._profile_id]))
	for id in popup._settings_form._sources:
		popup._settings_form._sources[id].button_pressed = false
	popup._request_generation()
	assert(popup._confirm.disabled and popup._draft.is_empty() and popup._status.visible)
	popup._profiles["stashes"].pressed.emit()
	popup.hide()
	await _wait(popup)
	assert(popup._draft.is_empty() and popup._confirm.disabled and popup._preview.map_data == null)
	assert(_confirmed.size() == 1)
	commands.id_pressed.emit(command_id)
	await _wait(popup)
	source.display_name = "Изменённая карта"
	popup._confirm.pressed.emit()
	assert(_confirmed.size() == 1 and popup._confirm.disabled and popup._status.visible)
	popup.hide()
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon reward popup: OK")
	quit()


func _on_confirmed(state: Dictionary, parameters: DungeonTreasureParameters, draft: Dictionary, replace_editor: bool) -> void:
	assert(DungeonRewardService.validate_draft(DungeonMap.from_dict(state), parameters, draft, replace_editor, draft.population_profile_id, draft.distribution_id, null, DungeonHeroForecast.PROFILE, [], [], null, {}, draft.source_ids).ok)
	_confirmed.append(draft)


func _wait(popup: DungeonRewardPopup) -> void:
	var deadline := Time.get_ticks_msec() + 60000
	while popup._thread != null or not popup._pending.is_empty():
		assert(Time.get_ticks_msec() < deadline, "Reward calculation timed out")
		await create_timer(0.01).timeout
	await process_frame
	await process_frame

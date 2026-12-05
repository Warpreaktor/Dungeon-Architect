extends SceneTree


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
	var source := _map()
	editor.call("_set_map", source)
	editor.call("_on_message_saved", Vector2i(2, 5), "Авторская карта")
	editor.call("_on_message_saved", Vector2i(3, 5), "Правка")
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
	for index in commands.item_count:
		if commands.get_item_text(index) == "Расставить ловушки":
			assert(not commands.is_item_disabled(index))
			command_id = commands.get_item_id(index)
	assert(command_id >= 0)
	commands.id_pressed.emit(command_id)
	var popup: DungeonTrapPopup = editor.get("_trap_generation_popup")
	assert(popup.visible and popup._profiles.size() == 4 and popup._confirm.disabled)
	await _wait(popup)
	assert(not popup._draft.is_empty() and not popup._confirm.disabled, popup._status.text)
	assert(popup._draft.parameters == DungeonTrapParameters.prepare().parameters.to_dict())
	assert(popup._preview._retained.size() == 4 and popup._preview._replaced.is_empty())
	popup._advanced_toggle.set_pressed_no_signal(true)
	popup._advanced_toggle.pressed.emit()
	assert(popup._advanced.visible)
	popup._select_profile("sapper_nightmare")
	popup._seed.text = "invalid"
	popup._seed.text_changed.emit("invalid")
	popup._request_generation()
	assert(popup._draft.is_empty() and popup._status.visible and popup._confirm.disabled)
	popup._seed.text = "-41"
	popup._settings_form._fields["density"].get_line_edit().text = "0.3"
	popup._settings_form._fields["max_traps"].get_line_edit().text = "12"
	popup._settings_form._fields["entrance_protection_distance"].get_line_edit().text = "2"
	popup._settings_form._fields["trap_min_distance"].get_line_edit().text = "3"
	popup._settings_form._fields["danger_budget_multiplier"].get_line_edit().text = "10"
	popup._mode.select(1)
	popup._request_generation()
	await _wait(popup)
	assert(not popup._draft.is_empty() and not popup._confirm.disabled, popup._status.text)
	assert(popup._draft.replace_editor and popup._draft.replace_floor_ids == ["auto_trap"] and popup._draft.replace_door_ids == ["door_38"])
	assert(popup._preview._retained.size() == 2 and popup._preview._replaced.size() == 2)
	assert(popup._draft.placed_count > 0)
	assert(is_equal_approx(popup._draft.parameters.settings.density, 0.3) and popup._draft.parameters.settings.max_traps == 12)
	var fixed := popup._draft.duplicate(true)
	var preview := popup._preview.map_data
	assert(preview.has_entity_id("author_trap") and preview.has_entity_id("door_38") and not preview.has_entity_id("auto_trap"))
	for placement in fixed.floor_traps:
		assert(preview.has_entity_id(placement.id))
	for placement in fixed.door_traps:
		assert(DungeonMap.door_trap_id(preview.entities_at(placement.cell.x, placement.cell.y).filter(func(e: Dictionary) -> bool: return e.id == placement.door_id)[0]) == placement.trap_id)
	popup._repeat_seed()
	await _wait(popup)
	assert(popup._draft == fixed)
	DungeonPopulationSettingsForm.select_distribution(popup._settings_form._distribution, "uniform")
	popup._settings_form._distribution.item_selected.emit(popup._settings_form._distribution.selected)
	assert(popup._draft.is_empty() and popup._preview._added.is_empty() and popup._confirm.disabled)
	for id in popup._settings_form._trap_weights:
		popup._settings_form._trap_weights[id].check.button_pressed = id == "door_crossbow"
	for id in popup._settings_form._pattern_weights:
		popup._settings_form._pattern_weights[id].check.button_pressed = id == "door"
	popup._settings_form._fields["door_guard_probability"].get_line_edit().text = "1.0"
	popup._settings_form._fields["density"].get_line_edit().text = "1.0"
	popup._seed.text = "77"
	popup._request_generation()
	await _wait(popup)
	assert(not popup._draft.is_empty() and popup._draft.floor_traps.is_empty(), popup._status.text)
	assert(popup._draft.door_traps.size() > 0, str(popup._draft))
	assert(popup._draft.parameters.settings.distribution_id == "uniform")
	for placement in popup._draft.door_traps:
		assert(placement.trap_id == "door_crossbow" and placement.pattern_id == "door")
	popup._another_variant()
	await _wait(popup)
	assert(popup._draft.seed != 77)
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
	_test_navigation(popup._preview)
	_test_overlapping_traps(popup._preview)
	popup._preview.show_traps(source, current)
	assert(source.to_dict() == before and editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(FileAccess.get_file_as_string(path) == saved and DirAccess.get_files_at(storage.directory) == files)
	popup._another_variant()
	popup.hide()
	await _wait(popup)
	assert(popup._draft.is_empty() and popup._preview.map_data == null)
	assert(source.to_dict() == before and editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	commands.id_pressed.emit(command_id)
	await _wait(popup)
	assert(not popup._draft.is_empty())
	source.display_name = "Изменённая карта"
	assert(not popup._check_source())
	assert(popup._draft.is_empty() and popup._preview.map_data == null and popup._another.disabled and popup._confirm.disabled)
	popup.hide()
	await process_frame
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon trap popup: OK")
	quit()


func _map() -> DungeonMap:
	var map := DungeonMap.create_blank(64, 18)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 63):
		map.set_terrain(x, 5, "floor")
	for x in [9, 21, 33, 45, 57]:
		for y in range(6, 14):
			map.set_terrain(x, y, "floor")
		map.set_terrain(x + 1, 13, "floor")
		assert(map.place_entity("chest", x + 1, 13, {}, "reward_%d" % x))
	for x in [14, 26, 38, 50, 60]:
		assert(map.place_entity("door", x, 5, {"lock_id": LockCatalog.UNLOCKED}, "door_%d" % x))
	assert(map.place_entity("player_spawn", 1, 5))
	assert(map.place_entity("stairs_down", 62, 5))
	assert(map.place_entity("trap", 17, 5, {"trap_id": "spikes"}, "author_trap"))
	assert(map.attach_door_trap("door_26", "door_crossbow"))
	assert(map.place_generated_floor_trap("spikes", Vector2i(29, 5), "auto_trap"))
	assert(map.attach_door_trap("door_38", "door_crossbow", DungeonTrapOrigin.EDITOR))
	return map


func _wait(popup: DungeonTrapPopup) -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while popup._thread != null or not popup._pending.is_empty():
		assert(Time.get_ticks_msec() < deadline, "Trap generation timed out")
		await process_frame
	await process_frame


func _test_navigation(preview: DungeonTrapPreview) -> void:
	var offset := preview.camera_offset
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = preview.size * 0.5
	mouse.pressed = true
	preview._gui_input(mouse)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(30, 20)
	motion.position = mouse.position + motion.relative
	preview._gui_input(motion)
	mouse.position = motion.position
	mouse.pressed = false
	preview._gui_input(mouse)
	assert(preview.camera_offset.is_equal_approx(offset + motion.relative))
	offset = preview.camera_offset
	var touch := InputEventScreenTouch.new()
	touch.position = preview.size * 0.5
	touch.pressed = true
	preview._gui_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(10, 15)
	drag.relative = drag.position - touch.position
	preview._gui_input(drag)
	touch.position = drag.position
	touch.pressed = false
	preview._gui_input(touch)
	assert(not preview.camera_offset.is_equal_approx(offset))


func _test_overlapping_traps(preview: DungeonTrapPreview) -> void:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("door", 3, 3, {"lock_id": LockCatalog.UNLOCKED}, "door"))
	assert(map.attach_door_trap("door", "door_crossbow"))
	assert(map.place_entity("trap", 3, 3, {"trap_id": "spikes"}, "floor_trap"))
	assert(preview.show_traps(map))
	assert(preview._retained.size() == 2)
	assert(preview._retained.door.door_id == "door" and preview._retained.floor_trap.door_id.is_empty())

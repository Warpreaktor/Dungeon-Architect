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
	var source := DungeonMap.create_blank(35, 35)
	assert(source.place_entity("player_spawn", 1, 1, {}, "spawn"))
	assert(source.place_entity("monster", 10, 10, {"monster_id": "skeleton"}, "author"))
	assert(source.place_population_monster(["skeleton", "skeleton"], Vector2i(15, 15), "automatic"))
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
	var index := -1
	for i in range(commands.item_count):
		if commands.get_item_text(i) == "Заселить монстрами":
			index = commands.get_item_id(i)
	assert(index >= 0)
	editor.population_draft_confirmed.connect(_on_confirmed)
	commands.id_pressed.emit(index)
	var popup: DungeonPopulationPopup = editor.get("_population_popup")
	assert(popup.visible and popup._confirm.disabled)
	await _wait(popup)
	assert(not popup._confirm.disabled and popup._draft["retained_count"] == 3)
	assert(popup._preview._retained.size() == 2 and popup._preview._replaced.is_empty())
	assert(popup._preview.map_data != source)
	for id in DungeonPopulationCatalog.list_ids():
		popup._profiles[id].pressed.emit()
		await _wait(popup)
		assert(popup._parameters.to_dict()["profile_id"] == id and not popup._confirm.disabled)
		assert(popup._parameters.to_dict()["settings"] == DungeonPopulationParameters.prepare(id)["parameters"].to_dict()["settings"], str([popup._parameters.to_dict(), DungeonPopulationParameters.prepare(id)["parameters"].to_dict()]))
	popup._mode.select(1)
	popup._mode.item_selected.emit(1)
	await _wait(popup)
	assert(popup._draft["retained_count"] == 1 and popup._draft["replace_ids"] == ["automatic"])
	assert(popup._preview._replaced.has(Vector2i(15, 15)))
	assert(popup._preview._retained.has(Vector2i(10, 10)))
	popup._advanced_toggle.set_pressed_no_signal(true)
	popup._advanced_toggle.pressed.emit()
	assert(popup._advanced.visible)
	popup._seed.text = "invalid"
	popup._seed.text_changed.emit("invalid")
	assert(popup._confirm.disabled and popup._draft.is_empty())
	popup._request_generation()
	assert(popup._confirm.disabled and popup._status.visible)
	popup._seed.text = "42"
	popup._request_generation()
	await _wait(popup)
	var uniform := popup._draft.duplicate(true)
	DungeonPopulationSettingsForm.select_distribution(popup._distribution, "progressive")
	popup._distribution.item_selected.emit(popup._distribution.selected)
	assert(popup._confirm.disabled and popup._draft.is_empty())
	await _wait(popup)
	assert(popup._parameters.to_dict()["settings"]["distribution_id"] == "progressive")
	assert(popup._draft != uniform)
	var fixed := popup._draft.duplicate(true)
	popup._repeat_seed()
	await _wait(popup)
	assert(fixed == popup._draft)
	popup._another_variant()
	await _wait(popup)
	assert(popup._draft["seed"] != 42)
	for id in popup._settings_form._species:
		popup._settings_form._species[id]["enabled"].button_pressed = id == "skeleton"
	popup._settings_form._species["skeleton"]["limit"].get_line_edit().text = "4"
	popup._seed.text = "42"
	popup._request_generation()
	await _wait(popup)
	assert(popup._draft["placed_count"] <= 3)
	for encounter: Dictionary in popup._draft["encounters"]:
		for member in encounter["party"]:
			assert(member == "skeleton")
	var current := popup._draft.duplicate(true)
	for dimensions in [Vector2i(1024, 600), Vector2i(768, 1024), Vector2i(640, 360), Vector2i(480, 320), Vector2i(360, 640)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		await process_frame
		await process_frame
		await process_frame
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1)
		assert(bounds.encloses(Rect2(Vector2(popup.position), Vector2(popup.size))), str([dimensions, popup.position, popup.size]))
		var local := Rect2(Vector2.ZERO, Vector2(popup.size)).grow(1)
		for button: Button in popup._actions.get_children():
			assert(local.encloses(button.get_global_rect()), str([dimensions, button.text, button.get_global_rect()]))
		assert(popup._preview.size.x >= 80 and popup._preview.size.y >= 60, str([dimensions, popup._preview.size]))
		assert(popup._draft == current)
		print("Population layout: ", dimensions, " preview ", popup._preview.size)
	popup._advanced_toggle.set_pressed_no_signal(false)
	popup._advanced_toggle.pressed.emit()
	await process_frame
	_test_preview_input(popup._preview)
	assert(editor.get("map_data") == source and source.to_dict() == before)
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(FileAccess.get_file_as_string(path) == saved and DirAccess.get_files_at(storage.directory) == files)
	popup._confirm.pressed.emit()
	assert(_confirmed.size() == 1 and _confirmed[0]["draft"] == current)
	popup._confirm.pressed.emit()
	assert(_confirmed.size() == 1)
	await process_frame
	assert(editor.get("map_data") == source and source.to_dict() != before)
	assert(editor.get("_undo_stack").size() == undo.size() + 1 and editor.get("_redo_stack").is_empty())
	editor.call("_undo_edit")
	assert(source.to_dict() == before and editor.get("_undo_stack") == undo)
	assert(FileAccess.get_file_as_string(path) == saved and DirAccess.get_files_at(storage.directory) == files)
	commands.id_pressed.emit(index)
	assert(popup.visible)
	popup._profiles["inferno"].pressed.emit()
	popup._profiles["rustles"].pressed.emit()
	await _wait(popup)
	assert(popup._parameters.to_dict()["profile_id"] == "rustles")
	popup._another_variant()
	popup.hide()
	await _wait(popup)
	assert(popup._draft.is_empty() and popup._confirm.disabled and popup._preview.map_data == null)
	assert(_confirmed.size() == 1)
	assert(source.to_dict() == before)
	commands.id_pressed.emit(index)
	await _wait(popup)
	source.display_name = "Изменённая карта"
	popup._confirm.pressed.emit()
	assert(_confirmed.size() == 1 and popup._confirm.disabled and popup._status.visible)
	popup.hide()
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon population popup: OK")
	quit()


func _test_preview_input(canvas: DungeonPopulationPreview) -> void:
	var before := canvas.map_data.to_dict().duplicate(true)
	var mouse := InputEventMouseButton.new()
	mouse.position = canvas.size * 0.5
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	canvas._gui_input(mouse)
	var motion := InputEventMouseMotion.new()
	motion.position = mouse.position + Vector2(20, 12)
	motion.relative = Vector2(20, 12)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	var offset := canvas.camera_offset
	canvas._gui_input(motion)
	assert(canvas.camera_offset.is_equal_approx(offset + motion.relative))
	mouse.pressed = false
	canvas._gui_input(mouse)
	var touch := InputEventScreenTouch.new()
	touch.position = canvas.size * 0.5
	touch.pressed = true
	canvas._gui_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(10, 10)
	drag.relative = Vector2(10, 10)
	offset = canvas.camera_offset
	canvas._gui_input(drag)
	assert(canvas.camera_offset.is_equal_approx(offset + drag.relative))
	touch.pressed = false
	canvas._gui_input(touch)
	assert(canvas.map_data.to_dict() == before and not canvas.has_edit_stroke())


func _on_confirmed(state: Dictionary, parameters: DungeonPopulationParameters, draft: Dictionary, replace_editor: bool) -> void:
	assert(DungeonPopulationService.validate_draft(DungeonMap.from_dict(state), parameters, draft, replace_editor)["ok"])
	_confirmed.append({"draft": draft})


func _wait(popup: DungeonPopulationPopup) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while popup._thread != null or not popup._pending.is_empty():
		assert(Time.get_ticks_msec() < deadline, "Population calculation timed out")
		await create_timer(0.01).timeout
	await process_frame
	await process_frame

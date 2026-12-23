extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(1024, 768)
	root.size = Vector2i(1024, 768)
	var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", "42", true)
	var cancellation := DungeonGenerationService.Cancellation.new()
	cancellation.cancel()
	var cancelled := DungeonGenerationService.generate(prepared["parameters"], cancellation)
	assert(not cancelled["ok"] and cancelled["error"] == "cancelled")
	assert(cancelled["attempts"] == 0 and not cancelled.has("draft"))
	var original := DungeonGenerationService.generate(prepared["parameters"])
	var uncancelled := DungeonGenerationService.generate(prepared["parameters"], DungeonGenerationService.Cancellation.new())
	assert(original["ok"] and uncancelled["ok"])
	assert(original["draft"].map_data.to_dict() == uncancelled["draft"].map_data.to_dict())

	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := DungeonMap.create_blank(16, 16)
	assert(source.place_entity("player_spawn", 1, 1))
	editor._set_map(source)
	editor._on_message_saved(Vector2i(2, 2), "Авторская карта")
	editor._on_message_saved(Vector2i(3, 3), "Правка")
	editor._undo_edit()
	var source_path: String = editor._current_map_save_path()
	var source_bytes := FileAccess.get_file_as_bytes(source_path)
	var source_state := source.to_dict().duplicate(true)
	var undo: Array = editor._undo_stack.duplicate(true)
	var redo: Array = editor._redo_stack.duplicate(true)
	var files := DirAccess.get_files_at(storage.directory)
	editor._request_generation()
	var popup: DungeonGenerationPopup = editor._generation_popup
	await _wait_for_result(popup)
	assert(popup._draft != null)

	popup._advanced_toggle.button_pressed = true
	popup._advanced_toggle.pressed.emit()
	popup._width.value = DungeonMap.MAX_SIZE
	popup._height.value = DungeonMap.MAX_SIZE
	popup._dense.button_pressed = true
	popup._seed.text = "42"
	popup._repeat_seed.pressed.emit()
	assert(popup._thread != null and popup._create.disabled)
	var obsolete := popup._cancellation
	var running_id := popup._running_id
	for index in range(24):
		popup._profile_cards[popup._profile_cards.keys()[index % popup._profile_cards.size()]].pressed.emit()
		popup._size_cards[["small", "medium", "large"][index % 3]].pressed.emit()
		popup._generate.pressed.emit()
		popup._create.pressed.emit()
		assert(popup._draft == null and popup._create.disabled)
	assert(obsolete.is_cancelled() and popup._running_id == running_id and popup._pending != null)
	popup._profile_cards["interweaving"].pressed.emit()
	popup._width.value = 12
	popup._height.value = 256
	popup._seed.text = "9223372036854775807"
	popup._dense.button_pressed = true
	popup._repeat_seed.pressed.emit()
	var expected := popup._pending.to_dict()
	await _wait_for_result(popup, expected)
	assert(popup._draft != null and popup._draft.parameters.to_dict() == expected)
	assert(popup._preview.map_data == popup._draft.map_data and not popup._create.disabled)
	var exact := popup._draft.map_data.to_dict().duplicate(true)
	popup._repeat_seed.pressed.emit()
	await _wait_for_result(popup, expected)
	assert(popup._draft.map_data.to_dict() == exact)

	for index in range(5):
		popup._width.value = 256
		popup._height.value = 256
		popup._repeat_seed.pressed.emit()
		var previous := popup._cancellation
		popup.hide()
		assert(previous.is_cancelled() and popup._draft == null and popup._preview.map_data == null)
		popup.open()
		assert(popup._create.disabled)
		await process_frame
		await process_frame
		assert(popup.visible and not popup._reopen_pending)
		var reopened := popup._last_requested_seed
		await _wait_for_result(popup)
		assert(popup._draft != null and popup._draft.parameters.to_dict()["seed"] == reopened)
		assert(popup._draft.parameters.to_dict()["profile_id"] == DungeonGenerationCatalog.DEFAULT_PROFILE_ID)
		assert(Vector2i(popup._draft.map_data.width, popup._draft.map_data.height) == DungeonGenerationCatalog.definition(DungeonGenerationCatalog.DEFAULT_PROFILE_ID).default_size)
		assert(not popup._advanced.visible and not popup._dense.button_pressed)

	await _tap(popup, popup._profile_cards["burrows"])
	await _wait_for_result(popup)
	assert(popup._draft.parameters.to_dict()["profile_id"] == "burrows")
	await _tap(popup, popup._size_cards["small"])
	await _wait_for_result(popup)
	assert(popup._draft.parameters.to_dict()["width"] == DungeonGenerationCatalog.definition("burrows").size_presets()["small"].x)
	var previous_seed := popup._actual_seed.text
	await _tap(popup, popup._generate)
	await _wait_for_result(popup)
	assert(popup._actual_seed.text != previous_seed)
	var final_draft := popup._draft
	var final_state := final_draft.map_data.to_dict().duplicate(true)
	assert(editor.map_data == source and source.to_dict() == source_state)
	assert(editor._undo_stack == undo and editor._redo_stack == redo)
	assert(editor._current_map_save_path() == source_path and FileAccess.get_file_as_bytes(source_path) == source_bytes)
	assert(DirAccess.get_files_at(storage.directory) == files)
	var blocked: String = storage.directory + "_blocked"
	var blocker := FileAccess.open(blocked, FileAccess.WRITE)
	assert(blocker != null)
	blocker.store_string("blocked")
	blocker.close()
	editor._editor_maps_directory = blocked
	await _tap(popup, popup._create)
	assert(popup.visible and popup._draft == final_draft and not popup._create.disabled)
	assert(not popup._status.text.is_empty() and editor.map_data == source)
	assert(FileAccess.get_file_as_bytes(source_path) == source_bytes)
	assert(DirAccess.remove_absolute(blocked) == OK)
	editor._editor_maps_directory = storage.directory
	await _tap(popup, popup._create)
	popup._create.pressed.emit()
	assert(not popup.visible and editor.map_data != source)
	assert(editor.map_data.terrain == final_draft.map_data.terrain and editor.map_data.entities == final_draft.map_data.entities)
	assert(editor.map_data.metadata[DungeonGenerationParameters.METADATA_KEY] == final_draft.parameters.to_dict())
	assert(final_draft.map_data.to_dict() == final_state)
	assert(editor._read_map(editor._current_map_save_path()).to_dict() == editor.map_data.to_dict())
	assert(DirAccess.get_files_at(storage.directory).size() == files.size() + 1)
	assert(FileAccess.get_file_as_bytes(source_path) == source_bytes)

	editor._request_generation()
	while popup._reopen_pending:
		await process_frame
	assert(popup._thread != null)
	var closing_thread := popup._thread
	editor.queue_free()
	await process_frame
	await process_frame
	assert(not is_instance_valid(popup) and not closing_thread.is_started())
	storage.cleanup()
	print("Dungeon generation async UX: OK")
	quit()


func _wait_for_result(popup: DungeonGenerationPopup, expected: Dictionary = {}) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while popup._thread != null or popup._pending != null:
		assert(Time.get_ticks_msec() < deadline, "Generation timed out")
		if popup._draft != null and not expected.is_empty():
			assert(popup._draft.parameters.to_dict() == expected)
		await process_frame
	await process_frame
	await process_frame


func _tap(popup: DungeonGenerationPopup, button: Button) -> void:
	if popup._fields.is_ancestor_of(button):
		popup._fields_scroll.ensure_control_visible(button)
	await process_frame
	var touch := InputEventScreenTouch.new()
	touch.position = Vector2(popup.position) + button.get_global_rect().get_center()
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	touch.pressed = false
	Input.parse_input_event(touch)
	await process_frame

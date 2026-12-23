extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(800, 520)
	root.size = Vector2i(800, 520)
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
	var old_config := FileAccess.get_file_as_bytes("user://editor_state.cfg")
	editor._request_generation()
	var popup: DungeonGenerationPopup = editor._generation_popup
	await _generate(popup)
	var draft := popup._draft
	var draft_state := draft.map_data.to_dict().duplicate(true)
	assert(not popup._create.disabled)
	draft.map_data.terrain[0][0] = "floor"
	popup._create.pressed.emit()
	assert(popup.visible and popup._draft == draft and editor.map_data == source)
	assert(DirAccess.get_files_at(storage.directory) == files)
	assert(FileAccess.get_file_as_bytes(source_path) == source_bytes)
	assert(editor._undo_stack == undo and editor._redo_stack == redo)
	draft.map_data.terrain[0][0] = "wall"
	assert(draft.map_data.to_dict() == draft_state)
	var blocked_directory: String = storage.directory + "_blocked"
	var blocking_file := FileAccess.open(blocked_directory, FileAccess.WRITE)
	assert(blocking_file != null)
	blocking_file.store_string("Не папка")
	blocking_file.close()
	editor._editor_maps_directory = blocked_directory
	popup._create.pressed.emit()
	assert(popup.visible and popup._draft == draft and not popup._create.disabled)
	assert(popup._status.text != "Лабиринт готов" and not popup._status.text.is_empty())
	assert(FileAccess.get_file_as_string(blocked_directory) == "Не папка")
	assert(DirAccess.remove_absolute(blocked_directory) == OK)
	editor._editor_maps_directory = storage.directory
	assert(editor.map_data == source and source.to_dict() == source_state)
	assert(editor._undo_stack == undo and editor._redo_stack == redo)
	assert(editor._current_map_save_path() == source_path and FileAccess.get_file_as_bytes(source_path) == source_bytes)
	assert(DirAccess.get_files_at(storage.directory) == files)
	assert(FileAccess.get_file_as_bytes("user://editor_state.cfg") == old_config)
	assert(draft.map_data.to_dict() == draft_state)
	# A pending name edit belongs to the old map, even when creation switches the editor.
	editor._on_name_changed("Авторское имя")
	var timer: Timer = editor._name_autosave_timer
	assert(not timer.is_stopped())
	popup._preview.zoom_at(popup._preview.size / 2, 2.0)
	popup._preview.camera_offset += Vector2(30, 40)
	popup._create.pressed.emit()
	popup._create.pressed.emit()
	await process_frame
	var first: DungeonMap = editor.map_data
	assert(first != source and first != draft.map_data and not popup.visible)
	assert(draft.map_data.to_dict() == draft_state and draft.map_data.map_id.is_empty())
	assert(first.map_id != source.map_id and not first.map_id.is_empty())
	assert(first.terrain == draft.map_data.terrain and first.entities == draft.map_data.entities)
	assert(not first.display_name.is_empty())
	assert(editor._undo_stack.is_empty() and editor._redo_stack.is_empty() and not editor.is_dirty)
	assert(timer.is_stopped() and editor._official_source_path.is_empty())
	var first_path: String = editor._current_map_save_path()
	assert(first_path != source_path and FileAccess.file_exists(first_path))
	assert(JSON.parse_string(FileAccess.get_file_as_string(source_path))["name"] == "Авторское имя")
	var author_bytes := FileAccess.get_file_as_bytes(source_path)
	var first_bytes := FileAccess.get_file_as_bytes(first_path)
	assert(editor._read_map(first_path).to_dict() == first.to_dict())
	assert(DirAccess.get_files_at(storage.directory).size() == files.size() + 1)
	assert(DirAccess.get_directories_at(storage.directory).is_empty())
	var config := ConfigFile.new()
	assert(config.load("user://editor_state.cfg") == OK)
	assert(config.get_value("editor", "last_map_id") == first.map_id)
	await create_timer(timer.wait_time + 0.1).timeout
	assert(FileAccess.get_file_as_bytes(first_path) == first_bytes and FileAccess.get_file_as_bytes(source_path) == author_bytes)
	# Existing paths and IDs (including an alias filename) are not overwritten.
	var collision := DungeonMap.from_dict(first.to_dict())
	collision.display_name = "Конфликт"
	assert(not editor._write_map_data(collision, first_path, true))
	var alias_path: String = storage.directory.path_join("alias.json")
	assert(not editor._write_map_data(collision, alias_path, true))
	var alias := DungeonMap.create_blank(8, 8)
	alias.map_id = "map_alias"
	alias.display_name = first.display_name
	assert(editor._write_map_data(alias, alias_path, true))
	assert(editor._read_map(alias_path).display_name == first.display_name)
	var alias_bytes := FileAccess.get_file_as_bytes(alias_path)
	assert(not editor._write_map_data(alias, storage.directory.path_join(alias.map_id + ".json"), true))
	assert(FileAccess.get_file_as_bytes(alias_path) == alias_bytes)
	collision.map_id = "map_distinct"
	assert(not editor._write_map_data(collision, first_path, true))
	assert(FileAccess.get_file_as_bytes(first_path) == first_bytes)
	var late_temp: String = storage.directory.path_join("late.tmp")
	assert(not editor._write_map_file(collision, first_path, late_temp, true))
	assert(not FileAccess.file_exists(late_temp) and FileAccess.get_file_as_bytes(first_path) == first_bytes)
	var occupied: String = storage.directory.path_join(collision.map_id + ".json")
	assert(DirAccess.make_dir_absolute(occupied + ".creating") == OK)
	assert(not editor._write_map_data(collision, occupied, true))
	assert(DirAccess.remove_absolute(occupied + ".creating") == OK)
	assert(DirAccess.make_dir_absolute(occupied + ".tmp") == OK)
	assert(not editor._write_map_data(collision, occupied, true))
	assert(DirAccess.remove_absolute(occupied + ".tmp") == OK)
	assert(not FileAccess.file_exists(occupied))
	# Two generated maps with the same displayed title must be independent.
	editor._request_generation()
	await _generate(popup)
	assert(popup._draft.map_data.to_dict() == draft_state)
	popup._create.pressed.emit()
	await process_frame
	var second: DungeonMap = editor.map_data
	var second_path: String = editor._current_map_save_path()
	assert(second.map_id != first.map_id and second.map_id != source.map_id and second_path != first_path)
	editor._on_name_changed(first.display_name)
	editor._flush_pending_map_edits()
	assert(editor._read_map(second_path).display_name == editor._read_map(first_path).display_name)
	assert(FileAccess.get_file_as_bytes(first_path) == first_bytes)
	# Edits and history now belong to the newly generated map.
	var cell := second.find_entity_position("player_spawn")
	editor._on_message_saved(cell, "Новая правка")
	assert(editor._undo_stack.size() == 1)
	assert(editor._read_map(second_path).message_at(cell.x, cell.y).get("properties", {}).get("text") == "Новая правка")
	editor._undo_edit()
	assert(editor._read_map(second_path).message_at(cell.x, cell.y).is_empty())
	editor._redo_edit()
	assert(not editor._read_map(second_path).message_at(cell.x, cell.y).is_empty())
	assert(FileAccess.get_file_as_bytes(source_path) == author_bytes and FileAccess.get_file_as_bytes(first_path) == first_bytes)
	# A failed author save requires the existing discard confirmation before switching.
	var second_bytes := FileAccess.get_file_as_bytes(second_path)
	assert(DirAccess.make_dir_absolute(second_path + ".tmp") == OK)
	editor._on_message_saved(cell, "Несохранённая правка")
	assert(editor.is_dirty)
	editor._request_generation()
	await _generate(popup)
	var pending := popup._draft
	popup._create.pressed.emit()
	await process_frame
	assert(popup.visible and popup._discard_confirmation.visible and popup._draft == pending)
	assert(popup._create.disabled and popup._generate.disabled)
	for card: Button in popup._profile_cards.values():
		assert(card.disabled)
	for card: Button in popup._size_cards.values():
		assert(card.disabled)
	assert(not popup._width.editable and not popup._height.editable and not popup._seed.editable and popup._dense.disabled)
	popup._profile_cards["burrows"].pressed.emit()
	popup._size_cards["large"].pressed.emit()
	popup._create.pressed.emit()
	popup._generate.pressed.emit()
	assert(popup._draft == pending and popup._discard_confirmation.visible)
	assert(editor.map_data == second and editor.is_dirty)
	popup._discard_confirmation.get_cancel_button().pressed.emit()
	await process_frame
	assert(popup.visible and not popup._discard_confirmation.visible and popup._draft == pending)
	assert(not popup._create.disabled and not popup._generate.disabled)
	assert(editor.map_data == second and editor.is_dirty)
	blocking_file = FileAccess.open(blocked_directory, FileAccess.WRITE)
	assert(blocking_file != null)
	blocking_file.close()
	editor._editor_maps_directory = blocked_directory
	popup._create.pressed.emit()
	await process_frame
	popup._discard_confirmation.get_ok_button().pressed.emit()
	await process_frame
	assert(popup.visible and popup._draft == pending and editor.map_data == second and editor.is_dirty)
	assert(FileAccess.get_file_as_bytes(second_path) == second_bytes)
	assert(DirAccess.remove_absolute(blocked_directory) == OK)
	editor._editor_maps_directory = storage.directory
	popup._create.pressed.emit()
	await process_frame
	popup._discard_confirmation.get_ok_button().pressed.emit()
	await process_frame
	var third: DungeonMap = editor.map_data
	assert(third != second and not popup.visible and not editor.is_dirty)
	assert(FileAccess.get_file_as_bytes(second_path) == second_bytes)
	assert(DirAccess.remove_absolute(second_path + ".tmp") == OK)
	var third_path: String = editor._current_map_save_path()
	assert(editor._read_map(third_path).map_id == third.map_id)
	editor._load_from_path(source_path)
	assert(editor.map_data.map_id == source.map_id and FileAccess.get_file_as_bytes(source_path) == author_bytes)
	editor._load_from_path(third_path)
	assert(editor.map_data.map_id == third.map_id and editor._undo_stack.is_empty())
	assert(editor._restore_last_map() and editor.map_data.map_id == third.map_id)
	assert(DirAccess.get_directories_at(storage.directory).is_empty())
	editor.queue_free()
	await process_frame
	var reopened: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(reopened)
	root.add_child(reopened)
	await process_frame
	assert(reopened.map_data.map_id == third.map_id and reopened._current_map_save_path() == third_path)
	assert(reopened._undo_stack.is_empty() and reopened._redo_stack.is_empty())
	reopened.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon generation creation: OK")
	quit()


func _generate(popup: DungeonGenerationPopup) -> void:
	while popup._reopen_pending:
		await process_frame
	popup._seed.text = "42"
	popup._repeat_seed.pressed.emit()
	var deadline := Time.get_ticks_msec() + 20000
	while popup._thread != null or popup._pending != null:
		assert(Time.get_ticks_msec() < deadline, "Generation timed out")
		await create_timer(0.01).timeout
	await process_frame
	assert(popup._draft != null and not popup._create.disabled)

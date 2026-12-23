extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := DungeonMap.create_blank(12, 12)
	assert(source.place_entity("player_spawn", 1, 1))
	editor.call("_set_map", source)
	editor.call("_on_message_saved", Vector2i(2, 2), "Авторская карта")
	editor.call("_on_message_saved", Vector2i(3, 3), "Вторая правка")
	editor.call("_undo_edit")
	var path: String = editor.call("_current_map_save_path")
	assert(FileAccess.file_exists(path))
	var saved := FileAccess.get_file_as_string(path)
	var before := JSON.stringify(source.to_dict())
	var undo: Array = editor.get("_undo_stack").duplicate(true)
	var redo: Array = editor.get("_redo_stack").duplicate(true)
	assert(not undo.is_empty() and not redo.is_empty())
	var files := DirAccess.get_files_at(storage.directory)
	for profile_id in DungeonGenerationCatalog.list_ids():
		for seed_value in range(4):
			var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(24, 32), profile_id, seed_value)["parameters"]
			var result := DungeonGenerationService.generate(parameters)
			assert(result["ok"])
			var draft: DungeonGenerationDraft = result["draft"]
			assert(draft.map_data.set_terrain(0, 0, "floor"))
			draft.map_data.display_name = source.display_name
			result.clear()
			draft = null
	assert(not DungeonGenerationService.generate(null)["ok"])
	await process_frame
	assert(editor.get("map_data") == source and not editor.get("is_dirty"))
	assert(editor.call("_current_map_save_path") == path)
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(JSON.stringify(source.to_dict()) == before and FileAccess.get_file_as_string(path) == saved)
	assert(DirAccess.get_files_at(storage.directory) == files)
	editor.call("_on_name_changed", "Авторское название")
	var timer: Timer = editor.get("_name_autosave_timer")
	assert(not timer.is_stopped())
	var prepared: DungeonGenerationParameters = DungeonGenerationParameters.prepare()["parameters"]
	var pending := DungeonGenerationService.generate(prepared)
	pending.clear()
	assert(not timer.is_stopped() and editor.get("map_data") == source)
	await timer.timeout
	assert(editor.call("_current_map_save_path") == path and not editor.get("is_dirty"))
	assert(JSON.parse_string(FileAccess.get_file_as_string(path))["name"] == "Авторское название")
	assert(editor.get("_undo_stack") == undo and editor.get("_redo_stack") == redo)
	assert(DirAccess.get_files_at(storage.directory) == files)
	var generated: DungeonGenerationDraft = DungeonGenerationService.generate(prepared)["draft"]
	var data := generated.map_data.to_dict().duplicate(true)
	data["id"] = "generated_editor_test"
	data["name"] = "Проверка геометрии"
	var loaded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(data)))
	assert(loaded != null)
	editor.call("_set_map", loaded)
	await process_frame
	await process_frame
	var canvas: DungeonCanvas = editor.get("_canvas")
	assert(canvas.map_data == loaded and loaded.terrain == generated.map_data.terrain)
	assert(editor.get("_undo_stack").is_empty() and not editor.get("is_dirty"))
	assert(JSON.parse_string(FileAccess.get_file_as_string(path))["name"] == "Авторское название")
	assert(DirAccess.get_files_at(storage.directory) == files)
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon generation editor isolation: OK")
	quit()

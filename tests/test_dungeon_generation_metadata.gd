extends SceneTree

const KEY := DungeonGenerationParameters.METADATA_KEY


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_restore()
	await _test_editor()
	print("Dungeon generation metadata: OK")
	quit()


func _generate(parameters: DungeonGenerationParameters) -> DungeonGenerationDraft:
	var result := DungeonGenerationService.generate(parameters)
	assert(result["ok"], str(result))
	return result["draft"]


func _test_restore() -> void:
	for profile_id in DungeonGenerationCatalog.list_ids():
		for seed_value in ["9223372036854775807", "-9223372036854775808", null]:
			var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 24), profile_id, seed_value)["parameters"]
			var original := _generate(parameters)
			var json: Dictionary = JSON.parse_string(JSON.stringify(parameters.to_dict(), "", true, true))
			var restored := DungeonGenerationParameters.restore(json)
			assert(restored["ok"], str(restored))
			assert(restored["parameters"].to_dict() == parameters.to_dict())
			var repeated := _generate(restored["parameters"])
			assert(repeated.map_data.to_dict() == original.map_data.to_dict())
			assert(repeated.graph.to_dict() == original.graph.to_dict())
			assert(repeated.attempt_index == original.attempt_index)
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var previous_length := profile.corridor_max_length
	profile.corridor_max_length = 3
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", 4)["parameters"]
	profile.corridor_max_length = previous_length
	var original := _generate(parameters)
	assert(original.attempt_index == 6)
	var metadata: Dictionary = JSON.parse_string(JSON.stringify(parameters.to_dict(), "", true, true))
	var restored := DungeonGenerationParameters.restore(metadata)
	assert(restored["ok"] and restored["parameters"].to_dict() == parameters.to_dict())
	assert(_generate(restored["parameters"]).map_data.to_dict() == original.map_data.to_dict())
	assert(profile.corridor_max_length == previous_length)
	var invalid := metadata.duplicate(true)
	invalid["algorithm_version"] += 1
	assert(DungeonGenerationParameters.restore(invalid)["error"] == "unsupported_generation_version")
	invalid = metadata.duplicate(true)
	invalid["seed"] = 9007199254740993.0
	assert(DungeonGenerationParameters.restore(invalid)["error"] == "invalid_seed")
	invalid = metadata.duplicate(true)
	invalid["width"] = 32.5
	assert(DungeonGenerationParameters.restore(invalid)["error"] == "invalid_size")
	for change in [{"max_attempts": 0}, {"room_min_size": 0}, {"corridor_max_length": 999999}, {"room_density": 1.1}, {"route_detours": 1}, {"loop_chance": "0.2"}]:
		invalid = metadata.duplicate(true)
		invalid["settings"].merge(change, true)
		assert(DungeonGenerationParameters.restore(invalid)["error"] == "invalid_generation_settings")
	invalid = metadata.duplicate(true)
	invalid["settings"].erase("room_shape")
	assert(DungeonGenerationParameters.restore(invalid)["error"] == "invalid_generation_settings")
	var raw := DungeonMap.create_blank().to_dict()
	assert(not DungeonMap.from_dict(raw).metadata.has(KEY))
	raw["metadata"][KEY] = invalid
	var loaded := DungeonMap.from_dict(raw)
	assert(loaded != null and loaded.metadata[KEY] == invalid)
	var copy := DungeonMap.from_dict(loaded.to_dict())
	copy.metadata[KEY]["seed"] = "7"
	assert(loaded.metadata[KEY]["seed"] != "7")
	var exported := loaded.to_dict()
	exported["metadata"][KEY]["seed"] = "8"
	assert(loaded.metadata[KEY]["seed"] != "8")


func _test_editor() -> void:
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
	var source_path: String = editor._current_map_save_path()
	var source_bytes := FileAccess.get_file_as_bytes(source_path)
	editor._request_generation()
	var popup: DungeonGenerationPopup = editor._generation_popup
	popup._dense.button_pressed = true
	popup._seed.text = "9007199254740993"
	popup._repeat_seed.pressed.emit()
	var deadline := Time.get_ticks_msec() + 20000
	while popup._thread != null or popup._pending != null:
		assert(Time.get_ticks_msec() < deadline)
		await create_timer(0.01).timeout
	await process_frame
	assert(popup._draft != null and not popup._create.disabled)
	var draft := popup._draft
	var expected := draft.parameters.to_dict()
	var initial_terrain := draft.map_data.terrain.duplicate(true)
	var initial_entities := draft.map_data.entities.duplicate(true)
	assert(not draft.map_data.metadata.has(KEY))
	popup._create.pressed.emit()
	await process_frame
	var created: DungeonMap = editor.map_data
	var path: String = editor._current_map_save_path()
	assert(created.metadata[KEY] == expected and not draft.map_data.metadata.has(KEY))
	assert(created.entities == initial_entities and created.terrain == initial_terrain)
	assert(created.metadata[KEY]["seed"] == "9007199254740993")
	assert(created.metadata[KEY].has("density"))
	assert(editor._read_map(path).metadata[KEY] == expected, JSON.stringify(editor._read_map(path).metadata[KEY], "", true, true) + " != " + JSON.stringify(expected, "", true, true))
	var cell := Vector2i(-1, -1)
	for y in range(created.height):
		for x in range(created.width):
			if created.get_terrain(x, y) == "floor" and created.entities_at(x, y).is_empty():
				cell = Vector2i(x, y)
				break
		if cell.x >= 0:
			break
	assert(cell.x >= 0)
	var canvas: DungeonCanvas = editor._canvas
	editor._set_tool("monster:" + MonsterCatalog.DEFAULT_MONSTER_ID)
	canvas._edit_at(canvas.camera_offset + (Vector2(cell) + Vector2(0.5, 0.5)) * DungeonCanvas.TILE_SIZE * canvas.zoom, false)
	canvas.finish_edit_stroke()
	assert(created.entities.size() == initial_entities.size() + 1)
	assert(created.terrain == initial_terrain and created.metadata[KEY] == expected)
	editor._undo_edit()
	assert(created.entities == initial_entities and created.metadata[KEY] == expected)
	editor._redo_edit()
	assert(created.entities.size() == initial_entities.size() + 1 and created.metadata[KEY] == expected)
	var wall := Vector2i(0, 0)
	editor._set_tool("floor")
	canvas._edit_at(canvas.camera_offset + (Vector2(wall) + Vector2(0.5, 0.5)) * DungeonCanvas.TILE_SIZE * canvas.zoom, false)
	canvas.finish_edit_stroke()
	assert(created.terrain != initial_terrain and created.metadata[KEY] == expected)
	var edited := created.to_dict().duplicate(true)
	var export_path: String = storage.directory.path_join("exported.json")
	editor._export_to_path(export_path)
	assert(editor._read_map(export_path).to_dict() == edited)
	editor._load_from_path(source_path)
	assert(editor.map_data.map_id == source.map_id and not editor.map_data.metadata.has(KEY))
	editor._load_from_path(export_path)
	assert(editor.map_data.to_dict() == edited)
	editor._load_from_path(path)
	assert(editor.map_data.to_dict() == edited)
	var restored := DungeonGenerationParameters.restore(editor.map_data.metadata[KEY])
	assert(restored["ok"])
	var reproduced := _generate(restored["parameters"])
	assert(reproduced.map_data.terrain == initial_terrain and reproduced.map_data.entities == initial_entities)
	assert(editor.map_data.to_dict() == edited and FileAccess.get_file_as_bytes(source_path) == source_bytes)
	editor.queue_free()
	await process_frame
	storage.cleanup()

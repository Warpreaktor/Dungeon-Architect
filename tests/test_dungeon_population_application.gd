extends SceneTree

var _confirmations := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.content_scale_size = Vector2i(1000, 650)
	root.size = Vector2i(1000, 650)
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := DungeonMap.create_blank(25, 25)
	assert(source.set_terrain(3, 4, "floor", "small_cobblestone"))
	assert(source.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(source.place_entity("chest", 2, 2, {}, "chest"))
	assert(source.place_entity("stairs_down", 23, 23, {}, "exit"))
	assert(source.place_entity("monster", 5, 5, {"monster_id": "skeleton"}, "manual"))
	assert(source.set_monster_loot("manual", ["gold"], 9, false, true))
	assert(source.place_population_monster(["skeleton"], Vector2i(7, 7), "moved"))
	assert(source.move_existing("monster", "moved", Vector2i(7, 7), Vector2i(8, 7)))
	assert(source.place_population_monster(["skeleton"], Vector2i(10, 10), "changed"))
	assert(source.set_monster_type("changed", "hunter"))
	assert(source.place_population_monster(["skeleton", "hunter"], Vector2i(15, 15), "automatic"))
	assert(source.set_monster_wander_forbidden(Vector2i(4, 4), true))
	source.metadata["custom"] = {"preserve": true}
	assert(source.set_random_population_configuration(true, DungeonPopulationParameters.prepare("rustles")["parameters"]))
	editor._set_map(source)
	editor._on_message_saved(Vector2i(3, 3), "Авторское сообщение")
	editor._on_message_saved(Vector2i(4, 3), "Другая правка")
	editor._undo_edit()
	editor.population_draft_confirmed.connect(_on_confirmed)
	var path: String = editor._current_map_save_path()
	var initial := source.to_dict().duplicate(true)
	var initial_bytes := FileAccess.get_file_as_bytes(path)
	var initial_undo: Array = editor._undo_stack.duplicate(true)
	var initial_redo: Array = editor._redo_stack.duplicate(true)
	var canvas: DungeonCanvas = editor._canvas
	await process_frame
	await process_frame
	await process_frame
	canvas.camera_offset += Vector2(13, 29)
	var camera := canvas.camera_offset
	var zoom := canvas.zoom

	var popup := await _open(editor, false, 14, 713)
	var append := popup._draft.duplicate(true)
	var parameters := popup._parameters
	assert(append["placed_count"] > 0 and append["replace_ids"].is_empty())
	var expected := popup._preview.map_data.to_dict().duplicate(true)
	assert(source.to_dict() == initial and editor._undo_stack == initial_undo and editor._redo_stack == initial_redo)
	popup._confirm.pressed.emit()
	assert(_confirmations == 1 and not popup.visible)
	assert(source.to_dict() == expected and editor.map_data == source and canvas.map_data == source)
	assert(canvas.camera_offset == camera and canvas.zoom == zoom, str([camera, canvas.camera_offset, zoom, canvas.zoom]))
	assert(editor._undo_stack.size() == initial_undo.size() + 1 and editor._redo_stack.is_empty())
	assert(not editor.is_dirty and _json_state(editor._read_map(path).to_dict()) == _json_state(expected))
	for entity: Dictionary in initial["entities"]:
		assert(_entity(source, entity["id"]) == entity)
	var has_group := false
	for encounter: Dictionary in append["encounters"]:
		var added := _entity(source, encounter["id"])
		assert(MonsterPopulationOrigin.is_replaceable(added))
		assert(DungeonMap.monster_party_ids(added) == encounter["party"])
		has_group = has_group or encounter["party"].size() > 1
	assert(has_group)
	var appended_bytes := FileAccess.get_file_as_bytes(path)
	popup._confirm.pressed.emit()
	editor._on_population_draft_confirmed(initial, parameters, append, false)
	assert(_confirmations == 1 and source.to_dict() == expected)
	editor._undo_edit()
	assert(source.to_dict() == initial and FileAccess.get_file_as_bytes(path) == initial_bytes)
	assert(editor._undo_stack == initial_undo and editor._redo_stack.size() == 1)
	editor._on_population_draft_confirmed(initial, parameters, append, false)
	assert(source.to_dict() == initial and _confirmations == 1)
	editor._redo_edit()
	assert(source.to_dict() == expected and FileAccess.get_file_as_bytes(path) == appended_bytes)

	var protected_id: String = append["encounters"][0]["id"]
	var new_party: Array[String] = ["hunter"]
	var rewards: Array[String] = ["gold"]
	editor._on_monster_configuration_changed(protected_id, new_party, rewards, 17, false, true, {}, 2)
	var protected := _entity(source, protected_id).duplicate(true)
	assert(not MonsterPopulationOrigin.is_replaceable(protected))
	var before_replace := source.to_dict().duplicate(true)
	var before_replace_bytes := FileAccess.get_file_as_bytes(path)
	var before_replace_history: int = editor._undo_stack.size()
	popup = await _open(editor, true, 16, 714)
	var replace := popup._draft.duplicate(true)
	assert(replace["replace_ids"].has("automatic") and not replace["replace_ids"].has(protected_id))
	assert(replace["placed_count"] > 0)
	expected = popup._preview.map_data.to_dict().duplicate(true)
	popup._confirm.pressed.emit()
	assert(source.to_dict() == expected and _confirmations == 2)
	assert(editor._undo_stack.size() == before_replace_history + 1)
	for entity: Dictionary in before_replace["entities"]:
		if MonsterPopulationOrigin.is_replaceable(entity):
			assert(replace["replace_ids"].has(entity["id"]) and _entity(source, entity["id"]).is_empty())
		else:
			assert(_entity(source, entity["id"]) == entity)
	assert(_entity(source, protected_id) == protected)
	var replacement_bytes := FileAccess.get_file_as_bytes(path)
	editor._undo_edit()
	assert(source.to_dict() == before_replace and FileAccess.get_file_as_bytes(path) == before_replace_bytes)
	editor._redo_edit()
	assert(source.to_dict() == expected and FileAccess.get_file_as_bytes(path) == replacement_bytes)

	popup = await _open(editor, false, 0, 715)
	assert(popup._draft["encounters"].is_empty() and popup._draft["replace_ids"].is_empty())
	var before_noop: Array = editor._undo_stack.duplicate(true)
	popup._confirm.pressed.emit()
	assert(_confirmations == 3 and source.to_dict() == expected and editor._undo_stack == before_noop)
	assert(FileAccess.get_file_as_bytes(path) == replacement_bytes)

	popup = await _open(editor, true, 0, 716)
	assert(popup._draft["encounters"].is_empty() and not popup._draft["replace_ids"].is_empty())
	var only_retained := popup._preview.map_data.to_dict().duplicate(true)
	popup._confirm.pressed.emit()
	assert(_confirmations == 4 and source.to_dict() == only_retained)
	assert(editor._undo_stack.size() == before_noop.size() + 1)
	editor._undo_edit()
	assert(source.to_dict() == expected)
	editor._redo_edit()
	assert(source.to_dict() == only_retained)

	var final_state := source.to_dict().duplicate(true)
	var final_bytes := FileAccess.get_file_as_bytes(path)
	var final_undo: Array = editor._undo_stack.duplicate(true)
	var final_redo: Array = editor._redo_stack.duplicate(true)
	popup = await _open(editor, false, 16, 717)
	assert(not popup._draft["encounters"].is_empty())
	popup._draft["encounters"][0]["cell"] = Vector2i(1, 1)
	popup._confirm.pressed.emit()
	assert(_confirmations == 4 and source.to_dict() == final_state and editor._undo_stack == final_undo)
	assert(editor._redo_stack == final_redo and FileAccess.get_file_as_bytes(path) == final_bytes)
	popup = await _open(editor, true, 16, 718)
	popup._draft["replace_ids"].append("manual")
	popup._confirm.pressed.emit()
	assert(_confirmations == 4 and source.to_dict() == final_state and editor._undo_stack == final_undo)
	popup = await _open(editor, false, 16, 719)
	popup.hide()
	assert(source.to_dict() == final_state and editor._undo_stack == final_undo and editor._redo_stack == final_redo)
	assert(FileAccess.get_file_as_bytes(path) == final_bytes)

	popup = await _open(editor, false, 16, 720)
	var same_content := source.copy_for_population()
	editor._set_map(same_content)
	popup._confirm.pressed.emit()
	assert(_confirmations == 4 and popup._confirm.disabled and same_content.to_dict() == final_state)
	assert(editor._undo_stack.is_empty() and editor._redo_stack.is_empty())
	popup.hide()

	popup = await _open(editor, false, 16, 721)
	var exported := popup._preview.map_data.to_dict().duplicate(true)
	popup._confirm.pressed.emit()
	assert(_confirmations == 5 and same_content.to_dict() == exported)
	var export_path: String = storage.directory.path_join("export.json")
	editor._export_to_path(export_path)
	assert(_json_state(editor._read_map(export_path).to_dict()) == _json_state(exported))
	editor._load_from_path_confirmed(export_path)
	assert(_json_state(editor.map_data.to_dict()) == _json_state(exported) and editor._undo_stack.is_empty())
	for entity: Dictionary in exported["entities"]:
		assert(_json_state(_entity(editor.map_data, entity["id"])) == _json_state(entity))

	editor._on_message_saved(Vector2i(3, 4), "Правка после загрузки")
	editor._undo_edit()
	var loaded_source: DungeonMap = editor.map_data
	var loaded_state := loaded_source.to_dict().duplicate(true)
	var saved_bytes := FileAccess.get_file_as_bytes(path)
	var pending_redo: Array = editor._redo_stack.duplicate(true)
	popup = await _open(editor, false, 0, 722)
	popup._confirm.pressed.emit()
	assert(_confirmations == 6 and loaded_source.to_dict() == loaded_state)
	assert(editor._undo_stack.is_empty() and editor._redo_stack == pending_redo)
	assert(FileAccess.get_file_as_bytes(path) == saved_bytes)

	popup = await _open(editor, false, 24, 723)
	assert(popup._draft["placed_count"] > 0)
	var after_failed_save := popup._preview.map_data.to_dict().duplicate(true)
	assert(DirAccess.make_dir_absolute(path + ".tmp") == OK)
	popup._confirm.pressed.emit()
	assert(_confirmations == 7 and loaded_source.to_dict() == after_failed_save)
	assert(editor.is_dirty and editor._undo_stack.size() == 1 and editor._redo_stack.is_empty())
	assert(FileAccess.get_file_as_bytes(path) == saved_bytes)
	assert(DirAccess.remove_absolute(path + ".tmp") == OK)
	editor._autosave_map()
	assert(not editor.is_dirty and _json_state(editor._read_map(path).to_dict()) == _json_state(after_failed_save))
	editor._undo_edit()
	assert(loaded_source.to_dict() == loaded_state and FileAccess.get_file_as_bytes(path) == saved_bytes)
	var arena := DungeonMap.create_blank(20, 20)
	for row in arena.terrain:
		row.fill("floor")
	editor._set_map(arena)
	var arena_before := arena.to_dict().duplicate(true)
	popup = await _open(editor, false, 24, 724)
	assert(popup._draft["placed_count"] > 0)
	var arena_after := popup._preview.map_data.to_dict().duplicate(true)
	assert(arena.to_dict() == arena_before)
	popup._confirm.pressed.emit()
	assert(_confirmations == 8 and arena.to_dict() == arena_after)
	assert(arena.find_entity_position("player_spawn") == DungeonPopulationGeometry.NO_CELL)
	editor._undo_edit()
	assert(arena.to_dict() == arena_before)
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon population application: OK")
	quit()


func _open(editor: Node, replace: bool, limit: int, seed_value: int) -> DungeonPopulationPopup:
	await process_frame
	await process_frame
	editor._request_population()
	var popup: DungeonPopulationPopup = editor._population_popup
	assert(popup.visible)
	popup._load_profile("inferno")
	popup._mode.select(1 if replace else 0)
	popup._settings_form._set_spin_value(popup._settings_form._fields["max_monsters"], limit)
	popup._settings_form._set_spin_value(popup._settings_form._fields["group_probability"], 1.0)
	for id in popup._settings_form._species:
		popup._settings_form._species[id]["enabled"].set_pressed_no_signal(id == "skeleton")
	popup._seed.text = str(seed_value)
	popup._request_generation()
	var deadline := Time.get_ticks_msec() + 20000
	while popup._thread != null or not popup._pending.is_empty():
		assert(Time.get_ticks_msec() < deadline, "Population calculation timed out")
		await process_frame
	assert(not popup._confirm.disabled and not popup._draft.is_empty(), str([seed_value, popup._status.text, popup._request_id, popup._running_id, popup.visible]))
	return popup


func _entity(dungeon: DungeonMap, id: String) -> Dictionary:
	for entity: Dictionary in dungeon.entities:
		if entity["id"] == id:
			return entity
	return {}


func _on_confirmed(_state: Dictionary, _parameters: DungeonPopulationParameters, _draft: Dictionary, _replace_editor: bool) -> void:
	_confirmations += 1


func _json_state(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))

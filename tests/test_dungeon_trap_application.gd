extends SceneTree

var _confirmations := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := _map()
	editor._set_map(source)
	editor._on_message_saved(Vector2i(38, 5), "Авторская дверь")
	editor._on_message_saved(Vector2i(2, 5), "Правка")
	editor._undo_edit()
	editor.trap_draft_confirmed.connect(_on_confirmed)
	var path: String = editor._current_map_save_path()
	var initial := source.to_dict().duplicate(true)
	var initial_bytes := FileAccess.get_file_as_bytes(path)
	var undo: Array = editor._undo_stack.duplicate(true)
	var redo: Array = editor._redo_stack.duplicate(true)
	var popup := await _open(editor, false, 12, 77)
	var draft := popup._draft.duplicate(true)
	var parameters := popup._parameters
	assert(not draft.floor_traps.is_empty() and not draft.door_traps.is_empty(), str(draft.pattern_counts))
	var expected := popup._preview.map_data.to_dict().duplicate(true)
	assert(source.to_dict() == initial and editor._undo_stack == undo and editor._redo_stack == redo)
	popup._confirm.pressed.emit()
	assert(_confirmations == 1 and source.to_dict() == expected and not editor.is_dirty)
	assert(editor._undo_stack.size() == undo.size() + 1 and editor._redo_stack.is_empty())
	assert(_json(editor._read_map(path).to_dict()) == _json(expected))
	for entity: Dictionary in initial.entities:
		var actual := _entity(source, entity.id).duplicate(true)
		if entity.type == "door" and not entity.properties.has("trap"):
			actual.properties.erase("trap")
		assert(actual == entity, entity.id)
	for placement: Dictionary in draft.floor_traps:
		var entity := _entity(source, placement.id)
		assert(DungeonTrapOrigin.is_replaceable(entity) and DungeonMap.trap_id(entity) == placement.trap_id)
	for placement: Dictionary in draft.door_traps:
		var door := _entity(source, placement.door_id)
		assert(DungeonTrapOrigin.is_replaceable(door) and DungeonMap.door_trap_id(door) == placement.trap_id)
	var appended_bytes := FileAccess.get_file_as_bytes(path)
	popup._confirm.pressed.emit()
	editor._on_trap_draft_confirmed(initial, parameters, draft, false)
	assert(_confirmations == 1 and source.to_dict() == expected)
	editor._undo_edit()
	assert(source.to_dict() == initial and FileAccess.get_file_as_bytes(path) == initial_bytes)
	editor._redo_edit()
	assert(source.to_dict() == expected and FileAccess.get_file_as_bytes(path) == appended_bytes)

	var protected_floor: String = draft.floor_traps[0].id
	var protected_door: String = draft.door_traps[0].door_id
	editor._on_trap_configuration_changed(protected_floor, {"hidden": not TrapCatalog.settings(_entity(source, protected_floor)).hidden})
	editor._on_door_configuration_changed(protected_door, LockCatalog.required_key(_entity(source, protected_door)), "Ручная настройка механизма", false)
	assert(not DungeonTrapOrigin.is_replaceable(_entity(source, protected_floor)))
	assert(not DungeonTrapOrigin.is_replaceable(_entity(source, protected_door)))
	var before_replace := source.to_dict().duplicate(true)
	var before_replace_bytes := FileAccess.get_file_as_bytes(path)
	undo = editor._undo_stack.duplicate(true)
	popup = await _open(editor, true, 12, 78)
	var replacement := popup._draft.duplicate(true)
	assert("auto_trap" in replacement.replace_floor_ids and "door_38" in replacement.replace_door_ids)
	assert(protected_floor not in replacement.replace_floor_ids and protected_door not in replacement.replace_door_ids)
	expected = popup._preview.map_data.to_dict().duplicate(true)
	popup._confirm.pressed.emit()
	assert(_confirmations == 2 and source.to_dict() == expected and editor._undo_stack.size() == undo.size() + 1)
	for entity: Dictionary in before_replace.entities:
		var actual := _entity(source, entity.id).duplicate(true)
		if entity.id in replacement.replace_floor_ids:
			assert(actual.is_empty())
		elif entity.type == "door" and (entity.id in replacement.replace_door_ids or not entity.properties.has("trap")):
			actual.properties.erase("trap")
			var prior := entity.duplicate(true)
			prior.properties.erase("trap")
			assert(actual == prior, entity.id)
		else:
			assert(actual == entity, entity.id)
	assert(source.message_at(38, 5) == DungeonMap.from_dict(initial).message_at(38, 5))
	assert(LockCatalog.required_key(_entity(source, "door_38")) == "key_red")
	var replaced_bytes := FileAccess.get_file_as_bytes(path)
	editor._undo_edit()
	assert(source.to_dict() == before_replace and FileAccess.get_file_as_bytes(path) == before_replace_bytes)
	editor._redo_edit()
	assert(source.to_dict() == expected and FileAccess.get_file_as_bytes(path) == replaced_bytes)

	var final_state := source.to_dict().duplicate(true)
	undo = editor._undo_stack.duplicate(true)
	popup = await _open(editor, true, 12, 79)
	popup._draft.replace_floor_ids.append("author_trap")
	popup._confirm.pressed.emit()
	assert(_confirmations == 2 and source.to_dict() == final_state and editor._undo_stack == undo)
	assert(FileAccess.get_file_as_bytes(path) == replaced_bytes)
	popup = await _open(editor, true, 12, 80)
	popup._seed.text = "81"
	popup._confirm.pressed.emit()
	assert(popup.visible and popup._confirm.disabled and popup._draft.is_empty())
	assert(_confirmations == 2 and source.to_dict() == final_state and editor._undo_stack == undo)
	popup.hide()
	popup = await _open(editor, false, 0, 82)
	assert(popup._draft.placed_count == 0)
	popup._confirm.pressed.emit()
	assert(_confirmations == 3 and source.to_dict() == final_state and editor._undo_stack == undo)
	assert(FileAccess.get_file_as_bytes(path) == replaced_bytes)

	popup = await _open(editor, true, 0, 83)
	assert(popup._draft.placed_count == 0 and not popup._draft.replace_floor_ids.is_empty())
	var removed := popup._preview.map_data.to_dict().duplicate(true)
	popup._confirm.pressed.emit()
	assert(_confirmations == 4 and source.to_dict() == removed)
	assert(_entity(source, protected_floor) == _entity(DungeonMap.from_dict(final_state), protected_floor))
	assert(_entity(source, protected_door) == _entity(DungeonMap.from_dict(final_state), protected_door))
	for entity in source.entities:
		assert(not DungeonTrapOrigin.is_replaceable(entity))
	editor._undo_edit()
	assert(source.to_dict() == final_state and FileAccess.get_file_as_bytes(path) == replaced_bytes)
	redo = editor._redo_stack.duplicate(true)
	undo = editor._undo_stack.duplicate(true)
	popup = await _open(editor, false, 0, 84)
	popup._confirm.pressed.emit()
	assert(_confirmations == 5 and editor._undo_stack == undo and editor._redo_stack == redo)
	popup = await _open(editor, true, 12, 85)
	var stale := popup._draft.duplicate(true)
	parameters = popup._parameters
	popup.hide()
	editor._on_trap_draft_confirmed(final_state, parameters, stale, true)
	assert(_confirmations == 5 and source.to_dict() == final_state and editor._undo_stack == undo and editor._redo_stack == redo)
	popup = await _open(editor, true, 12, 86)
	editor._on_message_saved(Vector2i(4, 5), "Поздняя правка")
	var changed_state := source.to_dict().duplicate(true)
	undo = editor._undo_stack.duplicate(true)
	popup._confirm.pressed.emit()
	assert(popup.visible and popup._confirm.disabled and popup._draft.is_empty())
	assert(_confirmations == 5 and source.to_dict() == changed_state and editor._undo_stack == undo)
	popup.hide()
	editor._undo_edit()
	assert(source.to_dict() == final_state and FileAccess.get_file_as_bytes(path) == replaced_bytes)
	var export_path: String = storage.directory.path_join("export.json")
	editor._export_to_path(export_path)
	assert(_json(editor._read_map(export_path).to_dict()) == _json(final_state))
	editor._load_from_path_confirmed(export_path)
	assert(_json(editor.map_data.to_dict()) == _json(final_state) and editor._undo_stack.is_empty())
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon trap application: OK")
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
	assert(map.set_chest_contents("reward_9", ["key_red"], 0))
	assert(map.set_door_lock("door_38", "key_red"))
	assert(map.place_entity("player_spawn", 1, 5, {}, "start"))
	assert(map.place_entity("stairs_down", 62, 5, {}, "exit"))
	assert(map.place_entity("trap", 17, 5, {"trap_id": "spikes"}, "author_trap"))
	assert(map.attach_door_trap("door_26", "door_crossbow"))
	assert(map.place_generated_floor_trap("spikes", Vector2i(29, 5), "auto_trap"))
	assert(map.attach_door_trap("door_38", "door_crossbow", DungeonTrapOrigin.EDITOR))
	return map


func _open(editor: Node, replace: bool, limit: int, seed_value: int) -> DungeonTrapPopup:
	await process_frame
	await process_frame
	editor._request_traps()
	var popup: DungeonTrapPopup = editor._trap_generation_popup
	assert(popup.visible)
	popup._select_profile("sapper_nightmare")
	popup._mode.select(1 if replace else 0)
	var settings := {"density": 1.0, "max_traps": limit, "entrance_protection_distance": 2, "trap_min_distance": 2, "danger_budget_multiplier": 10.0, "door_guard_probability": 1.0}
	for key in settings:
		popup._settings_form._fields[key].get_line_edit().text = str(settings[key])
	for id in popup._settings_form._trap_weights:
		popup._settings_form._trap_weights[id].check.button_pressed = id in ["spikes", "door_crossbow"]
	for id in popup._settings_form._pattern_weights:
		popup._settings_form._pattern_weights[id].check.button_pressed = id in ["corridor_single", "door"]
	popup._seed.text = str(seed_value)
	popup._request_generation()
	var deadline := Time.get_ticks_msec() + 60000
	while popup._thread != null or not popup._pending.is_empty():
		assert(Time.get_ticks_msec() < deadline)
		await create_timer(0.01).timeout
	assert(not popup._confirm.disabled and not popup._draft.is_empty(), popup._status.text)
	return popup


func _entity(map: DungeonMap, id: String) -> Dictionary:
	for entity in map.entities:
		if entity.id == id:
			return entity
	return {}


func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))


func _on_confirmed(_state: Dictionary, _parameters: DungeonTrapParameters, _draft: Dictionary, _replace: bool) -> void:
	_confirmations += 1

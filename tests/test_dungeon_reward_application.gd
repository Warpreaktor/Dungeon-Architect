extends SceneTree

var _confirmations := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_exact_rewards()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var source := DungeonMap.create_blank(24, 12)
	assert(source.set_terrain(3, 4, "floor", "small_cobblestone"))
	assert(source.place_entity("player_spawn", 1, 5, {}, "start"))
	assert(source.place_entity("stairs_down", 22, 5, {}, "exit"))
	assert(source.place_entity("monster", 10, 5, {"monster_id": "skeleton"}, "guard"))
	assert(source.place_entity("chest", 4, 5, {}, "author"))
	assert(source.set_chest_contents("author", ["key", "gold"], 10))
	assert(source.place_entity("chest", 7, 2, {}, "automatic"))
	assert(source.set_chest_contents("automatic", ["gold"], 1))
	_entity(source, "automatic").properties[DungeonRewardSourceOrigin.KEY] = DungeonRewardSourceOrigin.EDITOR
	editor._set_map(source)
	editor._on_message_saved(Vector2i(2, 2), "Авторская карта")
	editor._on_message_saved(Vector2i(3, 3), "Правка")
	editor._undo_edit()
	editor.reward_draft_confirmed.connect(_on_confirmed)
	var path: String = editor._current_map_save_path()
	var initial := source.to_dict().duplicate(true)
	var initial_bytes := FileAccess.get_file_as_bytes(path)
	var undo: Array = editor._undo_stack.duplicate(true)
	var redo: Array = editor._redo_stack.duplicate(true)
	var popup := await _open(editor, false, 12, 129)
	var draft := popup._draft.duplicate(true)
	var parameters := popup._parameters
	assert(draft.placements.size() >= 3, str(draft.diagnostics))
	var expected := popup._preview.map_data.to_dict().duplicate(true)
	assert(source.to_dict() == initial and editor._undo_stack == undo and editor._redo_stack == redo)
	popup._confirm.pressed.emit()
	assert(_confirmations == 1 and source.to_dict() == expected and not editor.is_dirty)
	assert(editor._undo_stack.size() == undo.size() + 1 and editor._redo_stack.is_empty())
	assert(_json(editor._read_map(path).to_dict()) == _json(expected))
	for entity: Dictionary in initial.entities:
		assert(_entity(source, entity.id) == entity)
	var stored_count := 0
	for placement: Dictionary in draft.placements:
		var entity := _entity(source, placement.id)
		assert(DungeonRewardSourceOrigin.is_replaceable(entity))
		assert(DungeonRewardPayload.from_entity(entity).fixed_rewards == placement.rewards)
		stored_count += int(entity.properties.has(DungeonRewardPayload.INSTANCES_KEY))
	assert(stored_count > 0)
	var appended_bytes := FileAccess.get_file_as_bytes(path)
	editor._on_reward_draft_confirmed(initial, parameters, draft, false)
	assert(_confirmations == 1 and source.to_dict() == expected)
	editor._undo_edit()
	assert(source.to_dict() == initial and FileAccess.get_file_as_bytes(path) == initial_bytes)
	editor._redo_edit()
	assert(source.to_dict() == expected and FileAccess.get_file_as_bytes(path) == appended_bytes)

	var changed_id: String = draft.placements[0].id
	var moved_id: String = draft.placements[1].id
	var changed := _entity(source, changed_id)
	editor._on_chest_contents_changed(changed_id, DungeonMap.chest_contents(changed), DungeonMap.chest_gold_amount(changed), false, not DungeonMap.is_entity_hidden(changed), DungeonMap.chest_item_quantities(changed))
	assert(not DungeonRewardSourceOrigin.is_replaceable(changed))
	var moved := _entity(source, moved_id)
	var cell := Vector2i(moved.x, moved.y)
	var target := Vector2i.ZERO
	for y in range(source.height):
		for x in range(source.width):
			if source.get_terrain(x, y) == "floor" and source.entities_at(x, y).is_empty():
				target = Vector2i(x, y)
				break
		if target != Vector2i.ZERO:
			break
	var before_move: Dictionary = editor._canvas.capture_edit_state()
	assert(source.move_existing("chest", moved_id, cell, target))
	assert(not DungeonRewardSourceOrigin.is_replaceable(moved))
	editor._on_canvas_edited()
	editor._on_edit_action_committed(before_move, editor._canvas.capture_edit_state())
	var before_replace := source.to_dict().duplicate(true)
	var before_replace_bytes := FileAccess.get_file_as_bytes(path)
	popup = await _open(editor, true, 12, 130)
	assert(popup._draft.replace_ids.has("automatic") and not popup._draft.replace_ids.has(changed_id) and not popup._draft.replace_ids.has(moved_id))
	var replacement := popup._draft.duplicate(true)
	expected = popup._preview.map_data.to_dict().duplicate(true)
	popup._confirm.pressed.emit()
	assert(_confirmations == 2 and source.to_dict() == expected)
	for entity: Dictionary in before_replace.entities:
		if entity.id in replacement.replace_ids:
			assert(_entity(source, entity.id).is_empty())
		else:
			assert(_entity(source, entity.id) == entity)
	var replaced_bytes := FileAccess.get_file_as_bytes(path)
	editor._undo_edit()
	assert(source.to_dict() == before_replace and FileAccess.get_file_as_bytes(path) == before_replace_bytes)
	editor._redo_edit()
	assert(source.to_dict() == expected and FileAccess.get_file_as_bytes(path) == replaced_bytes)

	var final_state := source.to_dict().duplicate(true)
	undo = editor._undo_stack.duplicate(true)
	popup = await _open(editor, true, 12, 131)
	popup._draft.replace_ids.append("author")
	popup._confirm.pressed.emit()
	assert(_confirmations == 2 and source.to_dict() == final_state and editor._undo_stack == undo)
	assert(FileAccess.get_file_as_bytes(path) == replaced_bytes)
	popup = await _open(editor, false, 0, 132)
	assert(popup._draft.placements.is_empty())
	popup._confirm.pressed.emit()
	assert(_confirmations == 3 and source.to_dict() == final_state and editor._undo_stack == undo)
	assert(FileAccess.get_file_as_bytes(path) == replaced_bytes)
	popup = await _open(editor, true, 0, 133)
	assert(popup._draft.placements.is_empty() and not popup._draft.replace_ids.is_empty())
	var removed := popup._preview.map_data.to_dict().duplicate(true)
	assert(DirAccess.make_dir_absolute(path + ".tmp") == OK)
	popup._confirm.pressed.emit()
	assert(_confirmations == 4 and source.to_dict() == removed and editor.is_dirty)
	assert(FileAccess.get_file_as_bytes(path) == replaced_bytes)
	assert(DirAccess.remove_absolute(path + ".tmp") == OK)
	editor._autosave_map()
	assert(not editor.is_dirty and _json(editor._read_map(path).to_dict()) == _json(removed))
	editor._undo_edit()
	assert(source.to_dict() == final_state and FileAccess.get_file_as_bytes(path) == replaced_bytes)
	var export_path: String = storage.directory.path_join("export.json")
	editor._export_to_path(export_path)
	assert(_json(editor._read_map(export_path).to_dict()) == _json(final_state))
	editor._load_from_path_confirmed(export_path)
	assert(_json(editor.map_data.to_dict()) == _json(final_state) and editor._undo_stack.is_empty())
	assert(not DungeonRewardSourceOrigin.is_replaceable(_entity(editor.map_data, changed_id)))
	assert(not DungeonRewardSourceOrigin.is_replaceable(_entity(editor.map_data, moved_id)))
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon reward application: OK")
	quit()


func _open(editor: Node, replace: bool, limit: int, seed_value: int) -> DungeonRewardPopup:
	await process_frame
	await process_frame
	editor._request_rewards()
	var popup: DungeonRewardPopup = editor._reward_popup
	assert(popup.visible)
	popup._profiles["treasury"].pressed.emit()
	popup._mode.select(1 if replace else 0)
	popup._settings_form._fields["source_density"].get_line_edit().text = "0.2"
	popup._settings_form._fields["max_sources"].get_line_edit().text = str(limit)
	popup._settings_form._fields["budget_multiplier"].get_line_edit().text = "8"
	for id in popup._settings_form._categories:
		popup._settings_form._categories[id].get_line_edit().text = "1" if id == "equipment" else "0"
	popup._seed.text = str(seed_value)
	popup._request_generation()
	var deadline := Time.get_ticks_msec() + 60000
	while popup._thread != null or not popup._pending.is_empty():
		assert(Time.get_ticks_msec() < deadline)
		await create_timer(0.01).timeout
	assert(not popup._confirm.disabled and not popup._draft.is_empty(), popup._status.text)
	return popup


func _test_exact_rewards() -> void:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	var item := ItemCatalog.get_item("sword")
	var magic := ItemInstance.create("planned_magic", item)
	magic.quality_id = "masterwork"
	magic.rarity = ItemInstance.Rarity.MAGIC
	magic.affix_ids = ["edge"]
	magic.modifiers["weapon_damage"] = ItemMagicCatalog.affix("edge").maximum_value
	ItemDurabilityService.initialize(magic, item)
	var rewards: Array[Dictionary] = [{"item_id": item.item_id, "quantity": 1, "instances": [magic.to_dict()]}, {"item_id": "gold", "quantity": 13}]
	var placement := {"id": "planned", "entity_type": "chest", "cell": Vector2i(3, 2), "options": {}, "hidden": false, "rewards": rewards}
	var entities := map.entities.duplicate(true)
	entities.append(DungeonRewardPayload.placement_entity(placement))
	map.entities = entities
	var state := map.to_dict().duplicate(true)
	var loaded := DungeonMap.from_dict(_json(state))
	assert(loaded != null)
	var chest := _entity(loaded, "planned")
	var payload := DungeonRewardPayload.from_entity(chest)
	assert(_json({"rewards": payload.fixed_rewards}) == _json({"rewards": rewards}))
	var rng := RandomNumberGenerator.new()
	rng.seed = 331
	var session := GameSession.start_for(loaded, "varg", false, rng)
	var rng_state := session.trap_random.state
	session._open_chest(chest)
	var loot: Array = session.take_message_events()[0].loot
	var instance := ItemInstance.from_dict(loot[0].instances[0])
	assert(instance != null and instance.instance_id != magic.instance_id)
	assert(session.item_instance(instance.instance_id) != null)
	var exact := instance.to_dict()
	exact.instance_id = magic.instance_id
	assert(_json(exact) == _json(magic.to_dict()))
	assert(loot[1] == rewards[1] and session.trap_random.state == rng_state)
	var snapshot := _json(session.progress_snapshot())
	var restored := GameSession.from_progress_snapshot(snapshot, {loaded.map_id: loaded})
	assert(restored != null and restored.is_chest_open(chest))
	assert(_json(restored.item_instance(instance.instance_id).to_dict()) == _json(instance.to_dict()))
	restored._open_chest(chest)
	assert(restored.take_message_events().is_empty())
	assert(_json(loaded.to_dict()) == _json(state))
	var bad := _json(state)
	bad.entities[1].properties[DungeonRewardPayload.INSTANCES_KEY][item.item_id][0].item_id = "shield"
	assert(DungeonMap.from_dict(bad) == null)
	assert(loaded.set_chest_contents("planned", [item.item_id, "gold"], 13, false, true))
	assert(not DungeonRewardSourceOrigin.is_replaceable(chest) and chest.properties.has(DungeonRewardPayload.INSTANCES_KEY))
	assert(loaded.set_chest_contents("planned", [item.item_id], 13, false, true, {item.item_id: 2}))
	assert(not chest.properties.has(DungeonRewardPayload.INSTANCES_KEY))


func _entity(map: DungeonMap, id: String) -> Dictionary:
	for entity in map.entities:
		if entity.id == id:
			return entity
	return {}


func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))


func _on_confirmed(_state: Dictionary, _parameters: DungeonTreasureParameters, _draft: Dictionary, _replace: bool) -> void:
	_confirmations += 1

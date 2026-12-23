extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DungeonTrapGenerationService.prepare()
	_test_map()
	_test_session_boundary()
	_test_replacement()
	await _test_editor_history()
	print("Dungeon trap origin: OK")
	quit()


func _entity(map: DungeonMap, id: String) -> Dictionary:
	for entity in map.entities:
		if entity.id == id:
			return entity
	return {}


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
	assert(map.place_entity("player_spawn", 1, 5, {}, "spawn"))
	assert(map.place_entity("stairs_down", 62, 5, {}, "exit"))
	assert(map.place_entity("trap", 17, 5, {"trap_id": "spikes"}, "author_trap"))
	assert(map.attach_door_trap("door_26", "door_crossbow"))
	return map


func _test_map() -> void:
	var map := _map()
	assert(DungeonTrapOrigin.of(_entity(map, "author_trap")) == DungeonTrapOrigin.AUTHOR)
	assert(DungeonTrapOrigin.of(_entity(map, "door_26")) == DungeonTrapOrigin.AUTHOR)
	assert(DungeonTrapOrigin.of(_entity(map, "door_14")) == "")
	assert(DungeonTrapOrigin.of({"type": "trap", "properties": {}}) == DungeonTrapOrigin.AUTHOR)
	assert(DungeonTrapOrigin.of({"type": SlidingPlates.TRIGGER, "properties": {DungeonTrapOrigin.KEY: DungeonTrapOrigin.EDITOR}}) == DungeonTrapOrigin.AUTHOR)
	assert(map.place_generated_floor_trap("spikes", Vector2i(19, 5), "generated"))
	assert(map.place_generated_floor_trap("spikes", Vector2i(20, 5), "move"))
	assert(map.place_generated_floor_trap("spikes", Vector2i(22, 5), "configure"))
	assert(not map.place_generated_floor_trap("unknown", Vector2i(23, 5), "unknown"))
	assert(not map.place_generated_floor_trap("door_crossbow", Vector2i(23, 5), "wrong_kind"))
	assert(not map.place_generated_floor_trap("spikes", Vector2i(14, 5), "occupied"))
	assert(not map.place_generated_floor_trap("spikes", Vector2i(23, 5), "generated"))
	assert(map.attach_door_trap("door_14", "door_crossbow", DungeonTrapOrigin.EDITOR))
	assert(map.attach_door_trap("door_38", "door_crossbow", DungeonTrapOrigin.EDITOR))
	assert(map.attach_door_trap("door_50", "door_crossbow", DungeonTrapOrigin.EDITOR))
	assert(map.attach_door_trap("door_60", "door_crossbow", DungeonTrapOrigin.EDITOR))
	assert(not map.attach_door_trap("door_14", "door_crossbow", DungeonTrapOrigin.EDITOR))
	assert(not map.set_trap_configuration("generated", TrapCatalog.settings(_entity(map, "generated"))))
	assert(not map.move_existing("trap", "generated", Vector2i(19, 5), Vector2i(19, 4)))
	assert(DungeonTrapOrigin.is_replaceable(_entity(map, "generated")))
	assert(map.move_existing("trap", "move", Vector2i(20, 5), Vector2i(23, 5)))
	assert(map.set_trap_configuration("configure", {"hidden": false}))
	assert(map.set_door_trap_message("door_38", "Западня"))
	assert(map.set_trap_configuration("door_50", {"hidden": false}))
	assert(map.move_existing("door", "door_60", Vector2i(60, 5), Vector2i(59, 5)))
	for id in ["move", "configure", "door_38", "door_50", "door_60"]:
		assert(DungeonTrapOrigin.of(_entity(map, id)) == DungeonTrapOrigin.AUTHOR, id)
	assert(map.set_door_lock("door_14", "key_red"))
	assert(map.set_message_at(14, 5, "Сообщение двери"))
	assert(DungeonTrapOrigin.is_replaceable(_entity(map, "door_14")))
	assert(not _entity(map, "door_14").properties.has(DungeonTrapOrigin.KEY))
	assert(_entity(map, "door_14").properties.trap[DungeonTrapOrigin.KEY] == DungeonTrapOrigin.EDITOR)
	var original := JSON.stringify(map.to_dict())
	var loaded := DungeonMap.from_dict(JSON.parse_string(original))
	assert(loaded != null and JSON.stringify(loaded.to_dict()) == original)
	var copy := loaded.copy_for_population()
	assert(copy.remove_editor_traps() == {"floor_ids": ["generated"], "door_ids": ["door_14"]})
	assert(copy.remove_editor_traps() == {"floor_ids": [], "door_ids": []})
	assert(not copy.has_entity_id("generated") and copy.entities_at(19, 5).is_empty())
	assert(copy.has_entity_id("door_14") and DungeonMap.door_trap_id(_entity(copy, "door_14")).is_empty())
	assert(LockCatalog.required_key(_entity(copy, "door_14")) == "key_red")
	assert(copy.message_at(14, 5) == loaded.message_at(14, 5))
	for id in ["author_trap", "door_26", "move", "configure", "door_38", "door_50", "door_60"]:
		assert(_entity(copy, id) == _entity(loaded, id))
	assert(JSON.stringify(loaded.to_dict()) == original)
	var unknown := loaded.to_dict().duplicate(true)
	for entity in unknown.entities:
		if entity.id == "generated":
			entity.properties[DungeonTrapOrigin.KEY] = "unknown_future_origin"
	var safe := DungeonMap.from_dict(unknown)
	assert(safe != null and not DungeonTrapOrigin.is_replaceable(_entity(safe, "generated")))


func _test_session_boundary() -> void:
	var map := _map()
	var data := map.to_dict().duplicate(true)
	var temporary := {"id": "temporary", "type": "trap", "x": 23, "y": 5, "properties": DungeonTrapOrigin.properties_for("spikes", DungeonTrapOrigin.SESSION)}
	data.entities.append(temporary)
	assert(DungeonMap.from_dict(data) == null)
	for entity in data.entities:
		if entity.id == "door_14":
			entity.properties["trap"] = DungeonTrapOrigin.properties_for("door_crossbow", DungeonTrapOrigin.SESSION)
			assert(DungeonTrapOrigin.of(entity) == DungeonTrapOrigin.SESSION)
			assert(not DungeonTrapOrigin.is_replaceable(entity))
	assert(DungeonTrapOrigin.of(temporary) == DungeonTrapOrigin.SESSION)
	assert(not DungeonTrapOrigin.is_replaceable(temporary))
	assert(DungeonMap.from_dict(data) == null)
	var door_only := data.duplicate(true)
	door_only.entities.pop_back()
	assert(DungeonMap.from_dict(door_only) == null)
	assert(not map.attach_door_trap("door_14", "door_crossbow", DungeonTrapOrigin.SESSION))
	var copy := map.copy_for_population()
	copy.entities = data.entities
	assert(copy.to_dict() == map.to_dict())
	assert(data.entities.back() == temporary)
	assert(DungeonTrapOrigin.of(_entity(copy, "door_14")) == "")
	_entity(copy, "door_14").properties["trap"] = DungeonTrapOrigin.properties_for("door_crossbow", DungeonTrapOrigin.SESSION)
	assert(copy.to_dict() == map.to_dict())


func _test_replacement() -> void:
	var map := _map()
	assert(map.place_generated_floor_trap("spikes", Vector2i(19, 5), "auto_floor"))
	assert(map.place_generated_floor_trap("spikes", Vector2i(23, 5), "protected"))
	assert(map.set_trap_configuration("protected", {"hidden": false}))
	assert(map.attach_door_trap("door_14", "door_crossbow", DungeonTrapOrigin.EDITOR))
	var original := JSON.stringify(map.to_dict())
	var params := DungeonTrapParameters.prepare("sapper_nightmare", {"density": 1.0, "max_traps": 10, "entrance_protection_distance": 2}).parameters as DungeonTrapParameters
	var add := DungeonTrapGenerationService.generate(map, params, 42)
	var replace := DungeonTrapGenerationService.generate(map, params, 42, null, DungeonHeroForecast.PROFILE, [], [], null, true)
	assert(add.ok and replace.ok, str([add.get("error"), replace.get("error")]))
	assert(add.draft.budget.existing_count == 5 and replace.draft.budget.existing_count == 3)
	assert(add.draft.replace_floor_ids.is_empty() and add.draft.replace_door_ids.is_empty())
	assert(replace.draft.replace_floor_ids == ["auto_floor"] and replace.draft.replace_door_ids == ["door_14"])
	assert(DungeonTrapGenerationService.validate_draft(map, params, replace.draft, null, DungeonHeroForecast.PROFILE, [], [], null, true).ok)
	assert(not DungeonTrapGenerationService.validate_draft(map, params, replace.draft).ok)
	var forged: Dictionary = replace.draft.duplicate(true)
	forged.replace_floor_ids.append("author_trap")
	assert(not DungeonTrapGenerationService.validate_draft(map, params, forged, null, DungeonHeroForecast.PROFILE, [], [], null, true).ok)
	assert(JSON.stringify(map.to_dict()) == original)
	var after := map.copy_for_population()
	assert(after.remove_editor_traps() == {"floor_ids": replace.draft.replace_floor_ids, "door_ids": replace.draft.replace_door_ids})
	for placement in replace.draft.floor_traps:
		assert(after.place_generated_floor_trap(placement.trap_id, placement.cell, placement.id))
		assert(DungeonTrapOrigin.is_replaceable(_entity(after, placement.id)))
	for placement in replace.draft.door_traps:
		assert(after.attach_door_trap(placement.door_id, placement.trap_id, DungeonTrapOrigin.EDITOR))
		assert(DungeonTrapOrigin.is_replaceable(_entity(after, placement.door_id)))
	for id in ["author_trap", "door_26", "protected"]:
		assert(_entity(after, id) == _entity(map, id))
	var disabled := DungeonTrapParameters.prepare("sapper_nightmare", {"enabled": false}).parameters as DungeonTrapParameters
	var empty := DungeonTrapGenerationService.generate(map, disabled, 42, null, DungeonHeroForecast.PROFILE, [], [], null, true)
	assert(empty.ok and empty.draft.placed_count == 0 and empty.draft.replace_floor_ids.is_empty() and empty.draft.replace_door_ids.is_empty())
	assert(map.set_trap_configuration("auto_floor", {"hidden": false}))
	assert(DungeonTrapGenerationService.validate_draft(map, params, replace.draft, null, DungeonHeroForecast.PROFILE, [], [], null, true).error == "stale_map")
	print("Addition: ", add.draft.placed_count, "; replacement: ", replace.draft.placed_count)


func _test_editor_history() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var map := _map()
	assert(map.place_generated_floor_trap("spikes", Vector2i(19, 5), "generated"))
	assert(map.attach_door_trap("door_14", "door_crossbow", DungeonTrapOrigin.EDITOR))
	editor.call("_set_map", map)
	await process_frame
	editor.call("_on_trap_configuration_changed", "generated", {"hidden": false})
	assert(DungeonTrapOrigin.of(_entity(map, "generated")) == DungeonTrapOrigin.AUTHOR)
	editor.call("_undo_edit")
	assert(DungeonTrapOrigin.is_replaceable(_entity(map, "generated")))
	editor.call("_redo_edit")
	assert(DungeonTrapOrigin.of(_entity(map, "generated")) == DungeonTrapOrigin.AUTHOR)
	editor.call("_on_door_configuration_changed", "door_14", LockCatalog.UNLOCKED, "Авторская западня", false, {"hidden": false})
	assert(DungeonTrapOrigin.of(_entity(map, "door_14")) == DungeonTrapOrigin.AUTHOR)
	editor.call("_undo_edit")
	assert(DungeonTrapOrigin.is_replaceable(_entity(map, "door_14")))
	editor.call("_redo_edit")
	assert(DungeonMap.door_trap_message(_entity(map, "door_14")) == "Авторская западня")
	var export_path: String = storage.directory.path_join("export.json")
	editor.call("_export_to_path", export_path)
	assert(FileAccess.file_exists(export_path))
	var loaded: DungeonMap = editor.call("_read_map", export_path)
	assert(loaded != null and loaded.to_dict() == map.to_dict())
	editor.queue_free()
	await process_frame
	storage.cleanup()

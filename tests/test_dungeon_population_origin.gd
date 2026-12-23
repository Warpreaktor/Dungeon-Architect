extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _monster_at(dungeon: DungeonMap, cell: Vector2i) -> Dictionary:
	for entity in dungeon.entities_at(cell.x, cell.y):
		if entity["type"] == "monster":
			return entity
	return {}


func _roundtrip(dungeon: DungeonMap) -> DungeonMap:
	return DungeonMap.from_dict(JSON.parse_string(JSON.stringify(dungeon.to_dict())))


func _map(id: String) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(12, 12)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 1, 1))
	return dungeon


func _test_map() -> void:
	var dungeon := _map("population_origin")
	assert(dungeon.place_entity("monster", 2, 2, {"monster_id": "skeleton"}, "manual"))
	var old_json := JSON.stringify(dungeon.to_dict())
	var old_signature := ProgressSnapshotCodec.map_signature(dungeon)
	var legacy := _roundtrip(dungeon)
	assert(legacy != null and JSON.stringify(legacy.to_dict()) == old_json)
	assert(ProgressSnapshotCodec.map_signature(legacy) == old_signature)
	assert(MonsterPopulationOrigin.of(_monster_at(legacy, Vector2i(2, 2))) == MonsterPopulationOrigin.AUTHOR)
	assert(not _monster_at(legacy, Vector2i(2, 2))["properties"].has(MonsterPopulationOrigin.KEY))
	assert(dungeon.place_population_monster(["skeleton", "hunter"], Vector2i(3, 3), "automatic"))
	var automatic := _monster_at(dungeon, Vector2i(3, 3))
	assert(MonsterPopulationOrigin.is_replaceable(automatic))
	assert(DungeonMap.monster_party_ids(automatic) == ["skeleton", "hunter"])
	assert(DungeonMap.monster_loot_is_random(automatic))
	assert(not dungeon.place_population_monster(["skeleton"], Vector2i(4, 4), "manual"))
	assert(not dungeon.place_population_monster(["unknown"], Vector2i(4, 4)))
	assert(not dungeon.place_population_monster(["rabbit_cadaver"], Vector2i(4, 4)))
	assert(not dungeon.place_population_monster(["kadavr", "skeleton"], Vector2i(4, 4)))
	assert(not dungeon.place_population_monster(["skeleton"], Vector2i(0, 0)))
	assert(not dungeon.place_population_monster(["skeleton"], Vector2i(1, 1)))
	assert(not dungeon.place_population_monster(["skeleton"], Vector2i(3, 3)))
	assert(not dungeon.move_existing("monster", "automatic", Vector2i(3, 3), Vector2i(3, 3)))
	assert(not dungeon.move_existing("monster", "automatic", Vector2i(3, 3), Vector2i(0, 0)))
	assert(not dungeon.set_monster_party("automatic", ["skeleton", "hunter"]))
	assert(not dungeon.set_monster_type("automatic", "unknown"))
	assert(not dungeon.set_monster_loot("automatic", [], 5, true))
	assert(not dungeon.set_loot_level("automatic", 1))
	assert(MonsterPopulationOrigin.is_replaceable(automatic))
	var restored := _roundtrip(dungeon)
	assert(restored != null and restored.to_dict() == dungeon.to_dict())
	assert(MonsterPopulationOrigin.is_replaceable(_monster_at(restored, Vector2i(3, 3))))
	assert(dungeon.move_existing("monster", "automatic", Vector2i(3, 3), Vector2i(4, 4)))
	assert(automatic["id"] == "automatic" and not MonsterPopulationOrigin.is_replaceable(automatic))
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(5, 5), "type_edit"))
	assert(dungeon.set_monster_type("type_edit", "hunter"))
	assert(MonsterPopulationOrigin.of(_monster_at(dungeon, Vector2i(5, 5))) == MonsterPopulationOrigin.AUTHOR)
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(6, 6), "loot_edit"))
	assert(dungeon.set_monster_loot("loot_edit", ["gold"], 9))
	assert(not MonsterPopulationOrigin.is_replaceable(_monster_at(dungeon, Vector2i(6, 6))))
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(7, 7), "level_edit"))
	assert(dungeon.set_loot_level("level_edit", 2))
	assert(not MonsterPopulationOrigin.is_replaceable(_monster_at(dungeon, Vector2i(7, 7))))
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(8, 8), "message_edit"))
	assert(dungeon.set_message_at(8, 8, "Страж сокровищ"))
	assert(not MonsterPopulationOrigin.is_replaceable(_monster_at(dungeon, Vector2i(8, 8))))
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(9, 9)))
	assert(MonsterPopulationOrigin.is_replaceable(_monster_at(dungeon, Vector2i(9, 9))))
	assert(JSON.parse_string(JSON.stringify(_roundtrip(dungeon).to_dict())) == JSON.parse_string(JSON.stringify(dungeon.to_dict())))
	var unknown := dungeon.to_dict().duplicate(true)
	for entity in unknown["entities"]:
		if entity["id"] == "manual":
			entity["properties"][MonsterPopulationOrigin.KEY] = "unknown_future_origin"
	var safe := DungeonMap.from_dict(unknown)
	assert(safe != null and not MonsterPopulationOrigin.is_replaceable(_monster_at(safe, Vector2i(2, 2))))
	assert(_monster_at(safe, Vector2i(2, 2))["properties"][MonsterPopulationOrigin.KEY] == "unknown_future_origin")
	var rng_seed := 12345
	seed(rng_seed)
	var reserved := "ent_%08x" % randi()
	assert(dungeon.place_entity("chest", 10, 10, {}, reserved))
	seed(rng_seed)
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(9, 10)))
	assert(_monster_at(dungeon, Vector2i(9, 10))["id"] != reserved)
	var ids := {}
	for entity in dungeon.entities:
		assert(not ids.has(entity["id"]))
		ids[entity["id"]] = true


func _test_session() -> void:
	var dungeon := _map("population_session_first")
	assert(dungeon.place_entity("monster", 3, 3, {"monster_id": "skeleton"}, "population_session_0"))
	assert(dungeon.place_population_monster(["hunter"], Vector2i(4, 4), "editor_spawn"))
	var initial := JSON.stringify(dungeon.to_dict())
	var session := GameSession.start_for(dungeon)
	var other := GameSession.start_for(dungeon)
	assert(session != null and other != null)
	assert(session.population_instances(dungeon.map_id).is_empty())
	assert(session._stage_population_monster(["skeleton"], Vector2i(3, 3)).is_empty())
	assert(session._stage_population_monster(["skeleton"], Vector2i(0, 0)).is_empty())
	var first := session._stage_population_monster(["skeleton"], Vector2i(5, 5))
	assert(first["id"] != "population_session_0" and not dungeon.has_entity_id(first["id"]))
	assert(MonsterPopulationOrigin.of(first) == MonsterPopulationOrigin.SESSION)
	assert(not MonsterPopulationOrigin.is_replaceable(first))
	assert(session._stage_population_monster(["skeleton"], Vector2i(5, 5)).is_empty())
	var second := session._stage_population_monster(["skeleton", "hunter"], Vector2i(6, 6))
	assert(second["id"] != first["id"] and DungeonMap.monster_party_ids(second) == ["skeleton", "hunter"])
	assert(other.population_instances(dungeon.map_id).is_empty())
	var detached := session.population_instances(dungeon.map_id)
	assert(detached.size() == 2)
	detached[first["id"]]["properties"].clear()
	assert(MonsterPopulationOrigin.of(session.population_instances(dungeon.map_id)[first["id"]]) == MonsterPopulationOrigin.SESSION)
	var next := _map("population_session_second")
	assert(session.enter_map(next))
	assert(session.population_instances(next.map_id).is_empty())
	assert(not session._stage_population_monster(["hunter"], Vector2i(5, 5)).is_empty())
	assert(session.population_instances(next.map_id).size() == 1)
	assert(session.enter_map(dungeon))
	assert(session.population_instances(dungeon.map_id).size() == 2)
	assert(JSON.stringify(dungeon.to_dict()) == initial)
	var invalid := dungeon.to_dict().duplicate(true)
	invalid["entities"].append(first)
	assert(DungeonMap.from_dict(invalid) == null)
	var copy := _roundtrip(dungeon)
	copy.entities = invalid["entities"]
	assert(JSON.stringify(copy.to_dict()) == initial)
	# Обычные и сохранённые редакторские монстры проходят прежний цикл сохранения игры.
	var saved: Variant = JSON.parse_string(JSON.stringify(other.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(saved, {dungeon.map_id: dungeon})
	assert(restored != null and restored.monster_movement_state("editor_spawn") != null)
	assert(MonsterPopulationOrigin.is_replaceable(_monster_at(dungeon, Vector2i(4, 4))))


func _run() -> void:
	_test_map()
	_test_session()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var dungeon := _map("population_history")
	assert(dungeon.place_population_monster(["skeleton"], Vector2i(4, 4), "automatic"))
	editor.call("_set_map", dungeon)
	await process_frame
	var canvas: DungeonCanvas = editor.get("_canvas")
	editor.call("_set_tool", "hand")
	canvas._select_at(Vector2i(4, 4))
	var target := Vector2i(5, 5)
	var point := canvas.camera_offset + (Vector2(target) + Vector2(0.5, 0.5)) * DungeonCanvas.TILE_SIZE * canvas.zoom
	canvas._hand_tap(point, false)
	assert(editor.get("_undo_stack").size() == 1)
	assert(MonsterPopulationOrigin.of(_monster_at(dungeon, target)) == MonsterPopulationOrigin.AUTHOR)
	editor.call("_undo_edit")
	assert(MonsterPopulationOrigin.is_replaceable(_monster_at(dungeon, Vector2i(4, 4))))
	assert(_monster_at(dungeon, Vector2i(4, 4))["id"] == "automatic")
	editor.call("_redo_edit")
	assert(MonsterPopulationOrigin.of(_monster_at(dungeon, target)) == MonsterPopulationOrigin.AUTHOR)
	editor.call("_undo_edit")
	editor.call("_on_monster_configuration_changed", "automatic", ["hunter"] as Array[String], [] as Array[String], 5, true, false, {}, 1)
	assert(MonsterPopulationOrigin.of(_monster_at(dungeon, Vector2i(4, 4))) == MonsterPopulationOrigin.AUTHOR)
	assert(DungeonMap.monster_party_ids(_monster_at(dungeon, Vector2i(4, 4))) == ["hunter"])
	editor.call("_undo_edit")
	assert(MonsterPopulationOrigin.is_replaceable(_monster_at(dungeon, Vector2i(4, 4))))
	assert(DungeonMap.monster_party_ids(_monster_at(dungeon, Vector2i(4, 4))) == ["skeleton"])
	var save_path: String = editor.call("_current_map_save_path")
	assert(MonsterPopulationOrigin.is_replaceable(_monster_at(editor.call("_read_map", save_path), Vector2i(4, 4))))
	var export_path: String = storage.directory.path_join("export.json")
	editor.call("_export_to_path", export_path)
	assert(FileAccess.file_exists(export_path))
	editor.call("_load_from_path_confirmed", export_path)
	var loaded: DungeonMap = editor.get("map_data")
	assert(loaded != dungeon and loaded.to_dict() == dungeon.to_dict())
	assert(MonsterPopulationOrigin.is_replaceable(_monster_at(loaded, Vector2i(4, 4))))
	editor.queue_free()
	await process_frame
	storage.cleanup()
	print("Dungeon population origin: OK")
	quit()

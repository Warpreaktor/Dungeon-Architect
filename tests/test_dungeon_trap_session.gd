extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _rng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _map(id: String) -> DungeonMap:
	var map := DungeonMap.create_blank(64, 18)
	map.map_id = id
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 63):
		map.set_terrain(x, 5, "floor")
	for x in [9, 21, 33, 45, 57]:
		for y in range(6, 14):
			map.set_terrain(x, y, "floor")
		map.set_terrain(x + 1, 13, "floor")
	for x in [14, 26, 38, 50, 60]:
		assert(map.place_entity("door", x, 5, {"lock_id": LockCatalog.UNLOCKED}, "door_%d" % x))
	assert(map.place_entity("player_spawn", 1, 5, {}, "spawn"))
	assert(map.place_entity("stairs_down", 62, 5, {}, "exit"))
	assert(map.place_entity("trap", 17, 5, {"trap_id": "spikes"}, "author_trap"))
	assert(map.attach_door_trap("door_26", "door_crossbow"))
	assert(map.place_generated_floor_trap("spikes", Vector2i(23, 5), "editor_trap"))
	assert(map.attach_door_trap("door_14", "door_crossbow", DungeonTrapOrigin.EDITOR))
	assert(map.place_entity("chest", 10, 13, {}, "author_chest"))
	return map


func _parameters(overrides: Dictionary = {}) -> DungeonTrapParameters:
	var settings := {"density": 1.0, "danger_budget_multiplier": 5.0, "max_traps": 16, "entrance_protection_distance": 2, "trap_min_distance": 2, "door_guard_probability": 1.0, "distribution_id": "uniform"}
	settings.merge(overrides, true)
	var prepared := DungeonTrapParameters.prepare("sapper_nightmare", settings)
	assert(prepared.ok)
	return prepared.parameters


func _entity(map: DungeonMap, id: String) -> Dictionary:
	for entity: Dictionary in map.entities:
		if entity.id == id:
			return entity
	return {}


func _test_configuration() -> void:
	var map := _map("trap_config")
	assert(not map.random_trap_configuration().enabled)
	assert(map.random_trap_configuration().parameters != null)
	assert(not map.metadata.has(DungeonTrapConfiguration.METADATA_KEY))
	var parameters := _parameters({"max_traps": 8})
	assert(map.set_random_trap_configuration(true, parameters))
	assert(not map.set_random_trap_configuration(true, parameters))
	assert(not map.set_random_trap_configuration(false, null))
	var reloaded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(map.to_dict())))
	assert(reloaded != null and reloaded.random_trap_configuration().enabled)
	assert(reloaded.random_trap_configuration().parameters.to_dict() == parameters.to_dict())
	assert(not reloaded.random_population_configuration().enabled and not reloaded.random_treasure_configuration().enabled)
	reloaded.metadata[DungeonTrapConfiguration.METADATA_KEY] = {"enabled": true, "parameters": {}}
	assert(not reloaded.random_trap_configuration().enabled)


func _test_pipeline() -> void:
	var map := _map("trap_pipeline")
	var population := DungeonPopulationParameters.prepare("rustles", {"density": 1.0, "max_monsters": 2, "monster_weights": {"skeleton": 1.0}})
	assert(population.ok and map.set_random_population_configuration(true, population.parameters))
	var treasure := DungeonTreasureParameters.prepare("treasury", {"source_density": 0.15, "max_sources": 5, "budget_multiplier": 8.0})
	assert(treasure.ok and map.set_random_treasure_configuration(true, treasure.parameters, "uniform", ["chest"]))
	var parameters := _parameters()
	assert(map.set_random_trap_configuration(false, parameters))
	var disabled := GameSession.start_for(map, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(disabled != null)
	var monsters := disabled.population_instances(map.map_id)
	var rewards := disabled.generated_reward_instances(map.map_id)
	assert(not monsters.is_empty() and not rewards.is_empty())
	assert(disabled.generated_trap_layout(map.map_id) == DungeonTrapSessionLayout.empty())
	assert(map.set_random_trap_configuration(true, parameters))
	var before := map.to_dict().duplicate(true)
	var rng := _rng(42)
	var rng_state := rng.state
	seed(1923)
	var global_random := randi()
	seed(1923)
	var active := GameSession.start_for(map, HeroCatalog.DEFAULT_HERO_ID, false, rng)
	assert(active != null)
	assert(rng.state == rng_state and randi() == global_random)
	assert(active.population_instances(map.map_id) == monsters)
	assert(active.generated_reward_instances(map.map_id) == rewards)
	var layout := active.generated_trap_layout(map.map_id)
	assert(layout.initialized and layout.has("seed"))
	assert(not layout.floor_traps.is_empty() or not layout.door_traps.is_empty(), str(layout))
	var actual_snapshot := DungeonFloorGenerationSnapshot.create(map, {"instances": monsters}, {"instances": rewards})
	var expected := DungeonTrapGenerationService.generate(actual_snapshot, parameters, int(layout.seed), active, DungeonHeroForecast.PROFILE, [active.player_pos])
	assert(expected.ok and DungeonTrapSessionLayout.from_draft(expected.draft, int(layout.seed)) == layout)
	for placement: Dictionary in layout.floor_traps + layout.door_traps:
		var id: String = placement.get("id", placement.get("door_id"))
		var entity := _entity(active.map_data, id)
		assert(DungeonTrapOrigin.of(entity) == DungeonTrapOrigin.SESSION)
		assert(active.entities_at(placement.x, placement.y).any(func(candidate: Dictionary) -> bool: return candidate.id == id))
		assert(not monsters.has(id) and not rewards.has(id))
	for id in ["author_trap", "door_26", "editor_trap", "door_14"]:
		assert(_entity(active.map_data, id) == _entity(map, id))
	assert(active.map_data != map and active.map_data.to_dict() == before and map.to_dict() == before)
	var repeated := GameSession.start_for(map, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(repeated.generated_trap_layout(map.map_id) == layout)
	var different := GameSession.start_for(map, HeroCatalog.DEFAULT_HERO_ID, false, _rng(43))
	assert(different.generated_trap_layout(map.map_id) != layout)
	var test_a := GameSession.start_for_party(map, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(100), true, null, -7)
	var test_b := GameSession.start_for_party(map, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(200), true, null, -7)
	assert(test_a != null and test_b != null and test_a.generated_trap_layout(map.map_id) == test_b.generated_trap_layout(map.map_id))
	assert(test_a.progress_snapshot().is_empty() and map.to_dict() == before)
	print("Combined layout: ", layout.floor_traps.size(), " floor, ", layout.door_traps.size(), " door; monsters: ", monsters.size(), ", rewards: ", rewards.size())


func _test_floor_layouts() -> void:
	var first := _map("traps_first")
	var second := _map("traps_next")
	var empty := _map("traps_empty")
	var legacy := _map("traps_legacy")
	assert(first.set_random_trap_configuration(true, _parameters({"trap_weights": {"spikes": 1.0}, "pattern_weights": {"corridor_single": 1.0}})))
	assert(second.set_random_trap_configuration(true, _parameters({"trap_weights": {"door_crossbow": 1.0}, "pattern_weights": {"door": 1.0}})))
	assert(empty.set_random_trap_configuration(true, _parameters({"max_traps": 0})))
	var session := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, _rng(61))
	assert(session != null)
	var first_layout := session.generated_trap_layout(first.map_id)
	assert(not first_layout.floor_traps.is_empty() and first_layout.door_traps.is_empty())
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	var before := session.progress_snapshot()
	assert(not session.enter_map(second, cancel) and session.progress_snapshot() == before)
	assert(session.known_map(second.map_id) == null and session.generated_trap_layout(second.map_id).is_empty())
	assert(session.enter_map(second))
	var second_layout := session.generated_trap_layout(second.map_id)
	assert(not second_layout.door_traps.is_empty() and second_layout.floor_traps.is_empty())
	assert(session.enter_map(empty))
	var empty_layout := session.generated_trap_layout(empty.map_id)
	assert(empty_layout.initialized and empty_layout.has("seed") and empty_layout.floor_traps.is_empty() and empty_layout.door_traps.is_empty())
	assert(session.enter_map(legacy))
	assert(session.generated_trap_layout(legacy.map_id) == DungeonTrapSessionLayout.empty())
	assert(session.enter_map(first))
	assert(session.generated_trap_layout(first.map_id) == first_layout)
	assert(session.enter_map(second) and session.generated_trap_layout(second.map_id) == second_layout)
	var maps := {first.map_id: first, second.map_id: second, empty.map_id: empty, legacy.map_id: legacy}
	var snapshot := session.progress_snapshot()
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), maps)
	assert(restored != null)
	assert(restored.generated_trap_layout(second.map_id) == second_layout)
	assert(restored.enter_map(first) and restored.generated_trap_layout(first.map_id) == first_layout)
	for placement: Dictionary in first_layout.floor_traps:
		assert(DungeonTrapOrigin.of(_entity(restored.map_data, placement.id)) == DungeonTrapOrigin.SESSION)
	assert(restored.enter_map(empty) and restored.generated_trap_layout(empty.map_id) == empty_layout)
	var invalid := snapshot.duplicate(true)
	invalid.floors[first.map_id].generated_traps.floor_traps[0].x = -1
	assert(GameSession.from_progress_snapshot(invalid, maps) == null)
	var older := snapshot.duplicate(true)
	older.version = ProgressSnapshotCodec.REWARD_FORMAT_VERSION
	for floor: Dictionary in older.floors.values():
		floor.erase("generated_traps")
	var old := GameSession.from_progress_snapshot(older, maps)
	assert(old != null and old.generated_trap_layout(first.map_id) == DungeonTrapSessionLayout.empty())
	assert(old.enter_map(first) and old.generated_trap_layout(first.map_id) == DungeonTrapSessionLayout.empty())
	print("Floor layouts: ", first_layout.floor_traps.size(), " floor, ", second_layout.door_traps.size(), " door")


func _test_panel() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var map := _map("trap_ui")
	editor._set_map(map)
	editor._open_settings()
	var panel: EditorTrapPanel = editor._trap_settings_panel
	assert(not panel._enabled.button_pressed and not panel._form.visible)
	assert(panel._profile.item_count == DungeonTrapCatalog.list_ids().size())
	panel._enabled.button_pressed = true
	panel._advanced.button_pressed = true
	panel._form._fields["max_traps"].get_line_edit().text = "3"
	DungeonPopulationSettingsForm.select_distribution(panel._form._distribution, "uniform")
	panel._apply()
	var configuration := map.random_trap_configuration()
	assert(configuration.enabled and configuration.parameters.to_dict().settings.max_traps == 3)
	assert(configuration.parameters.to_dict().settings.distribution_id == "uniform")
	assert(not map.random_population_configuration().enabled and not map.random_treasure_configuration().enabled)
	var saved: DungeonMap = editor._read_map(editor._current_map_save_path())
	assert(saved != null and saved.random_trap_configuration().parameters.to_dict() == configuration.parameters.to_dict())
	editor._settings_dialog.hide()
	editor._open_settings()
	assert(panel._enabled.button_pressed and not panel._form.visible)
	panel._enabled.button_pressed = false
	panel._apply()
	assert(not map.random_trap_configuration().enabled)
	editor.queue_free()
	await process_frame
	storage.cleanup()


func _run() -> void:
	DungeonTrapGenerationService.prepare()
	_test_configuration()
	_test_pipeline()
	_test_floor_layouts()
	await _test_panel()
	print("Dungeon trap session: OK")
	quit()

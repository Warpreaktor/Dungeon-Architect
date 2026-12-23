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
	assert(active.generation_report(map.map_id).is_empty())
	var report := test_a.generation_report(map.map_id)
	assert(report == test_b.generation_report(map.map_id))
	assert(report.run_seed == "-7" and report.entry == [1, 5])
	assert(report.stages.monsters.seed == "-7")
	assert(report.stages.monsters.placed_count == test_a.population_instances(map.map_id).size())
	assert(report.stages.rewards.details.placed_count == test_a.generated_reward_instances(map.map_id).size())
	var trap_stage: Dictionary = report.stages.traps
	var test_layout := test_a.generated_trap_layout(map.map_id)
	assert(trap_stage.seed == test_layout.seed and trap_stage.algorithm_version == test_layout.algorithm_version)
	assert(trap_stage.placed_count == test_layout.floor_traps.size() + test_layout.door_traps.size())
	assert(trap_stage.layout == test_layout)
	assert(trap_stage.details.eligible_cells > 0 and trap_stage.details.density >= 0.0 and trap_stage.details.density <= 1.0)
	assert(trap_stage.details.accepted_candidates == trap_stage.pattern_counts.values().reduce(func(a: int, b: int) -> int: return a + b, 0))
	assert(not trap_stage.details.routes.is_empty())
	assert(trap_stage.details.has("placement_rejections") and trap_stage.details.has("dangerous_approaches"))
	for route: Dictionary in trap_stage.details.routes:
		assert(route.combined_cost == route.combat_cost + route.trap_cost)
		assert(route.quiet_segment_lengths.all(func(length: int) -> bool: return length > 0))
	report.stages.traps.clear()
	assert(not test_a.generation_report(map.map_id).stages.traps.is_empty())
	var random_test := GameSession.start_for_party(map, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(101), true)
	assert(random_test != null)
	var replay_seed := int(random_test.generation_report(map.map_id).run_seed)
	var replay_test := GameSession.start_for_party(map, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(102), true, null, replay_seed)
	assert(replay_test != null)
	assert(random_test.population_instances(map.map_id) == replay_test.population_instances(map.map_id))
	assert(random_test.generated_reward_instances(map.map_id) == replay_test.generated_reward_instances(map.map_id))
	assert(random_test.generated_trap_layout(map.map_id) == replay_test.generated_trap_layout(map.map_id))
	assert(random_test.generation_report(map.map_id) == replay_test.generation_report(map.map_id))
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


func _roll_seed(definition: TrapDefinition, critical: bool) -> int:
	var rng := RandomNumberGenerator.new()
	for value in range(1000):
		rng.seed = value
		if (rng.randi_range(1, definition.check_die_sides) == 1) == critical:
			return value
	assert(false)
	return 0


func _approach_direction(session: GameSession, placement: Dictionary) -> Vector2i:
	var cell := Vector2i(placement.x, placement.y)
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var origin: Vector2i = cell - direction
		if session.can_enter(origin) and session.entities_at(origin.x, origin.y).is_empty():
			return direction
	return Vector2i.ZERO


func _approach(session: GameSession, placement: Dictionary) -> Vector2i:
	var direction := _approach_direction(session, placement)
	assert(direction != Vector2i.ZERO)
	session.player_pos = Vector2i(placement.x, placement.y) - direction
	return direction

func _test_runtime_lifecycle() -> void:
	var first := _map("trap_lifecycle_floor")
	var second := _map("trap_lifecycle_door")
	assert(first.set_random_trap_configuration(true, _parameters({"trap_weights": {"spikes": 1.0}, "pattern_weights": {"corridor_single": 1.0}, "trap_min_distance": 3})))
	assert(second.set_random_trap_configuration(true, _parameters({"trap_weights": {"door_crossbow": 1.0}, "pattern_weights": {"door": 1.0}})))
	var before_first := JSON.stringify(first.to_dict())
	var before_second := JSON.stringify(second.to_dict())
	var maps := {first.map_id: first, second.map_id: second}
	var session := GameSession.start_for_party(first, ["greb", "varg"], false, _rng(61))
	assert(session != null)
	var layout := session.generated_trap_layout(first.map_id)
	var accessible: Array[Dictionary] = []
	for placement: Dictionary in layout.floor_traps:
		if _approach_direction(session, placement) != Vector2i.ZERO:
			accessible.append(placement)
	assert(accessible.size() >= 4)
	var successful := accessible[0]
	var failed := accessible[1]
	var triggered := accessible[2]
	var discovered := accessible[3]
	var spike := TrapCatalog.definition("spikes")
	var first_member: HeroState = session.party[0]
	var second_member: HeroState = session.party[1]
	first_member.perception = 0
	second_member.perception = spike.detection_difficulty
	second_member.agility = spike.disarm_difficulty
	var entity := _entity(session.map_data, successful.id)
	var delta := _approach(session, successful)
	assert(not session.move_by(delta.x, delta.y) and session.last_move_detected_trap)
	assert(not session.is_trap_known_by(entity, first_member) and session.is_trap_known_by(entity, second_member))
	assert(not session.move_by(delta.x, delta.y) and session.has_pending_trap_choice())
	session.trap_random.seed = _roll_seed(spike, false)
	assert(not session.resolve_pending_trap_choice("disarm", 1))
	assert(session.trap_state(entity) == "disarmed")
	entity = _entity(session.map_data, failed.id)
	delta = _approach(session, failed)
	assert(not session.move_by(delta.x, delta.y) and session.last_move_detected_trap)
	assert(not session.move_by(delta.x, delta.y) and session.has_pending_trap_choice())
	session.trap_random.seed = _roll_seed(spike, true)
	assert(not session.resolve_pending_trap_choice("disarm", 1))
	assert(session.trap_state(entity) == "armed" and not session.can_disarm_trap(entity))
	assert(second_member.overworld_statuses.has(spike.overworld_status_id))
	entity = _entity(session.map_data, discovered.id)
	delta = _approach(session, discovered)
	assert(not session.move_by(delta.x, delta.y) and session.last_move_detected_trap)
	assert(session.trap_state(entity) == "armed" and session.can_disarm_trap(entity))
	entity = _entity(session.map_data, triggered.id)
	delta = _approach(session, triggered)
	second_member.perception = 0
	for member in session.party:
		member.agility = spike.avoidance_difficulty
	assert(session.move_by(delta.x, delta.y))
	assert(session.trap_state(entity) == "discharged")
	assert(session.enter_map(second))
	var door_layout := session.generated_trap_layout(second.map_id)
	assert(not door_layout.door_traps.is_empty())
	var door: Dictionary = door_layout.door_traps[0]
	entity = _entity(session.map_data, door.door_id)
	delta = _approach(session, door)
	assert(not session.move_by(delta.x, delta.y) and session.has_pending_door_trap())
	assert(session.resolve_pending_door_trap())
	assert(session.trap_state(entity) == "discharged" and session.is_entity_removed(entity))
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var store := ProgressSaveStore.new("user://trap_lifecycle_saves", "user://trap_lifecycle_campaigns")
	assert(store.save_game(session, maps), store.last_error)
	var restored := store.load_game(maps)
	assert(restored != null, store.last_error)
	assert(JSON.parse_string(JSON.stringify(restored.progress_snapshot())) == JSON.parse_string(JSON.stringify(snapshot)))
	assert(restored.generated_trap_layout(second.map_id) == door_layout)
	assert(restored.trap_state(_entity(restored.map_data, door.door_id)) == "discharged")
	assert(restored.is_entity_removed(_entity(restored.map_data, door.door_id)))
	assert(restored.enter_map(first))
	assert(restored.generated_trap_layout(first.map_id) == layout)
	entity = _entity(restored.map_data, successful.id)
	assert(restored.trap_state(entity) == "disarmed")
	assert(restored.is_trap_known_by(entity, restored.party[1]) and not restored.is_trap_known_by(entity, restored.party[0]))
	entity = _entity(restored.map_data, discovered.id)
	assert(restored.trap_state(entity) == "armed" and restored.can_disarm_trap(entity))
	assert(restored.is_trap_known_by(entity, restored.party[1]) and not restored.is_trap_known_by(entity, restored.party[0]))
	entity = _entity(restored.map_data, failed.id)
	assert(restored.trap_state(entity) == "armed" and not restored.can_disarm_trap(entity))
	delta = _approach(restored, failed)
	assert(not restored.move_by(delta.x, delta.y) and restored.has_pending_trap_choice())
	assert(not restored.resolve_pending_trap_choice("disarm", 1))
	assert(not restored.resolve_pending_trap_choice("cancel"))
	entity = _entity(restored.map_data, triggered.id)
	assert(restored.trap_state(entity) == "discharged")
	delta = _approach(restored, triggered)
	var random_state := restored.trap_random.state
	assert(restored.move_by(delta.x, delta.y) and restored.trap_random.state == random_state)
	assert(restored.enter_map(second))
	delta = _approach(restored, door)
	random_state = restored.trap_random.state
	assert(restored.move_by(delta.x, delta.y) and restored.trap_random.state == random_state)
	assert(restored.trap_state(_entity(restored.map_data, door.door_id)) == "discharged")
	assert(JSON.stringify(first.to_dict()) == before_first and JSON.stringify(second.to_dict()) == before_second)
	assert(JSON.stringify(restored.map_data.to_dict()) == before_second)
	DirAccess.remove_absolute("user://trap_lifecycle_saves/progress.json")
	DirAccess.remove_absolute("user://trap_lifecycle_saves")


func _test_saved_settings_and_migration() -> void:
	var map := _map("trap_saved_settings")
	assert(map.set_random_trap_configuration(true, _parameters({"trap_weights": {"spikes": 1.0, "door_crossbow": 1.0}})))
	var session := GameSession.start_for(map, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(session != null)
	var layout := session.generated_trap_layout(map.map_id)
	assert(not layout.floor_traps.is_empty())
	var snapshot := session.progress_snapshot()
	var maps := {map.map_id: map}
	var spike := TrapCatalog.definition("spikes")
	var hidden := spike.hidden_by_default
	var eligible := spike.generation_placement_supported
	spike.hidden_by_default = not hidden
	spike.generation_placement_supported = false
	var restored := GameSession.from_progress_snapshot(snapshot, maps)
	var settings_preserved := restored != null
	if restored != null:
		for placement: Dictionary in layout.floor_traps:
			settings_preserved = settings_preserved and TrapCatalog.settings(_entity(restored.map_data, placement.id)) == placement.settings
	spike.hidden_by_default = hidden
	spike.generation_placement_supported = eligible
	assert(settings_preserved and restored.generated_trap_layout(map.map_id) == layout)
	var old := snapshot.duplicate(true)
	old.version = ProgressSnapshotCodec.TRAP_FORMAT_VERSION
	for field in ["floor_traps", "door_traps"]:
		for placement: Dictionary in old.floors[map.map_id].generated_traps[field]:
			placement.erase("settings")
	var migrated := GameSession.from_progress_snapshot(old, maps)
	assert(migrated != null and migrated.generated_trap_layout(map.map_id) == layout)
	assert(migrated.progress_snapshot() == snapshot)
	old.version = ProgressSnapshotCodec.FORMAT_VERSION
	assert(GameSession.from_progress_snapshot(old, maps) == null)
	var invalid := snapshot.duplicate(true)
	invalid.floors[map.map_id].generated_traps.floor_traps[0].settings.hidden = "false"
	assert(GameSession.from_progress_snapshot(invalid, maps) == null)
	assert(map.set_random_trap_configuration(false, _parameters()))
	assert(GameSession.from_progress_snapshot(snapshot, maps).generated_trap_layout(map.map_id) == layout)


func _test_shifted_layout() -> void:
	var map := _map("trap_shifted_layout")
	assert(map.place_entity(SlidingPlates.TRIGGER, 9, 10, {}, "plates"))
	var slab_cell := Vector2i(5, 5)
	var adjacent_wall := slab_cell + Vector2i.DOWN
	assert(map.narrow_passage_axis(slab_cell) == Vector2i.RIGHT)
	for operation in SlidingPlates.MARK_CYCLE:
		assert(map.cycle_sliding_plates_mark(adjacent_wall).is_empty())
		if map.sliding_plates_marks()[0].operation == SlidingPlates.TOGGLE:
			break
	assert(not map.sliding_plates_reserves(slab_cell))
	var session := GameSession.start_for(map, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(session != null)
	assert(not session.switch_sliding_plates("plates").is_empty())
	assert(session.map_data.narrow_passage_axis(slab_cell) == Vector2i.ZERO)
	var snapshot := session.progress_snapshot()
	var layout := DungeonTrapSessionLayout.from_draft({"floor_traps": [{"id": "saved_slab", "trap_id": "stone_slab", "cell": slab_cell}]}, 42)
	snapshot.floors[map.map_id].generated_traps = layout
	var restored := GameSession.from_progress_snapshot(snapshot, {map.map_id: map})
	assert(restored != null and restored.map_data.sliding_plates_is_shifted())
	assert(restored.generated_trap_layout(map.map_id) == layout)
	assert(DungeonTrapOrigin.of(_entity(restored.map_data, "saved_slab")) == DungeonTrapOrigin.SESSION)
	assert(not restored.switch_sliding_plates("plates").is_empty())
	assert(restored.map_data.narrow_passage_axis(slab_cell) == Vector2i.RIGHT)
	assert(DungeonTrapOrigin.of(_entity(restored.map_data, "saved_slab")) == DungeonTrapOrigin.SESSION)


func _test_legacy_secret_layout() -> void:
	var map := _map("trap_legacy_secret_layout")
	assert(map.place_entity("door", 9, 8, {"secret": true}, "secret"))
	assert(map.place_entity("trap", 9, 12, {"trap_id": "spikes"}, "author_secret_trap"))
	var session := GameSession.start_for(map, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(session != null)
	var snapshot := session.progress_snapshot()
	var layout := DungeonTrapSessionLayout.from_draft({"floor_traps": [{"id": "saved_secret_trap", "trap_id": "spikes", "cell": Vector2i(9, 11)}]}, 42)
	layout.algorithm_version = 2
	snapshot.floors[map.map_id].generated_traps = layout
	var restored := GameSession.from_progress_snapshot(snapshot, {map.map_id: map})
	assert(restored != null and restored.generated_trap_layout(map.map_id) == layout)
	assert(DungeonTrapOrigin.of(_entity(restored.map_data, "saved_secret_trap")) == DungeonTrapOrigin.SESSION)
	assert(_entity(restored.map_data, "author_secret_trap") == _entity(map, "author_secret_trap"))
	var geometry := DungeonTrapGeometry.analyze(map, _parameters())
	assert(geometry.is_secret_only(Vector2i(9, 11)) and not geometry.can_place("spikes", Vector2i(9, 11)))


func _test_panel() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var map := _map("trap_ui")
	editor._set_map(map)
	assert(editor._trap_settings_panel == null)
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
	var before := map.to_dict().duplicate(true)
	var path: String = editor._current_map_save_path()
	var saved_bytes := FileAccess.get_file_as_bytes(path)
	editor._test_hero_panel._population_seed.text = "42"
	editor._start_play_mode()
	assert(editor.game_session != null)
	var report: Dictionary = editor.game_session.generation_report(map.map_id)
	assert(report.run_seed == "42" and report.stages.traps.status == "ok")
	assert(editor._log_console.get_parsed_text().contains("Плотность"))
	assert(editor._log_console.get_parsed_text().contains("quiet_segment_lengths"))
	editor._stop_play_mode(false)
	assert(map.to_dict() == before and FileAccess.get_file_as_bytes(path) == saved_bytes)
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
	_test_runtime_lifecycle()
	_test_saved_settings_and_migration()
	_test_shifted_layout()
	_test_legacy_secret_layout()
	await _test_panel()
	print("Dungeon trap session: OK")
	quit()

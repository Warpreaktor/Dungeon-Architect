extends SceneTree


class CancelDuringGeneration extends GenerationCancellation:
	var checks := 0

	func is_cancelled() -> bool:
		checks += 1
		return checks > 20 or super.is_cancelled()


func _initialize() -> void:
	_test_first_entry()
	_test_mixed_tier_population()
	_test_cancel_and_empty()
	_test_saved_floor()
	_test_legacy_and_test_mode()
	print("Dungeon population session: OK")
	quit()


func _map(id: String, enabled: bool = true, limit: int = 12) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(17, 17)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	var prepared := DungeonPopulationParameters.prepare("inferno", {"density": 1.0, "encounter_density": -1.0, "max_monsters": limit, "entrance_protection_distance": 3, "encounter_min_distance": 2, "group_probability": 1.0, "max_group_size": 2, "monster_weights": {"hunter": 1.0}})
	assert(prepared["ok"])
	dungeon.metadata[DungeonPopulationConfiguration.METADATA_KEY] = DungeonPopulationConfiguration.encode(enabled, prepared["parameters"])
	return dungeon


func _rng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _test_first_entry() -> void:
	var first := _map("population_entry")
	assert(first.place_entity("monster", 4, 4, {"monster_id": "skeleton"}, "author"))
	assert(first.place_population_monster(["hunter", "hunter"], Vector2i(8, 8), "editor"))
	assert(first.place_entity("chest", 3, 3, {}, "chest"))
	var before := first.to_dict().duplicate(true)
	var rng := _rng(42)
	var rng_state := rng.state
	seed(245)
	var expected_random := randi()
	seed(245)
	var session := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, rng)
	assert(session != null)
	assert(rng.state == rng_state and randi() == expected_random)
	var population := session.population_instances(first.map_id)
	assert(not population.is_empty())
	assert(session.monster_entities().size() == population.size() + 2)
	var count := 3
	var first_id: String = population.keys()[0]
	for entity: Dictionary in population.values():
		var cell := Vector2i(entity["x"], entity["y"])
		var id: String = entity["id"]
		assert(MonsterPopulationOrigin.of(entity) == MonsterPopulationOrigin.SESSION)
		assert(not first.has_entity_id(id) and first.can_place_population_monster_at(cell))
		assert(absi(cell.x - 1) + absi(cell.y - 1) > 3)
		assert(session.monster_movement_state(id).current_cell == cell)
		assert(session.entities_at(cell.x, cell.y).any(func(e: Dictionary) -> bool: return e["id"] == id))
		var party := DungeonMap.monster_party_ids(entity)
		assert(party.size() <= 2 and party.all(func(member: String) -> bool: return member == "hunter"))
		count += party.size()
	assert(count == 12)
	assert(first.to_dict() == before and session.map_data.to_dict() == before)
	var repeated := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(repeated.population_instances(first.map_id) == population)
	var different := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, _rng(43))
	assert(different.population_instances(first.map_id) != population)
	var entity: Dictionary = population[first_id]
	var cell := Vector2i(entity["x"], entity["y"])
	var approach := Vector2i(-1, 0)
	if first.get_terrain(cell.x + approach.x, cell.y + approach.y) != "floor":
		approach = Vector2i(1, 0)
	session.player_pos = cell + approach
	var result := session.execute(GameAction.move(-approach))
	assert(result.status == GameActionResult.Status.BATTLE_STARTED and session.active_combat != null)
	assert(session.encounter_monster_id == first_id)
	assert(session.pending_monster_definitions().size() == DungeonMap.monster_party_ids(entity).size())
	assert(session.pending_monster_definition().monster_id == "hunter")
	session.win_pending_encounter()
	assert(session.removed_entities.has(first_id) and session.monster_movement_state(first_id) == null)
	var second := _map("population_next")
	assert(session.enter_map(second))
	assert(not session.population_instances(second.map_id).is_empty())
	assert(session.population_instances(second.map_id) != population)
	assert(session.enter_map(first))
	assert(session.population_instances(first.map_id) == population)
	assert(session.monster_movement_state(first_id) == null)
	assert(session.enter_map(first))
	assert(session.population_instances(first.map_id) == population and session.removed_entities.has(first_id))
	assert(first.to_dict() == before)


func _test_cancel_and_empty() -> void:
	var disabled := _map("population_disabled", false)
	var destination := _map("population_cancelled")
	var session := GameSession.start_for(disabled, HeroCatalog.DEFAULT_HERO_ID, false, _rng(71))
	assert(session.population_instances(disabled.map_id).is_empty())
	var invalid := _map("population_invalid")
	invalid.metadata[DungeonPopulationConfiguration.METADATA_KEY] = {"enabled": true, "parameters": {}}
	assert(session.enter_map(invalid) and session.population_instances(invalid.map_id).is_empty())
	assert(session.enter_map(disabled))
	var before := session.floor_state_snapshot()
	assert(not session.enter_map(destination, CancelDuringGeneration.new()))
	assert(session.map_data == disabled and session.known_map(destination.map_id) == null)
	assert(session.floor_state_snapshot() == before and session.population_instances(destination.map_id).is_empty())
	assert(GameSession.start_for(destination, HeroCatalog.DEFAULT_HERO_ID, false, _rng(71), CancelDuringGeneration.new()) == null)
	assert(session.enter_map(destination) and not session.population_instances(destination.map_id).is_empty())
	var empty := _map("population_empty", true, 0)
	assert(session.enter_map(empty))
	assert(session.population_instances(empty.map_id).is_empty())
	var empty_state: Dictionary = session.floor_state_snapshot()["population"]
	assert(empty_state["initialized"] and empty_state.has("seed"))
	assert(session.enter_map(disabled))
	var enabled := _map(empty.map_id)
	assert(session.enter_map(enabled))
	assert(session.floor_state_snapshot()["population"] == empty_state)
	assert(session.enter_map(_map(disabled.map_id)))
	assert(session.population_instances(disabled.map_id).is_empty())


func _test_saved_floor() -> void:
	var first := _map("population_saved")
	var next := _map("population_new")
	var session := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, _rng(-27))
	var population := session.population_instances(first.map_id)
	var id: String = population.keys()[0]
	var state := session.monster_movement_state(id)
	state.pause_remaining = 3.5
	var data: Variant = JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true))
	var restored := GameSession.from_progress_snapshot(data, {first.map_id: first, next.map_id: next})
	assert(restored != null)
	assert(restored.population_instances(first.map_id) == population)
	assert(restored.monster_movement_state(id).to_snapshot() == state.to_snapshot())
	assert(restored.enter_map(next) and session.enter_map(next))
	assert(restored.population_instances(next.map_id) == session.population_instances(next.map_id))
	assert(restored.enter_map(first) and restored.population_instances(first.map_id) == population)
	var dead_id: String = population.keys()[1]
	restored.removed_entities[dead_id] = true
	var maps := {first.map_id: first, next.map_id: next}
	var store := ProgressSaveStore.new("user://population_session_%d" % Time.get_ticks_usec())
	assert(store.save_game(restored, maps), store.last_error)
	var loaded := store.load_game(maps)
	assert(loaded != null and loaded.population_instances(first.map_id) == population)
	assert(loaded.monster_movement_state(dead_id) == null)
	assert(loaded.monster_movement_state(id).to_snapshot() == state.to_snapshot())
	assert(loaded.enter_map(next) and loaded.population_instances(next.map_id) == restored.population_instances(next.map_id))


func _test_legacy_and_test_mode() -> void:
	var first := _map("population_legacy", false)
	var session := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, _rng(16))
	var snapshot := session.progress_snapshot()
	snapshot["version"] = ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION
	snapshot.erase("population_run_seed")
	snapshot["floors"][first.map_id].erase("population")
	var enabled := _map(first.map_id)
	var next := _map("population_legacy_new")
	var restored := GameSession.from_progress_snapshot(snapshot, {first.map_id: enabled, next.map_id: next})
	assert(restored != null and restored.population_instances(first.map_id).is_empty())
	assert(restored.enter_map(next) and not restored.population_instances(next.map_id).is_empty())
	assert(restored.enter_map(enabled) and restored.population_instances(first.map_id).is_empty())
	var before := enabled.to_dict().duplicate(true)
	var editor_test := GameSession.start_for_party(enabled, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(16), true)
	assert(editor_test != null and not editor_test.population_instances(first.map_id).is_empty())
	assert(editor_test.progress_snapshot().is_empty() and enabled.to_dict() == before)


func _test_mixed_tier_population() -> void:
	var dungeon := _map("population_mixed_tiers")
	var prepared := DungeonPopulationParameters.prepare("inferno", {"density": 1.0, "encounter_density": -1.0, "max_monsters": 32, "entrance_protection_distance": 3, "encounter_min_distance": 2, "group_probability": 1.0, "max_group_size": 4, "monster_weights": {"skeleton": 1.0, "fallen_hero": 1.0, "lost_spirit": 1.0}})
	assert(prepared["ok"])
	dungeon.metadata[DungeonPopulationConfiguration.METADATA_KEY] = DungeonPopulationConfiguration.encode(true, prepared["parameters"])
	var session := GameSession.start_for(dungeon, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(session != null)
	var population := session.population_instances(dungeon.map_id)
	assert(not population.is_empty())
	var mixed := 0
	var non_first := 0
	var tiers := {"skeleton": 1, "fallen_hero": 2, "lost_spirit": 3}
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {dungeon.map_id: dungeon})
	assert(restored != null and restored.population_instances(dungeon.map_id) == population)
	for entity: Dictionary in population.values():
		var party := DungeonMap.monster_party_ids(entity)
		var expected := party[0]
		var distinct := {}
		for member in party:
			assert(tiers.has(member))
			distinct[member] = true
			if tiers[member] > tiers[expected]:
				expected = member
		if distinct.size() > 1:
			mixed += 1
		if expected != party[0]:
			non_first += 1
		assert(session.monster_map_representative(entity).monster_id == expected)
		assert(restored.monster_map_representative(entity).monster_id == expected)
		assert(not entity["properties"].has("tier"))
	assert(mixed > 0 and non_first > 0)
	var skeleton := MonsterCatalog.definition("skeleton")
	var old_tier := skeleton.tier
	skeleton.tier = 4
	var repeated := GameSession.start_for(dungeon, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(repeated != null and repeated.population_instances(dungeon.map_id) == population)
	for entity: Dictionary in population.values():
		if DungeonMap.monster_party_ids(entity).has("skeleton"):
			assert(repeated.monster_map_representative(entity) == skeleton)
	skeleton.tier = old_tier
	print("Mixed tier population: ", mixed, " mixed groups, ", non_first, " non-first representatives")

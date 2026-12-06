extends SceneTree


func _initialize() -> void:
	_test_wounded_group_and_defeated_position()
	_test_bonded_encounter()
	_test_legacy_floors()
	print("Dungeon population progress: OK")
	quit()


func _map(id: String, limit: int, species: String, group_size: int = 2) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(17, 17)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	var prepared := DungeonPopulationParameters.prepare("inferno", {"density": 1.0, "encounter_density": -1.0, "max_monsters": limit, "entrance_protection_distance": 3, "encounter_min_distance": 2, "group_probability": 1.0, "max_group_size": group_size, "monster_weights": {species: 1.0}})
	assert(prepared["ok"])
	dungeon.metadata[DungeonPopulationConfiguration.METADATA_KEY] = DungeonPopulationConfiguration.encode(true, prepared["parameters"])
	return dungeon


func _start(dungeon: DungeonMap) -> GameSession:
	var rng := RandomNumberGenerator.new()
	rng.seed = 54321
	var session := GameSession.start_for(dungeon, HeroCatalog.DEFAULT_HERO_ID, false, rng)
	assert(session != null)
	return session


func _engage(session: GameSession, id: String) -> BattleState:
	var cell := session.monster_movement_state(id).current_cell
	for direction in MonsterMovementState.DIRECTIONS:
		var approach := cell + direction
		if session.map_data.get_terrain(approach.x, approach.y) != "floor" or not session.entities_at(approach.x, approach.y).is_empty():
			continue
		session.player_pos = approach
		var result := session.execute(GameAction.move(-direction))
		assert(result.status == GameActionResult.Status.BATTLE_STARTED and session.encounter_monster_id == id)
		return session.active_combat.battle_state
	assert(false, "No approach to encounter")
	return null


func _roundtrip(session: GameSession, maps: Dictionary) -> GameSession:
	var snapshot: Variant = JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true))
	var restored := GameSession.from_progress_snapshot(snapshot, maps)
	assert(restored != null)
	return restored


func _test_wounded_group_and_defeated_position() -> void:
	var first := _map("progress_wounded", 8, "skeleton")
	var second := _map("progress_other", 0, "skeleton")
	var maps := {first.map_id: first, second.map_id: second}
	var before := first.to_dict().duplicate(true)
	var session := _start(first)
	var population := session.population_instances(first.map_id)
	var group_id := ""
	for id in population:
		if DungeonMap.monster_party_ids(population[id]).size() == 2:
			group_id = id
			break
	assert(not group_id.is_empty())
	var movement := session.monster_movement_state(group_id)
	var next_cell := movement.choose_step(session.map_data, MonsterGroupMovement.for_entity(population[group_id], session.map_data).radius, func(cell: Vector2i) -> bool: return session._monster_cell_available(cell, group_id, false), RandomNumberGenerator.new())
	assert(next_cell != movement.spawn_cell)
	movement.current_cell = next_cell
	movement.target_cell = next_cell
	var battle := _engage(session, group_id)
	var ids := battle.enemy_ids()
	var remaining := battle.get_participant(ids[1]).max_health - 1
	battle.get_participant(ids[0]).health = 0
	battle.get_participant(ids[1]).health = remaining
	battle.update_outcome()
	assert(not battle.is_victory)
	var interrupted := _roundtrip(session, maps)
	assert(interrupted.active_combat != null)
	var restored_battle := interrupted.active_combat.battle_state
	assert(restored_battle.get_participant(ids[0]).health == 0)
	assert(restored_battle.get_participant(ids[1]).health == remaining)
	session.abandon_pending_encounter()
	var state: Dictionary = session.floor_state_snapshot()["population"]
	assert(state["health"][group_id][0]["hp"] == 0 and state["health"][group_id][1]["hp"] == remaining)
	assert(session.loot_victories == 0)
	assert(session.enter_map(second))
	var snapshot := session.progress_snapshot()
	var floor: Dictionary = snapshot["floors"][first.map_id]
	assert(floor["population"] == state)
	assert(floor["monster_movement"][group_id]["cell"] == [next_cell.x, next_cell.y])
	for change in ["unknown", "negative", "fractional", "overflow", "wrong_species", "missing_member", "all_dead", "dead_cell_live", "missing_health", "missing_population", "unknown_version"]:
		var bad := snapshot.duplicate(true)
		var data: Dictionary = bad["floors"][first.map_id]["population"]
		match change:
			"unknown": data["health"]["not-an-id"] = data["health"][group_id].duplicate(true)
			"negative": data["health"][group_id][1]["hp"] = -1
			"fractional": data["health"][group_id][1]["hp"] = 0.5
			"overflow": data["health"][group_id][1]["hp"] = MonsterCatalog.get_monster("skeleton").max_health + 1
			"wrong_species": data["health"][group_id][1]["monster_id"] = "hunter"
			"missing_member": data["health"][group_id].pop_back()
			"all_dead": data["health"][group_id][1]["hp"] = 0
			"dead_cell_live": data["defeated_cells"][group_id] = [next_cell.x, next_cell.y]
			"missing_health": data.erase("health")
			"missing_population": bad["floors"][first.map_id].erase("population")
			"unknown_version": bad["version"] = 999
		assert(GameSession.from_progress_snapshot(bad, maps) == null, change)
	var root := "user://population_progress_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(root.path_join("saves"), root.path_join("campaigns"))
	assert(store.save_game(session, maps), store.last_error)
	var loaded := store.load_game(maps)
	assert(loaded != null and loaded.enter_map(first))
	assert(loaded.population_instances(first.map_id) == population)
	assert(loaded.floor_state_snapshot()["population"] == state)
	assert(loaded.monster_movement_state(group_id).current_cell == next_cell)
	battle = _engage(loaded, group_id)
	ids = battle.enemy_ids()
	assert(not battle.get_participant(ids[0]).is_alive() and battle.get_participant(ids[1]).health == remaining)
	battle.get_participant(ids[1]).health = 0
	battle.update_outcome()
	assert(battle.is_victory)
	loaded.win_pending_encounter(battle)
	assert(loaded.removed_entities.has(group_id) and loaded.loot_victories == 1)
	var defeated: Dictionary = loaded.floor_state_snapshot()["population"]
	assert(not defeated["health"].has(group_id) and defeated["defeated_cells"][group_id] == [next_cell.x, next_cell.y])
	assert(loaded.enter_map(second))
	assert(loaded.population_instances(second.map_id).is_empty())
	var empty_population: Dictionary = loaded.floor_state_snapshot()["population"]
	assert(empty_population["initialized"] and empty_population.has("seed"))
	assert(store.save_game(loaded, maps), store.last_error)
	loaded = store.load_game(maps)
	assert(loaded != null and loaded.floor_state_snapshot()["population"] == empty_population)
	assert(loaded.enter_map(first))
	assert(loaded.monster_movement_state(group_id) == null and loaded.floor_state_snapshot()["population"] == defeated)
	assert(loaded.loot_victories == 1 and not loaded.win_pending_encounter())
	assert(first.to_dict() == before)
	assert(_start(first).floor_state_snapshot()["population"]["health"].is_empty())
	DirAccess.remove_absolute(store.directory.path_join(ProgressSaveStore.SAVE_FILE))
	DirAccess.remove_absolute(store.directory.path_join(ProgressSaveStore.BACKUP_FILE))
	DirAccess.remove_absolute(store.directory)
	DirAccess.remove_absolute(root)


func _test_bonded_encounter() -> void:
	var dungeon := _map("progress_bond", 0, "skeleton")
	var session := _start(dungeon)
	var entity := session._stage_population_monster(["rabbit_symbiont"], Vector2i(8, 8))
	assert(not entity.is_empty())
	var id: String = entity["id"]
	var battle := _engage(session, id)
	assert(battle.bond_mounted)
	var guardian := battle.get_participant(battle.bond_guardian_id)
	var commander := battle.get_participant(battle.bond_commander_id)
	guardian.health = 0
	commander.health -= 1
	var remaining := commander.health
	battle.update_outcome()
	session.abandon_pending_encounter()
	var loaded := _roundtrip(session, {dungeon.map_id: dungeon})
	battle = _engage(loaded, id)
	assert(not battle.bond_mounted and not battle.get_participant(battle.bond_guardian_id).is_alive())
	assert(battle.get_participant(battle.bond_commander_id).health == remaining)
	assert(battle.get_participant(battle.bond_commander_id).is_targetable)


func _test_legacy_floors() -> void:
	var first := _map("progress_legacy_first", 6, "skeleton")
	var second := _map("progress_legacy_second", 6, "skeleton")
	var third := _map("progress_unvisited", 6, "skeleton")
	var maps := {first.map_id: first, second.map_id: second, third.map_id: third}
	var session := _start(first)
	assert(session.enter_map(second))
	var second_population := session.population_instances(second.map_id)
	var snapshot := session.progress_snapshot()
	# Снимок до сохранения временного населения.
	var legacy := snapshot.duplicate(true)
	legacy["version"] = ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION
	legacy.erase("population_run_seed")
	for id in [first.map_id, second.map_id]:
		var floor: Dictionary = legacy["floors"][id]
		for monster_id in floor["population"]["instances"]:
			floor["monster_movement"].erase(monster_id)
		floor.erase("population")
	var loaded := GameSession.from_progress_snapshot(legacy, maps)
	assert(loaded != null)
	loaded = _roundtrip(loaded, maps)
	assert(loaded.enter_map(first) and loaded.population_instances(first.map_id).is_empty())
	assert(loaded.enter_map(second) and loaded.population_instances(second.map_id).is_empty())
	assert(loaded.enter_map(third) and not loaded.population_instances(third.map_id).is_empty())
	# Снимок DA-10.15.11 уже хранит состав и перемещения.
	legacy = snapshot.duplicate(true)
	legacy["version"] = ProgressSnapshotCodec.MOVEMENT_FORMAT_VERSION
	for floor in legacy["floors"].values():
		floor["population"].erase("health")
		floor["population"].erase("defeated_cells")
	loaded = GameSession.from_progress_snapshot(legacy, maps)
	assert(loaded != null and loaded.population_instances(second.map_id) == second_population)
	assert(loaded.floor_state_snapshot()["population"]["health"].is_empty())
	loaded = _roundtrip(loaded, maps)
	assert(loaded.enter_map(first) and loaded.population_instances(first.map_id) == session.population_instances(first.map_id))

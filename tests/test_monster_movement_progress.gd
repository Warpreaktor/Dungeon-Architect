extends SceneTree


func _initialize() -> void:
	_test_roundtrip()
	_test_legacy()
	print("DA-11.01.5: monster progress, frozen floors, RNG and legacy saves OK")
	quit()


func _map(id: String) -> DungeonMap:
	var map := DungeonMap.create_blank(12, 12)
	map.map_id = id
	assert(map.place_entity("player_spawn", 2, 2))
	return map


func _id_at(map: DungeonMap, cell: Vector2i) -> String:
	for entity in map.entities_at(cell.x, cell.y):
		if entity["type"] == "monster":
			return str(entity["id"])
	return ""


func _roundtrip(session: GameSession, maps: Dictionary) -> GameSession:
	var data: Variant = JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true))
	return GameSession.from_progress_snapshot(data, maps)


func _same_state(first: MonsterMovementState, second: MonsterMovementState) -> bool:
	return first.spawn_cell == second.spawn_cell and first.current_cell == second.current_cell and first.target_cell == second.target_cell and is_equal_approx(first.pause_remaining, second.pause_remaining) and is_equal_approx(first.step_duration, second.step_duration) and is_equal_approx(first.step_remaining, second.step_remaining)


func _test_roundtrip() -> void:
	var first := _map("movement_first")
	var second := _map("movement_second")
	assert(first.place_entity("monster", 7, 7, {"monster_id": "lost_spirit"}))
	assert(first.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	assert(first.place_entity("monster", 9, 9, {"monster_id": "skeleton"}))
	assert(second.place_entity("monster", 8, 8, {"monster_id": "fallen_hero"}))
	assert(first.set_terrain(6, 7, "wall"))
	for cell: Vector2i in [Vector2i(7, 6), Vector2i(8, 7), Vector2i(7, 8), Vector2i(6, 6), Vector2i(6, 8), Vector2i(8, 9), Vector2i(9, 8), Vector2i(10, 9), Vector2i(9, 10)]:
		assert(first.set_monster_wander_forbidden(cell, true))
	var spirit_id := _id_at(first, Vector2i(7, 7))
	var dead_id := _id_at(first, Vector2i(3, 2))
	var waiting_id := _id_at(first, Vector2i(9, 9))
	var second_id := _id_at(second, Vector2i(8, 8))
	var maps := {first.map_id: first, second.map_id: second}
	var original_map := JSON.stringify(first.to_dict())
	var rng := RandomNumberGenerator.new()
	rng.seed = 11015
	var session := GameSession.start_for(first, "volcha", false, rng)
	var spirit := session.monster_movement_state(spirit_id)
	spirit.pause_remaining = 0.0
	session.monster_movement_state(dead_id).pause_remaining = 100.0
	session.monster_movement_state(waiting_id).pause_remaining = 3.75
	assert(session.advance_monsters(GameSession.MONSTER_TICK_SECONDS))
	assert(spirit.target_cell == Vector2i(6, 7))
	session.advance_monsters(0.373)
	assert(spirit.is_moving() and spirit.step_remaining < spirit.step_duration)
	var restored := _roundtrip(session, maps)
	assert(restored != null and _same_state(spirit, restored.monster_movement_state(spirit_id)))
	assert(restored.monster_movement_state(spirit_id).visual_cell().distance_to(spirit.visual_cell()) < 0.00001)
	assert(_same_state(session.monster_movement_state(waiting_id), restored.monster_movement_state(waiting_id)))
	for delta: float in [0.004, 0.12, 0.51, 0.75, 2.17, 3.21, 1.0]:
		session.advance_monsters(delta)
		restored.advance_monsters(delta)
		assert(_same_state(spirit, restored.monster_movement_state(spirit_id)))
		assert(_same_state(session.monster_movement_state(waiting_id), restored.monster_movement_state(waiting_id)))
	assert(session.progress_snapshot()["monster_random"] == restored.progress_snapshot()["monster_random"])
	session.move_by(1, 0)
	assert(session.has_pending_encounter())
	assert(session.progress_snapshot().is_empty())
	assert(session.win_pending_encounter())
	assert(session.monster_movement_state(dead_id) == null)
	var before := spirit.to_snapshot()
	assert(session.enter_map(second))
	var other := session.monster_movement_state(second_id)
	other.pause_remaining = 0.0
	session.advance_monsters(0.2)
	assert(other.is_moving())
	var snapshot := session.progress_snapshot()
	assert(snapshot["floors"][first.map_id]["monster_movement"][spirit_id] == before)
	assert(not snapshot["floors"][first.map_id]["monster_movement"].has(dead_id))
	var root := "user://monster_progress_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(root.path_join("saves"), root.path_join("campaigns"))
	assert(store.save_game(session, maps))
	restored = store.load_game(maps)
	assert(restored != null and _same_state(other, restored.monster_movement_state(second_id)))
	assert(restored.enter_map(first))
	assert(restored.monster_movement_state(dead_id) == null)
	assert(restored.monster_movement_state(spirit_id).to_snapshot() == before or _same_state(spirit, restored.monster_movement_state(spirit_id)))
	var cell := restored.monster_movement_state(spirit_id).current_cell
	assert(restored.entities_at(cell.x, cell.y).any(func(e: Dictionary) -> bool: return str(e["id"]) == spirit_id))
	assert(restored.enter_map(second) and _same_state(other, restored.monster_movement_state(second_id)))
	assert(JSON.stringify(first.to_dict()) == original_map)
	for key in ["spawn", "cell", "target", "pause_remaining", "step_remaining", "step_duration"]:
		var bad := snapshot.duplicate(true)
		bad["floors"][second.map_id]["monster_movement"][second_id][key] = "bad"
		assert(GameSession.from_progress_snapshot(bad, maps) == null)
	var bad := snapshot.duplicate(true)
	bad["floors"][first.map_id]["monster_movement"][dead_id] = before
	assert(GameSession.from_progress_snapshot(bad, maps) == null)
	bad = snapshot.duplicate(true)
	bad["monster_random"]["state"] = "999999999999999999999999999"
	assert(GameSession.from_progress_snapshot(bad, maps) == null)
	bad = snapshot.duplicate(true)
	bad["floors"][second.map_id]["monster_movement"][second_id]["target"] = [0, 0]
	assert(GameSession.from_progress_snapshot(bad, maps) == null)
	bad = snapshot.duplicate(true)
	bad["floors"][second.map_id].erase("monster_movement")
	assert(GameSession.from_progress_snapshot(bad, maps) == null)
	assert(first.set_monster_wander_forbidden(Vector2i(11, 11), true))
	assert(GameSession.from_progress_snapshot(snapshot, maps) == null)
	var test_session := GameSession.start_for_party(second, ["volcha"], false, null, true)
	assert(test_session.progress_snapshot().is_empty())
	var definition := MonsterCatalog.get_monster("lost_spirit")
	var fallen := MonsterCatalog.get_monster("fallen_hero")
	assert(definition.max_health > fallen.max_health and definition.strength > fallen.strength and definition.agility > fallen.agility and definition.defense > fallen.defense and definition.max_energy > fallen.max_energy)
	DirAccess.remove_absolute(store.directory.path_join(ProgressSaveStore.SAVE_FILE))
	DirAccess.remove_absolute(store.directory)
	DirAccess.remove_absolute(root)


func _test_legacy() -> void:
	var first := _map("legacy_movement_first")
	var second := _map("legacy_movement_second")
	assert(first.place_entity("monster", 6, 6, {"monster_id": "skeleton"}))
	assert(first.place_entity("monster", 7, 7, {"monster_id": "skeleton"}))
	var living := _id_at(first, Vector2i(6, 6))
	var dead := _id_at(first, Vector2i(7, 7))
	var maps := {first.map_id: first, second.map_id: second}
	var session := GameSession.start_for(first, "volcha")
	session.removed_entities[dead] = true
	assert(session.enter_map(second))
	var snapshot := session.progress_snapshot()
	snapshot["version"] = 3
	snapshot.erase("monster_random")
	for floor in snapshot["floors"].values():
		floor.erase("monster_movement")
		floor.erase("monster_tick")
	var restored := GameSession.from_progress_snapshot(snapshot, maps)
	assert(restored != null)
	restored = _roundtrip(restored, maps)
	assert(restored != null and restored.enter_map(first))
	assert(restored.monster_movement_state(living).current_cell == Vector2i(6, 6))
	assert(restored.monster_movement_state(dead) == null)

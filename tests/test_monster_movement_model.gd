extends SceneTree


func _initialize() -> void:
	_test_definitions()
	_test_excursions()
	_test_session_state()
	quit()


func _test_definitions() -> void:
	var skeleton := MonsterCatalog.get_monster("skeleton")
	var fallen := MonsterCatalog.get_monster("fallen_hero")
	assert(skeleton.movement_radius == 2)
	assert(fallen.movement_radius == 1)
	assert(skeleton.movement_step_seconds != fallen.movement_step_seconds)
	assert(skeleton.movement_step_seconds > 0.0 and fallen.movement_step_seconds > 0.0)
	for monster_id in MonsterCatalog.list_ids():
		var definition := MonsterCatalog.get_monster(monster_id)
		assert(definition.movement_radius >= 0)
		assert(definition.movement_step_seconds > 0.0)
		assert(definition.movement_pause_seconds.x >= 0.0 and definition.movement_pause_seconds.y >= definition.movement_pause_seconds.x)
		var rng := RandomNumberGenerator.new()
		rng.seed = 31
		var first := definition.sample_movement_pause(rng)
		var varied := false
		for i in range(32):
			var duration := definition.sample_movement_pause(rng)
			assert(duration >= definition.movement_pause_seconds.x and duration <= definition.movement_pause_seconds.y)
			varied = varied or not is_equal_approx(first, duration)
		assert(varied or is_equal_approx(definition.movement_pause_seconds.x, definition.movement_pause_seconds.y))
		rng.seed = 31
		assert(is_equal_approx(first, definition.sample_movement_pause(rng)))


func _test_excursions() -> void:
	var dungeon := DungeonMap.create_blank(7, 7)
	var origin := Vector2i(3, 3)
	var state := MonsterMovementState.new(dungeon.map_id, "one", origin)
	var free_cell := func(_cell: Vector2i) -> bool: return true
	var blocked: Dictionary = {}
	var available := func(cell: Vector2i) -> bool: return not blocked.has(cell)
	assert(state.candidate_cells(dungeon, 0, free_cell).is_empty())
	assert(state.candidate_cells(dungeon, 1, free_cell).size() == 4)
	assert(not state.commit_step(dungeon, 1, origin + Vector2i.ONE, free_cell))
	assert(state.commit_step(dungeon, 1, origin + Vector2i.RIGHT, free_cell))
	assert(state.candidate_cells(dungeon, 1, free_cell) == [origin])
	blocked[origin] = true
	assert(state.candidate_cells(dungeon, 1, available).is_empty())
	blocked.clear()
	assert(state.commit_step(dungeon, 1, origin, available))
	# A path around the spawn can continue without returning to it.
	for offset in [Vector2i.RIGHT, Vector2i(1, -1), Vector2i.UP, Vector2i(-1, -1), Vector2i.LEFT, Vector2i(-1, 1), Vector2i.DOWN, Vector2i(1, 1), Vector2i.RIGHT]:
		assert(state.commit_step(dungeon, 2, origin + offset, available))
		assert(state.current_cell != origin)
	assert(not state.commit_step(dungeon, 2, origin + Vector2i(3, 0), available))
	assert(state.commit_step(dungeon, 2, origin, available))
	assert(dungeon.set_terrain(3, 2, "wall"))
	blocked[origin + Vector2i.RIGHT] = true
	assert(state.candidate_cells(dungeon, 2, available).size() == 2)
	assert(not state.commit_step(dungeon, 2, origin + Vector2i.UP, available))
	assert(not state.commit_step(dungeon, 2, origin + Vector2i.RIGHT, available))
	assert(state.commit_step(dungeon, 2, origin + Vector2i.UP, available, true))
	assert(state.candidate_cells(DungeonMap.create_blank(), 2, free_cell).is_empty())
	var edge := MonsterMovementState.new(dungeon.map_id, "edge", Vector2i(0, 0))
	assert(edge.candidate_cells(dungeon, 100, free_cell).is_empty())
	assert(edge.candidate_cells(dungeon, 7, free_cell, true).size() == 2)
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 65
	rng_b.seed = 65
	for i in range(30):
		assert(state.choose_step(dungeon, 2, free_cell, rng_a) == state.choose_step(dungeon, 2, free_cell, rng_b))


func _test_session_state() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 3, {"monster_id": "skeleton"}))
	assert(dungeon.place_entity("monster", 5, 5, {"monster_id": "skeleton"}))
	var first_id := str(dungeon.entities_at(3, 3)[0]["id"])
	var second_id := str(dungeon.entities_at(5, 5)[0]["id"])
	var before := JSON.stringify(dungeon.to_dict())
	var session := GameSession.start_for(dungeon)
	var other := GameSession.start_for(dungeon)
	assert(session != null and other != null)
	var first := session.monster_movement_state(first_id)
	var second := session.monster_movement_state(second_id)
	assert(first != null and second != null and first != second)
	assert(first.spawn_cell == Vector2i(3, 3) and first.current_cell == first.spawn_cell)
	assert(second.current_cell == Vector2i(5, 5))
	var free_cell := func(_cell: Vector2i) -> bool: return true
	assert(first.commit_step(session.map_data, 2, Vector2i(4, 3), free_cell))
	assert(session.monster_movement_state(first_id) == first)
	assert(other.monster_movement_state(first_id).current_cell == first.spawn_cell)
	assert(second.current_cell == second.spawn_cell)
	assert(JSON.stringify(dungeon.to_dict()) == before)
	assert(session.map_data.entities_at(3, 3)[0]["id"] == first_id)
	assert(session.entities_at(3, 3).is_empty())
	assert(session.entities_at(4, 3)[0]["id"] == first_id)
	assert(session.monster_movement_state("missing") == null)
	var floor_data := dungeon.to_dict().duplicate(true)
	floor_data["id"] = dungeon.map_id + "_second"
	var next_floor := DungeonMap.from_dict(floor_data)
	assert(next_floor != null and session.enter_map(next_floor))
	var on_second_floor := session.monster_movement_state(first_id)
	assert(on_second_floor != null and on_second_floor != first)
	assert(on_second_floor.floor_id == next_floor.map_id)
	assert(on_second_floor.current_cell == first.spawn_cell)
	assert(session.enter_map(dungeon))
	assert(session.monster_movement_state(first_id) == first)
	assert(first.current_cell == Vector2i(4, 3))
	session.removed_entities[first_id] = true
	assert(session.monster_movement_state(first_id) == null)
	assert(session.monster_movement_state(second_id) == second)

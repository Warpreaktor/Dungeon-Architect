extends SceneTree


func _initialize() -> void:
	_test_profiles()
	_test_runtime()
	_test_arrival()
	_test_contact()
	call_deferred("_test_editor")


func _session(map: DungeonMap) -> GameSession:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11012
	return GameSession.start_for(map, "volcha", false, rng)


func _test_profiles() -> void:
	var map := DungeonMap.create_blank(32, 16)
	var skeleton := MonsterCatalog.get_monster("skeleton")
	var fallen := MonsterCatalog.get_monster("fallen_hero")
	var group := MonsterGroupMovement.for_definitions([skeleton, skeleton, skeleton, fallen], map)
	assert(group.radius == 1 and is_equal_approx(group.step_seconds, fallen.movement_step_seconds))
	var entity := {"type": "monster", "properties": {"monster_id": "skeleton", "hidden": true}}
	assert(MonsterGroupMovement.for_entity(entity, map).radius == 0)
	var ghost := MonsterDefinition.new()
	ghost.map_movement = MonsterDefinition.MapMovement.ETHEREAL
	var profile := MonsterGroupMovement.for_definitions([ghost], map)
	assert(profile.radius == 32 and profile.ethereal)
	assert(is_equal_approx(profile.step_seconds, GameSession.PLAYER_STEP_SECONDS * 2.0))
	var state := MonsterMovementState.new(map.map_id, "ghost", Vector2i(0, 0))
	var available := func(_cell: Vector2i) -> bool: return true
	for x in range(1, 32):
		assert(state.commit_step(map, profile.radius, Vector2i(x, 0), available, profile.ethereal))
	for y in range(1, 16):
		assert(state.commit_step(map, profile.radius, Vector2i(31, y), available, profile.ethereal))
	assert(state.current_cell == Vector2i(31, 15))
	assert(state.distance_from_spawn(state.current_cell) > profile.radius)
	assert(not state.commit_step(map, profile.radius, Vector2i(32, 15), available, true))


func _test_runtime() -> void:
	var map := DungeonMap.create_blank(12, 12)
	assert(map.place_entity("player_spawn", 1, 1))
	assert(map.place_entity("monster", 6, 6, {"monster_id": "skeleton"}))
	assert(map.place_entity("monster", 8, 8, {"monster_id": "skeleton"}))
	assert(map.place_entity("monster", 10, 10, {"monster_id": "hunter"}))
	var first: Dictionary = map.entities_at(6, 6)[0]
	var hidden: Dictionary = map.entities_at(8, 8)[0]
	hidden["properties"]["hidden"] = true
	var stationary: Dictionary = map.entities_at(10, 10)[0]
	var first_id := str(first["id"])
	var hidden_id := str(hidden["id"])
	var fixed_id := str(stationary["id"])
	var before := JSON.stringify(map.to_dict())
	var one := _session(map)
	var two := _session(map)
	var a := one.monster_movement_state(first_id)
	var b := two.monster_movement_state(first_id)
	var visited: Dictionary = {}
	var moving_seen := false
	for index in range(600):
		one.advance_monsters(0.1)
		for substep in range(6):
			two.advance_monsters(1.0 / 60.0)
		assert(a.current_cell == b.current_cell and a.target_cell == b.target_cell)
		assert(a.visual_cell().is_equal_approx(b.visual_cell()))
		assert(a.distance_from_spawn(a.current_cell) <= 2)
		assert(one.monster_movement_state(hidden_id).current_cell == Vector2i(8, 8))
		assert(one.monster_movement_state(fixed_id).current_cell == Vector2i(10, 10))
		if a.is_moving():
			moving_seen = true
			assert(is_equal_approx(a.step_duration, MonsterCatalog.get_monster("skeleton").movement_step_seconds))
		visited[a.current_cell] = true
	assert(moving_seen and visited.size() > 2)
	assert(one.steps == 0 and one.player_pos == Vector2i(1, 1))
	assert(JSON.stringify(map.to_dict()) == before)
	assert(one.entities_at(a.current_cell.x, a.current_cell.y).any(func(entity: Dictionary) -> bool: return entity["id"] == first_id))
	var position := a.visual_cell()
	one.is_completed = true
	assert(not one.advance_monsters(100.0) and a.visual_cell() == position)


func _test_arrival() -> void:
	var map := DungeonMap.create_blank(9, 9)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("chest", 3, 2))
	var chest: Dictionary = map.entities_at(3, 2)[0]
	assert(map.set_chest_contents(str(chest["id"]), ["gold"], 13))
	assert(map.place_entity("portal_local", 4, 2, {"color": "blue"}))
	assert(map.place_entity("portal_local", 6, 6, {"color": "blue"}))
	var session := _session(map)
	session.defer_cell_arrival = true
	var initial := session.execute(GameAction.move(Vector2i.RIGHT))
	assert(initial.accepted and initial.position == Vector2i(3, 2))
	assert(session.player_pos == Vector2i(2, 2) and session.steps == 0)
	assert(not session.is_chest_open(chest) and session.hero.gold == 0)
	assert(initial.messages.is_empty() and initial.opened_chest_ids.is_empty())
	assert(not session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(session.progress_snapshot().is_empty())
	var arrival := GameActionResolver.complete_arrival(session)
	assert(arrival.accepted and session.player_pos == Vector2i(3, 2) and session.steps == 1)
	assert(session.is_chest_open(chest) and session.hero.gold == 13)
	assert(arrival.opened_chest_ids == [str(chest["id"])])
	assert(not GameActionResolver.complete_arrival(session).accepted and session.hero.gold == 13)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(session.pending_interaction == null)
	assert(GameActionResolver.complete_arrival(session).status == GameActionResult.Status.AWAITING_INPUT)


func _test_contact() -> void:
	var map := DungeonMap.create_blank(7, 7)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var id := str(map.entities_at(3, 2)[0]["id"])
	var session := _session(map)
	session.defer_cell_arrival = true
	var state := session.monster_movement_state(id)
	state.target_cell = session.player_pos
	state.step_duration = 0.8
	state.step_remaining = 0.8
	session.advance_monsters(0.4)
	assert(not session.has_pending_encounter() and state.current_cell == Vector2i(3, 2))
	session.advance_monsters(0.4)
	assert(session.encounter_monster_id == id and session.player_pos == Vector2i(2, 2))
	assert(GameActionResolver.monster_encounter(session).status == GameActionResult.Status.BATTLE_STARTED)
	assert(session.active_combat != null)
	assert(not session.advance_monsters(10.0))
	var crossing := _session(map)
	crossing.defer_cell_arrival = true
	var other := crossing.monster_movement_state(id)
	other.target_cell = crossing.player_pos
	other.step_duration = 0.8
	other.step_remaining = 0.3
	assert(crossing.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	crossing.advance_monsters(0.5)
	assert(GameActionResolver.complete_arrival(crossing).status == GameActionResult.Status.BATTLE_STARTED)
	assert(crossing.encounter_monster_id == id)


func _test_editor() -> void:
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	await process_frame
	var map := DungeonMap.create_blank(9, 9)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("chest", 3, 2))
	var chest: Dictionary = map.entities_at(3, 2)[0]
	assert(map.set_chest_contents(str(chest["id"]), ["gold"], 13))
	editor.call("_set_map", map)
	editor.call("_start_play_mode")
	await process_frame
	var session: GameSession = editor.get("game_session")
	assert(session != null)
	var canvas: DungeonCanvas = editor.get("_canvas")
	editor.call("_try_move_player", 1, 0)
	assert(canvas.is_player_moving() and session.has_pending_arrival())
	await create_timer(GameSession.PLAYER_STEP_SECONDS * 0.3).timeout
	assert(canvas.is_player_moving() and not session.is_chest_open(chest))
	await canvas.player_step_finished
	await process_frame
	assert(session.is_chest_open(chest) and session.player_pos == Vector2i(3, 2))
	editor.queue_free()
	await process_frame
	print("Monster wandering: OK")
	quit()

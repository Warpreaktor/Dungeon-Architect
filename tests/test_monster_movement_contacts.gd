extends SceneTree


func _initialize() -> void:
	_test_intersection()
	_test_waiting_hero()
	_test_departing_hero()
	_test_departing_monster()
	_test_stationary_guard()
	_test_group()
	_test_reserved_cell()
	_test_portal_priority()
	_test_defeat()
	call_deferred("_test_editor")


func _map() -> DungeonMap:
	var map := DungeonMap.create_blank(9, 9)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	assert(map.place_entity("monster", 7, 7, {"monster_id": "skeleton"}))
	return map


func _session(map: DungeonMap) -> GameSession:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11013
	var session := GameSession.start_for(map, "varg", false, rng)
	session.defer_cell_arrival = true
	for entity in session.monster_entities():
		session.monster_movement_state(str(entity["id"])).pause_remaining = 100.0
	return session


func _state(session: GameSession, cell: Vector2i) -> MonsterMovementState:
	for entity in session.monster_entities():
		var state := session.monster_movement_state(str(entity["id"]))
		if state.spawn_cell == cell:
			return state
	return null


func _step(state: MonsterMovementState, target: Vector2i, duration: float) -> void:
	state.target_cell = target
	state.step_duration = duration
	state.step_remaining = duration


func _test_intersection() -> void:
	var map := _map()
	assert(map.place_entity("chest", 3, 2))
	var chest: Dictionary = map.entities_at(3, 2).filter(func(e: Dictionary) -> bool: return e["type"] == "chest")[0]
	assert(map.set_chest_contents(str(chest["id"]), ["gold"], 13))
	assert(map.set_message_at(3, 2, "Страж вышел навстречу"))
	var session := _session(map)
	var guard := _state(session, Vector2i(3, 2))
	var other := _state(session, Vector2i(7, 7))
	_step(guard, Vector2i(2, 2), 0.8)
	_step(other, Vector2i(7, 6), 0.8)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session.advance_monsters(0.3)
	assert(not session.has_pending_encounter())
	session.advance_monsters(1.0 / 60.0)
	assert(session.encounter_monster_id == guard.entity_id)
	assert(session.player_pos == Vector2i(2, 2) and session.steps == 0)
	assert(not session.has_pending_arrival() and not session.is_chest_open(chest))
	var contact := Vector2(2.0 + 1.0 / (1.0 + GameSession.PLAYER_STEP_SECONDS / guard.step_duration), 2.0)
	assert(session.encounter_visual_cell.distance_to(contact) < 0.0001)
	assert(guard.visual_cell().distance_to(contact) < 0.0001)
	assert(session.player_step_visual_cell().distance_to(contact) < 0.0001)
	var frozen := other.visual_cell()
	var result := GameActionResolver.monster_encounter(session)
	assert(result.status == GameActionResult.Status.BATTLE_STARTED)
	assert(result.messages.size() == 1 and result.messages[0]["text"] == "Страж вышел навстречу")
	var battle := session.active_combat
	assert(battle != null)
	assert(GameActionResolver.monster_encounter(session).status == GameActionResult.Status.BATTLE_STARTED and session.active_combat == battle)
	assert(not session.advance_monsters(10.0) and other.visual_cell() == frozen)
	assert(not session.execute(GameAction.move(Vector2i.UP)).accepted)
	assert(not session.win_pending_encounter())
	assert(session.loot_victories == 1 and session.monster_movement_state(guard.entity_id) == null)
	assert(session.has_pending_arrival() and session.player_step_visual_cell().distance_to(contact) < 0.0001)
	assert(not session.is_chest_open(chest))
	session.advance_monsters(0.1)
	assert(not session.player_step_ready())
	session.advance_monsters(0.1)
	assert(session.player_step_ready())
	assert(GameActionResolver.complete_arrival(session).accepted)
	assert(session.player_pos == Vector2i(3, 2) and session.steps == 1 and session.is_chest_open(chest))
	assert(not session.win_pending_encounter() and session.loot_victories == 1)
	assert(session.monster_movement_state(other.entity_id) != null)


func _test_waiting_hero() -> void:
	var session := _session(_map())
	var guard := _state(session, Vector2i(3, 2))
	_step(guard, Vector2i(2, 2), 0.8)
	session.advance_monsters(0.79)
	assert(not session.has_pending_encounter())
	session.advance_monsters(0.02)
	assert(session.encounter_monster_id == guard.entity_id)
	assert(guard.current_cell == session.player_pos and session.steps == 0)
	assert(not session.win_pending_encounter())
	assert(not session.has_pending_arrival() and session.loot_victories == 1 and session.steps == 0)


func _test_departing_hero() -> void:
	var session := _session(_map())
	var guard := _state(session, Vector2i(3, 2))
	_step(guard, Vector2i(2, 2), 0.8)
	assert(session.execute(GameAction.move(Vector2i.LEFT)).accepted)
	session.advance_monsters(0.5)
	assert(not session.has_pending_encounter() and session.player_step_ready())
	assert(GameActionResolver.complete_arrival(session).accepted)
	session.advance_monsters(0.4)
	assert(not session.has_pending_encounter() and guard.current_cell == Vector2i(2, 2))


func _test_departing_monster() -> void:
	var session := _session(_map())
	var guard := _state(session, Vector2i(3, 2))
	_step(guard, Vector2i(4, 2), 0.8)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session.advance_monsters(0.5)
	assert(not session.has_pending_encounter() and session.player_step_ready())
	assert(GameActionResolver.complete_arrival(session).accepted)
	assert(not session.has_pending_encounter() and session.player_pos == Vector2i(3, 2))


func _test_stationary_guard() -> void:
	var session := _session(_map())
	var guard := _state(session, Vector2i(3, 2))
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session.advance_monsters(0.48)
	assert(not session.has_pending_encounter())
	session.advance_monsters(0.02)
	assert(session.encounter_monster_id == guard.entity_id)
	assert(session.player_pos == Vector2i(3, 2) and session.steps == 0)
	assert(session.win_pending_encounter())
	assert(session.steps == 1 and not session.has_pending_arrival())


func _test_group() -> void:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	assert(map.set_monster_party(str(map.entities_at(3, 2)[0]["id"]), ["skeleton", "fallen_hero"]))
	var session := _session(map)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session.advance_monsters(0.5)
	assert(session.has_pending_encounter())
	assert(session.pending_monster_definitions().size() == 2)
	assert(GameActionResolver.monster_encounter(session).status == GameActionResult.Status.BATTLE_STARTED)
	assert(session.active_combat.battle_state.enemy_ids().size() == 2)


func _test_reserved_cell() -> void:
	var map := DungeonMap.create_blank(9, 9)
	assert(map.place_entity("player_spawn", 3, 3))
	assert(map.place_entity("monster", 2, 3, {"monster_id": "skeleton"}))
	assert(map.place_entity("monster", 4, 3, {"monster_id": "skeleton"}))
	for cell: Vector2i in [Vector2i(1, 3), Vector2i(2, 2), Vector2i(2, 4), Vector2i(5, 3), Vector2i(4, 2), Vector2i(4, 4)]:
		assert(map.set_terrain(cell.x, cell.y, "wall"))
	var session := _session(map)
	var first := _state(session, Vector2i(2, 3))
	var second := _state(session, Vector2i(4, 3))
	first.pause_remaining = 0.0
	second.pause_remaining = 0.0
	session.advance_monsters(GameSession.MONSTER_TICK_SECONDS)
	assert(first.is_moving() != second.is_moving())
	var approaching := first if first.is_moving() else second
	var waiting := second if first.is_moving() else first
	assert(approaching.target_cell == session.player_pos)
	assert(waiting.current_cell == waiting.spawn_cell)
	session.advance_monsters(1.0)
	assert(session.encounter_monster_id == approaching.entity_id)
	assert(not session.win_pending_encounter())
	assert(session.monster_movement_state(waiting.entity_id) != null and session.loot_victories == 1)


func _test_portal_priority() -> void:
	var map := _map()
	assert(map.place_entity("portal_local", 3, 2, {"color": "blue"}))
	assert(map.place_entity("portal_local", 6, 6, {"color": "blue"}))
	assert(map.set_message_at(3, 2, "Страж"))
	var session := _session(map)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session.advance_monsters(GameSession.PLAYER_STEP_SECONDS)
	assert(session.has_pending_encounter() and session.pending_interaction == null)
	var result := GameActionResolver.monster_encounter(session)
	assert(result.messages.size() == 1 and result.messages[0]["text"] == "Страж")
	assert(session.win_pending_encounter())
	assert(session.has_pending_portal_choice() and session.steps == 1)


func _test_defeat() -> void:
	var session := _session(_map())
	var guard := _state(session, Vector2i(3, 2))
	_step(guard, Vector2i(2, 2), 0.8)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session.advance_monsters(0.4)
	assert(session.has_pending_encounter())
	session.abandon_pending_encounter()
	assert(not session.has_pending_arrival() and not session.has_pending_encounter())
	assert(session.player_pos == Vector2i(2, 2) and session.steps == 0)
	assert(not guard.is_moving() and guard.current_cell == Vector2i(3, 2))
	assert(session.loot_victories == 0)


func _test_editor() -> void:
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	var storage = preload("res://tests/editor_test_storage.gd").new()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	await process_frame
	editor.call("_set_map", _map())
	editor.call("_start_play_mode")
	await process_frame
	var session: GameSession = editor.get("game_session")
	var canvas: DungeonCanvas = editor.get("_canvas")
	var guard := _state(session, Vector2i(3, 2))
	_step(guard, Vector2i(2, 2), 0.8)
	editor.call("_try_move_player", 1, 0)
	assert(canvas.is_player_moving())
	await canvas.player_step_finished
	await process_frame
	assert(not canvas.is_player_moving() and session.has_pending_encounter())
	assert(editor.get("_combat_active") and session.active_combat != null)
	assert(canvas.get("_player_visual_cell").distance_to(session.encounter_visual_cell) < 0.0001)
	await create_timer(0.4).timeout
	assert(editor.get("_battle_view") != null)
	editor.queue_free()
	await process_frame
	print("Monster movement contacts: OK")
	quit()

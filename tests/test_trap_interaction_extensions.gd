extends SceneTree

const START := Vector2i(2, 2)
const CELL := Vector2i(3, 2)
const ID := "relay_instance"


func _initialize() -> void:
	var fixtures := TrapCatalog.read_directory("res://tests/fixtures/trap_interactions")
	assert(fixtures.size() == 1)
	TrapCatalog.list_ids()
	assert(not TrapCatalog.has("relay"))
	TrapCatalog._definitions.merge(fixtures)
	_check_reaction(false)
	_check_reaction(true)
	_check_known_disarm()
	print("Trap interaction extensions OK")
	quit()


func _map(hidden: bool) -> DungeonMap:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", START.x, START.y))
	assert(map.place_entity("stairs_down", 6, 6))
	assert(map.place_entity("trap", CELL.x, CELL.y, {"trap_id": "relay", "hidden": hidden}, ID))
	return map


func _check_reaction(deferred: bool) -> void:
	var map := _map(true)
	var session := GameSession.start_for(map)
	session.defer_cell_arrival = deferred
	var entry := session.execute(GameAction.move(Vector2i.RIGHT))
	if deferred:
		assert(entry.accepted and session.has_pending_arrival())
		entry = GameActionResolver.complete_arrival(session)
	assert(session.has_pending_trap_choice())
	assert(not session.execute(GameAction.interact_trap(ID)).accepted)
	var interaction_id := session.pending_interaction.id
	assert(not session.execute(GameAction.choose(interaction_id, "avoid")).accepted)
	var result := session.execute(GameAction.choose(interaction_id, "reset"))
	assert(result.accepted and result.stop_movement and session.player_pos == CELL and session.steps == 1)
	assert(session.pending_interaction == null)
	_check_control(session, map)


func _check_known_disarm() -> void:
	var map := _map(false)
	var session := GameSession.start_for(map)
	var rng := RandomNumberGenerator.new()
	for seed_value in range(100):
		rng.seed = seed_value
		if rng.randi_range(1, 10) > 1:
			session.trap_random.seed = seed_value
			break
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_trap_choice())
	assert(session.execute(GameAction.choose(session.pending_interaction.id, "disarm")).accepted)
	assert(session.player_pos == START and not session.execute(GameAction.interact_trap(ID)).accepted)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).moved)
	_check_control(session, map)


func _check_control(session: GameSession, map: DungeonMap) -> void:
	assert(session.trap_state(map.entities_at(CELL.x, CELL.y)[0]) == "controlled")
	assert(session.trap_instance_state(ID).uses == 0)
	assert(not session.execute(GameAction.interact_trap("missing")).accepted)
	assert(session.execute(GameAction.interact_trap(ID)).accepted)
	assert(session.execute(GameAction.interact_trap(ID)).accepted)
	assert(session.trap_instance_state(ID).uses == 2)
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot())), {map.map_id: map})
	assert(restored != null and restored.trap_instance_state(ID).uses == 2)
	assert(restored.execute(GameAction.interact_trap(ID)).accepted)
	assert(restored.trap_instance_state(ID).uses == 3)
	assert(restored.execute(GameAction.move(Vector2i.LEFT)).moved)
	assert(not restored.execute(GameAction.interact_trap(ID)).accepted)

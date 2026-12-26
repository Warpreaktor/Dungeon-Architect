extends SceneTree

const CELL := Vector2i(3, 3)
const TRAP_ID := "stone_slab"


func _initialize() -> void:
	_test_visual_events()
	quit()


func _corridor(axis: Vector2i = Vector2i.RIGHT, trap_id: String = TRAP_ID) -> DungeonMap:
	var dungeon: DungeonMap = DungeonMap.create_blank(7, 7)
	for y in range(dungeon.height):
		for x in range(dungeon.width):
			dungeon.set_terrain(x, y, "wall")
	for offset in range(-2, 3):
		var cell: Vector2i = CELL + axis * offset
		dungeon.set_terrain(cell.x, cell.y, "floor")
	var origin: Vector2i = CELL - axis
	assert(dungeon.place_entity("player_spawn", origin.x, origin.y))
	assert(dungeon.place_entity("trap", CELL.x, CELL.y, {"trap_id": trap_id}))
	return dungeon


func _prepare(session: GameSession, detected: bool = false) -> void:
	var trap: TrapDefinition = TrapCatalog.get_trap(TRAP_ID)
	for member in session.party:
		member.perception = trap.detection_difficulty if detected else 0
		member.agility = 0
	session.trap_random.seed = 19531


func _state(session: GameSession) -> Dictionary:
	var health: Array[int] = []
	for member in session.party:
		health.append(member.health)
	return {"health": health, "position": session.player_pos, "steps": session.steps,
		"rng": session.trap_random.state, "disarmed": session.disarmed_traps.duplicate(true),
		"discharged": session.discharged_traps.duplicate(true), "fallen_count": session.fallen_heroes.size()}


func _test_visual_events() -> void:
	var dungeon: DungeonMap = _corridor()
	var entity: Dictionary = dungeon.entities_at(CELL.x, CELL.y)[0]
	var session: GameSession = GameSession.start_for_party(dungeon, ["greb", "varg"])
	_prepare(session)
	assert(not session.move_by(1, 0) and session.has_pending_trap_choice())
	assert(not session.has_trap_visual_events())
	assert(session.resolve_pending_trap_choice("forward"))
	var result: Dictionary = _state(session)
	var events: Array[Dictionary] = session.take_trap_visual_events()
	assert(events.size() == 1 and events[0].effect == "scene/stone_slab" and events[0].cell == CELL)
	assert(_state(session) == result and session.take_trap_visual_events().is_empty())
	var restored: GameSession = GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot())), {dungeon.map_id: dungeon})
	assert(restored != null and restored.trap_state(entity) == "discharged")
	assert(not restored.has_trap_visual_events())
	assert(restored.move_by(-1, 0) and not restored.has_trap_visual_events())
	assert(restored.enter_map(_corridor(Vector2i.DOWN)))
	assert(restored.enter_map(dungeon) and not restored.has_trap_visual_events())
	assert(restored.trap_state(entity) == "discharged")
	assert(restored.move_by(1, 0) and not restored.has_trap_visual_events())

	var detected: GameSession = GameSession.start_for(dungeon)
	_prepare(detected, true)
	assert(not detected.move_by(1, 0) and detected.last_move_detected_trap)
	assert(not detected.move_by(1, 0) and detected.has_pending_trap_choice())
	assert(not detected.resolve_pending_trap_choice("disarm"))
	assert(detected.has_trap_visual_events() and detected.trap_state(entity) == "armed")
	detected.take_trap_visual_events()
	assert(not detected.move_by(1, 0) and detected.has_pending_trap_choice())
	assert(detected.resolve_pending_trap_choice("avoid"))
	var detected_events := detected.take_trap_visual_events()
	assert(detected_events.size() == 1 and detected_events[0].effect == events[0].effect and detected_events[0].cell == CELL)

	var safe: GameSession = GameSession.start_for(dungeon)
	_prepare(safe, true)
	var trap: TrapDefinition = TrapCatalog.get_trap(TRAP_ID)
	safe.hero.agility = trap.disarm_difficulty
	for seed_value in range(100):
		safe.trap_random.seed = seed_value
		if safe.trap_random.randi_range(1, trap.check_die_sides) > 1:
			safe.trap_random.seed = seed_value
			break
	assert(not safe.move_by(1, 0) and safe.last_move_detected_trap)
	assert(not safe.move_by(1, 0) and safe.has_pending_trap_choice())
	assert(not safe.resolve_pending_trap_choice("disarm"))
	assert(safe.trap_state(entity) == "disarmed" and not safe.has_trap_visual_events())
	assert(safe.move_by(1, 0) and not safe.has_trap_visual_events())

	var old: GameSession = GameSession.start_for(_corridor(Vector2i.RIGHT, "spikes"))
	_prepare(old)
	assert(old.move_by(1, 0))
	var old_events := old.take_trap_visual_events()
	assert(old_events.size() == 1 and old_events[0].effect == "scene/spikes" and old_events[0].cell == CELL)

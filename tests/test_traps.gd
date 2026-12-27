extends SceneTree


func _initialize() -> void:
	assert(TrapCatalog.has("spikes"))
	var trap: TrapDefinition = TrapCatalog.get_trap("spikes")
	assert(trap != null)
	assert(trap.effective_direct_damage_range().maximum > 0)
	assert(trap.overworld_status_id == "bleeding")
	assert(trap.overworld_status_ticks == 2)
	assert(trap.overworld_status_interval_steps == 4)

	var dungeon := DungeonMap.create_blank(10, 5)
	for y in range(dungeon.height):
		for x in range(dungeon.width):
			if y != 2:
				dungeon.set_terrain(x, y, "wall")
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("trap", 2, 2, {"trap_id": "spikes"}))
	var trap_entity: Dictionary = dungeon.entities_at(2, 2)[0]
	assert(DungeonMap.trap_id(trap_entity) == "spikes")
	assert(DungeonMap.is_entity_hidden(trap_entity))
	assert(DungeonMap.is_entity_hidden({"type": "trap", "properties": {}}))
	assert(not DungeonMap.is_entity_hidden({"type": "trap", "properties": {"hidden": false}}))
	for kind in ["monster", "chest"]:
		assert(not DungeonMap.is_entity_hidden({"type": kind, "properties": {}}))
		assert(DungeonMap.is_entity_hidden({"type": kind, "properties": {"hidden": true}}))
	var saved_json := JSON.stringify(dungeon.to_dict())
	var restored: DungeonMap = DungeonMap.from_dict(JSON.parse_string(saved_json))
	assert(restored != null)
	var restored_trap: Dictionary = restored.entities_at(2, 2)[0]
	assert(DungeonMap.trap_id(restored_trap) == "spikes")
	assert(JSON.stringify(restored.to_dict()) == saved_json)

	var session := GameSession.start_for(restored)
	assert(session != null)
	session.hero.perception = trap.detection_difficulty - 1
	assert(DungeonMap.is_entity_hidden(restored_trap))
	assert(session.is_entity_hidden_from_hero(restored_trap))
	session.hero.vision_bonus = 1
	session.hero.vision_phases = 1
	assert(not session.is_entity_hidden_from_hero(restored_trap))
	session.hero.advance_phase_effects()
	assert(session.is_entity_hidden_from_hero(restored_trap))
	var max_hp: int = session.hero.max_health
	for seed_value in range(100):
		session.trap_random.seed = seed_value
		if session.trap_random.randi_range(1, trap.check_die_sides) + session.hero.effective_agility() < trap.avoidance_difficulty:
			session.trap_random.seed = seed_value
			break
	assert(session.move_by(1, 0))
	assert(session.player_pos == Vector2i(2, 2))
	var direct := max_hp - session.hero.health
	var direct_range := trap.effective_direct_damage_range()
	assert(direct >= direct_range.minimum and direct <= direct_range.maximum)
	var periodic_range := trap.effective_overworld_status_damage_range()
	assert(session.is_trap_disarmed(restored_trap))


	assert(session.move_by(-1, 0))
	assert(session.move_by(1, 0))
	assert(session.move_by(-1, 0))
	assert(session.hero.health == max_hp - direct)
	assert(session.move_by(1, 0))
	var first_tick := max_hp - direct - session.hero.health
	assert(first_tick >= periodic_range.minimum and first_tick <= periodic_range.maximum)


	assert(session.move_by(-1, 0))
	assert(session.move_by(1, 0))
	assert(session.move_by(-1, 0))
	assert(session.hero.health == max_hp - direct - first_tick)
	assert(session.move_by(1, 0))
	var second_tick := max_hp - direct - first_tick - session.hero.health
	assert(second_tick >= periodic_range.minimum and second_tick <= periodic_range.maximum)


	assert(session.move_by(-1, 0))
	assert(session.move_by(1, 0))
	assert(session.move_by(-1, 0))
	assert(session.move_by(1, 0))
	assert(session.hero.health == max_hp - direct - first_tick - second_tick)

	print("Trap tests passed")
	quit()

extends SceneTree

const SPIRIT_ID := "lost_spirit"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_model()
	_test_runtime()

	print("DA-11.01.4: spirit catalogue, map restrictions, encounter and editor history OK")
	quit()


func _test_model() -> void:
	var spirit := MonsterCatalog.get_monster(SPIRIT_ID)
	assert(MonsterCatalog.has(SPIRIT_ID) and MonsterCatalog.list_placeable_ids().has(SPIRIT_ID))
	assert(spirit.monster_id == SPIRIT_ID and spirit.icon != null and spirit.portrait != null)
	var map := DungeonMap.create_blank(32, 16)
	assert(not map.to_dict().has("monster_no_wander_cells"))
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("monster", 10, 10, {"monster_id": SPIRIT_ID}))
	assert(map.place_entity("monster", 15, 10, {"monster_id": SPIRIT_ID}))
	var entity: Dictionary = map.entities_at(10, 10)[0]
	var id := str(entity["id"])
	var profile := MonsterGroupMovement.for_entity(entity, map)
	assert(profile.ethereal and profile.radius == 32)
	assert(is_equal_approx(profile.step_seconds, GameSession.PLAYER_STEP_SECONDS * 2.0))
	assert(map.set_monster_wander_forbidden(Vector2i(11, 10), true))
	assert(map.set_terrain(10, 9, "wall"))
	assert(map.set_monster_wander_forbidden(Vector2i(10, 9), true))
	assert(not map.set_monster_wander_forbidden(Vector2i(-1, 10), true))
	assert(not map.set_monster_wander_forbidden(Vector2i(11, 10), true))
	var state := MonsterMovementState.new(map.map_id, id, Vector2i(10, 10))
	var free_cell := func(_cell: Vector2i) -> bool: return true
	assert(not state.can_step_to(map, profile.radius, Vector2i(10, 9), true))
	assert(not state.can_step_to(map, profile.radius, Vector2i(11, 10), false))
	assert(map.set_monster_wander_forbidden(Vector2i(10, 9), false))
	assert(state.can_step_to(map, profile.radius, Vector2i(10, 9), true))
	assert(not state.can_step_to(map, profile.radius, Vector2i(10, 9), false))
	assert(state.commit_step(map, profile.radius, Vector2i(10, 9), free_cell, true))
	assert(map.move_existing("monster", id, Vector2i(10, 10), Vector2i(9, 10)))
	assert(map.entities_at(9, 10)[0]["id"] == id)
	assert(map.set_monster_loot(id, [], 0, false, true))
	assert(MonsterGroupMovement.for_entity(map.entities_at(9, 10)[0], map).radius == 0)
	var raw: Dictionary = map.to_dict().duplicate(true)
	var restored := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(raw)))
	assert(restored != null and restored.is_monster_wander_forbidden(Vector2i(11, 10)))
	assert(DungeonMap.monster_party_ids(restored.entities_at(9, 10)[0]) == [SPIRIT_ID])
	assert(restored.entities_at(9, 10)[0]["id"] == id and DungeonMap.is_entity_hidden(restored.entities_at(9, 10)[0]))
	assert(restored.erase_at(9, 10) and restored.entities_at(9, 10).is_empty())
	assert(restored.is_monster_wander_forbidden(Vector2i(11, 10)))
	assert(map.place_entity(SlidingPlates.TRIGGER, 4, 4))
	var runtime := map.copy_for_play()
	assert(runtime != null and runtime != map and runtime.is_monster_wander_forbidden(Vector2i(11, 10)))
	for invalid in [[{"x": -1, "y": 4}], [{"x": 32, "y": 1}], [{"x": 2.5, "y": 1}], [{"x": "2", "y": 1}], ["bad"], {}]:
		var bad := raw.duplicate(true)
		bad["monster_no_wander_cells"] = invalid
		assert(DungeonMap.from_dict(bad) == null)
	raw.erase("monster_no_wander_cells")
	assert(DungeonMap.from_dict(raw) != null)


func _test_runtime() -> void:
	var map := DungeonMap.create_blank(12, 12)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("monster", 6, 6, {"monster_id": SPIRIT_ID}))
	assert(map.place_entity("monster", 10, 10, {"monster_id": SPIRIT_ID}))
	var entity: Dictionary = map.entities_at(6, 6)[0]
	var hidden: Dictionary = map.entities_at(10, 10)[0]
	assert(map.set_monster_loot(str(hidden["id"]), [], 0, false, true))
	assert(map.set_terrain(5, 6, "wall"))
	assert(map.place_entity("door", 4, 6))
	for cell in [Vector2i(6, 5), Vector2i(6, 7), Vector2i(7, 6), Vector2i(5, 5), Vector2i(5, 7)]:
		assert(map.set_monster_wander_forbidden(cell, true))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11014
	var session := GameSession.start_for(map, "varg", false, rng)
	var state := session.monster_movement_state(str(entity["id"]))
	state.pause_remaining = 0.0
	assert(session.advance_monsters(1.0 / 60.0))
	assert(state.target_cell == Vector2i(5, 6))
	assert(is_equal_approx(state.step_duration, GameSession.PLAYER_STEP_SECONDS * 2.0))
	session.advance_monsters(state.step_duration)
	assert(state.current_cell == Vector2i(5, 6))
	assert(map.get_terrain(5, 6) == "wall")
	assert(map.set_monster_wander_forbidden(Vector2i(6, 6), true))
	state.pause_remaining = 0.0
	assert(session.advance_monsters(1.0 / 60.0))
	assert(state.target_cell == Vector2i(4, 6))
	session.advance_monsters(state.step_duration)
	assert(state.current_cell == Vector2i(4, 6))
	assert(not session.is_entity_removed(map.entities_at(4, 6)[0]))
	assert(session.monster_movement_state(str(hidden["id"])).current_cell == Vector2i(10, 10))
	assert(session.player_pos == Vector2i(2, 2) and session.steps == 0)
	var encounter_map := DungeonMap.create_blank(6, 6)
	assert(encounter_map.place_entity("player_spawn", 2, 2))
	assert(encounter_map.place_entity("monster", 3, 2, {"monster_id": SPIRIT_ID}))
	var encounter := GameSession.start_for(encounter_map, "varg")
	assert(encounter.execute(GameAction.move(Vector2i.RIGHT)).status == GameActionResult.Status.BATTLE_STARTED)
	assert(encounter.pending_monster_definitions()[0].monster_id == SPIRIT_ID)
	assert(encounter.active_combat != null)
	assert(not encounter.active_combat.battle_state.get_enemy().action_chain.is_empty())

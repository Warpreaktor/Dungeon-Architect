extends SceneTree


func _initialize() -> void:
	_test_profiles()
	_test_secret_isolation()
	_test_door_roundtrip()
	_test_unlocked_trap()
	print("Dungeon generation decoration: OK")
	quit()


func _test_profiles() -> void:
	for id in DungeonGenerationCatalog.list_ids():
		var profile := DungeonGenerationCatalog.definition(id)
		var old_chance := profile.door_chance
		var totals := [0, 0]
		for seed_value in range(24):
			profile.door_chance = 0.0
			var plain: DungeonGenerationDraft = DungeonGenerationService.generate(DungeonGenerationParameters.prepare(Vector2i(32, 32), id, seed_value)["parameters"])["draft"]
			profile.door_chance = 1.0
			var decorated: DungeonGenerationDraft = DungeonGenerationService.generate(DungeonGenerationParameters.prepare(Vector2i(32, 32), id, seed_value)["parameters"])["draft"]
			assert(plain.map_data.terrain == decorated.map_data.terrain)
			assert(plain.graph.to_dict() == decorated.graph.to_dict())
			assert(plain.map_data.entities.size() == 2 + plain.secret_gates.size())
			assert(decorated.map_data.metadata["theme"] == DungeonMap.DEFAULT_THEME)
			var reach := DungeonReachability.analyze(decorated.map_data)
			assert(DungeonDiagnostics.analyze(decorated.map_data, reach).is_empty())
			assert(reach["reachable"] == DungeonReachability.analyze(plain.map_data)["reachable"])
			for entity in decorated.map_data.entities:
				if entity["type"] == "door" and not DungeonMap.is_secret_door(entity):
					assert(LockCatalog.required_key(entity) == LockCatalog.UNLOCKED)
					assert(decorated.map_data.narrow_passage_axis(Vector2i(entity["x"], entity["y"])) != Vector2i.ZERO)
					totals[1] += 1
			profile.door_chance = old_chance
			var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), id, seed_value)["parameters"]
			var first: DungeonGenerationDraft = DungeonGenerationService.generate(parameters)["draft"]
			var second: DungeonGenerationDraft = DungeonGenerationService.generate(parameters)["draft"]
			assert(first.map_data.to_dict() == second.map_data.to_dict())
			totals[0] += first.map_data.entities.size() - 2 - first.secret_gates.size()
		assert(totals[0] > 0 and totals[1] > totals[0])
		print(id, ": doors default/full ", totals)
		var invalid := profile.duplicate() as DungeonGenerationProfile
		invalid.theme = "unknown_theme"
		assert(invalid.validation_error() == "invalid_theme")
		invalid.theme = profile.theme
		invalid.door_chance = -1.0
		assert(invalid.validation_error() == "invalid_probability")


func _test_secret_isolation() -> void:
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var count := profile.secret_area_count
	var chance := profile.door_chance
	profile.secret_area_count = 2
	profile.door_chance = 1.0
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(32, 32), "catacombs", 42)["parameters"]
	profile.secret_area_count = count
	profile.door_chance = chance
	var draft: DungeonGenerationDraft = DungeonGenerationService.generate(parameters)["draft"]
	assert(draft.secret_gates.size() == 2)
	var reach := DungeonReachability.analyze(draft.map_data)
	assert(reach["reachable"].has(draft.area_centers[draft.graph.exit_id]))
	for area in draft.secret_gates:
		var gate: Vector2i = draft.secret_gates[area]
		assert(draft.map_data.get_terrain(gate.x, gate.y) == "floor")
		assert(DungeonMap.is_secret_door(draft.map_data.entities_at(gate.x, gate.y)[0]))
		assert(not reach["reachable"].has(draft.area_centers[area]))
		assert(reach["possible"].has(draft.area_centers[area]))


func _test_door_roundtrip() -> void:
	var dungeon := DungeonMap.create_blank(8, 5)
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("door", 2, 2, {"lock_id": LockCatalog.UNLOCKED}, "free"))
	assert(dungeon.place_entity("door", 3, 2, {}, "locked"))
	assert(dungeon.place_entity("stairs_down", 4, 2))
	var raw: Dictionary = JSON.parse_string(JSON.stringify(dungeon.to_dict()))
	var loaded := DungeonMap.from_dict(raw)
	assert(loaded.metadata["theme"] == DungeonMap.DEFAULT_THEME)
	var free_door: Dictionary = loaded.entities_at(2, 2)[0]
	assert(LockCatalog.required_key(free_door) == LockCatalog.UNLOCKED)
	assert(LockCatalog.required_key(loaded.entities_at(3, 2)[0]) == "key")
	assert(LockCatalog.required_key({"properties": {"lock_id": ""}}) == "key")
	assert(LockCatalog.required_key({}) == "key")
	var session := GameSession.start_for(loaded)
	session._receive_item("key_red", 1)
	var inventory := session.carried_items.duplicate(true)
	assert(session.move_by(1, 0))
	assert(session.is_entity_removed(free_door) and session.carried_items == inventory)
	assert(not session.move_by(1, 0))
	assert(session.carried_items == inventory)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {loaded.map_id: loaded})
	assert(restored != null and restored.is_entity_removed(free_door))
	assert(int(restored.carried_items.get("key_red", 0)) == 1 and int(restored.carried_items.get("key", 0)) == 0)
	restored._receive_item("key", 1)
	assert(restored.move_by(1, 0))
	assert(restored.move_by(1, 0) and restored.is_completed)
	assert(loaded.set_door_lock("free", "key_red"))
	assert(loaded.set_door_lock("free", LockCatalog.UNLOCKED))
	assert(LockCatalog.required_key(free_door) == LockCatalog.UNLOCKED)


func _test_unlocked_trap() -> void:
	var dungeon := DungeonMap.create_blank(7, 7)
	assert(dungeon.place_entity("player_spawn", 1, 2))
	assert(dungeon.place_entity("door", 2, 2, {"lock_id": LockCatalog.UNLOCKED}, "free_trap"))
	assert(dungeon.attach_door_trap("free_trap", "door_crossbow"))
	var session := GameSession.start_for(dungeon)
	session.trap_random.seed = 207
	var inventory := session.carried_items.duplicate(true)
	assert(not session.move_by(1, 0))
	assert(session.has_pending_door_trap())
	assert(session.resolve_pending_door_trap())
	assert(session.carried_items == inventory)
	assert(session.is_entity_removed(dungeon.entities_at(2, 2)[0]))

extends SceneTree


func _initialize() -> void:
	var fixtures := TrapCatalog.read_directory("res://tests/fixtures/trap_extensions")
	assert(fixtures.size() == 2)
	TrapCatalog.list_ids()
	for id in fixtures:
		assert(not TrapCatalog.has(id))
	TrapCatalog._definitions.merge(fixtures)
	for id in fixtures:
		_check(id)
	print("Trap extensions OK")
	quit()


func _check(id: String) -> void:
	var map := DungeonMap.create_blank(12, 12)
	var a := Vector2i(2, 2)
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("stairs_down", 10, 10))
	assert(map.place_edge_trap(id, a, a + Vector2i.RIGHT, {}, "probe"))
	var play := GameSession.start_for(map)
	var baseline := play.hero.health
	var estimate := DungeonTrapDanger.estimate(TrapCatalog.definition(id), play, true)
	assert(play.trap_states.is_empty() and play.hero.health == baseline)
	assert(play.move_by(1, 0))
	assert(baseline - play.hero.health == estimate.crossing.hp_loss)
	var raw: Variant = JSON.parse_string(JSON.stringify(play.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(raw, {map.map_id: map})
	assert(restored != null and restored.trap_state(map.edge_traps()[0]) == "discharged")
	if id == "drain":
		assert(restored.trap_states.probe.hits == 1)
	var params := DungeonTrapParameters.prepare("sapper_nightmare", {"trap_weights": {id: 1.0}, "pattern_weights": {"edge_single": 1.0}, "density": 1.0, "max_traps": 5, "danger_budget_multiplier": 10.0, "entrance_protection_distance": 1})
	assert(params.ok)
	var grid := DungeonTrapGeometry.analyze(map, params.parameters)
	assert(grid.edge_axes(Vector2i(6, 6)).size() == 2)
	var draft := DungeonTrapGenerationService.generate(map, params.parameters, 19)
	assert(draft.ok and draft.draft.type_counts.get(id, 0) > 0)
	var profile := load("res://data/adventure/progression.tres") as AdventureProgressionProfile
	assert(id in profile.unlocked_trap_ids(100))

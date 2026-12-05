extends "res://tests/dungeon_trap_acceptance_matrix.gd"


func _initialize() -> void:
	DungeonTrapGenerationService.prepare()
	var map := DungeonMap.create_blank(30, 20)
	map.map_id = "trap_acceptance_arena"
	map.display_name = map.map_id
	assert(map.place_entity("player_spawn", 1, 10, {}, "entry"))
	assert(map.place_entity("stairs_down", 28, 10, {}, "exit"))
	assert(map.place_population_monster(["skeleton", "skeleton"], Vector2i(15, 10), "group"))
	for cell in [Vector2i(7, 4), Vector2i(22, 4), Vector2i(7, 15), Vector2i(22, 15)]:
		assert(map.place_entity("chest", cell.x, cell.y, {}, "reward_%d_%d" % [cell.x, cell.y]))
	var source := GameSession.create_forecast_party(["volcha", "petushan"])
	var before := map.to_dict().duplicate(true)
	var party_before := source.party_state_snapshot()
	var entries: Array[Vector2i] = [Vector2i(1, 10)]
	var cases := 0
	for distribution in DungeonDistributionCatalog.list_ids():
		var variants := {}
		for profile_id in DungeonTrapCatalog.list_ids():
			var parameters: DungeonTrapParameters = DungeonTrapParameters.prepare(profile_id, {"distribution_id": distribution}).parameters
			for seed_value in SEEDS:
				var started := Time.get_ticks_usec()
				var result := DungeonTrapGenerationService.generate(map, parameters, seed_value, source, DungeonHeroForecast.PROFILE, entries, [], null, false, true)
				var elapsed := (Time.get_ticks_usec() - started) / 1000.0
				var context := "%s/%s/%d" % [distribution, profile_id, seed_value]
				assert(result.ok, context)
				_check_result(map, parameters, entries, result, context)
				var draft: Dictionary = result.draft
				if profile_id == DungeonTrapCatalog.list_ids()[-1]:
					var cells: Array[Vector2i] = []
					for placement: Dictionary in draft.floor_traps + draft.door_traps:
						cells.append(placement.cell)
					cells.sort()
					variants[str(cells)] = true
					if seed_value == SEEDS[0]:
						assert(result == DungeonTrapGenerationService.generate(map, parameters, seed_value, source, DungeonHeroForecast.PROFILE, entries, [], null, false, true))
				print("TRAP ARENA ", JSON.stringify({"seed": str(seed_value), "distribution": distribution, "profile": profile_id,
					"count": draft.placed_count, "patterns": draft.pattern_counts, "types": draft.type_counts,
					"budget": draft.budget, "density": result.diagnostics.density, "ms": elapsed}))
				cases += 1
		assert(variants.size() > 1, str(variants))
	assert(map.to_dict() == before and source.party_state_snapshot() == party_before)
	print("Dungeon trap arena: ", cases, " cases OK")
	quit()

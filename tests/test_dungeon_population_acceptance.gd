extends SceneTree

const SEEDS := [-9007199254740993, 42, 9007199254740993]


func _initialize() -> void:
	var cases := 0
	var manual := DungeonMap.create_blank(35, 35)
	assert(manual.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(manual.place_entity("stairs_down", 33, 33, {}, "exit"))
	assert(manual.place_entity("monster", 8, 8, {"monster_id": "skeleton"}, "author"))
	assert(manual.place_population_monster(["skeleton"], Vector2i(12, 12), "automatic"))
	cases += _check_map(manual, "manual")
	for layout in DungeonGenerationCatalog.list_ids():
		var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), layout, "42")
		assert(prepared["ok"])
		var generated := DungeonGenerationService.generate(prepared["parameters"])
		assert(generated["ok"], layout)
		cases += _check_map(generated["draft"].map_data, layout)
	var tiny := DungeonMap.create_blank(1, 1)
	assert(tiny.place_entity("player_spawn", 0, 0))
	for profile in DungeonPopulationCatalog.list_ids():
		var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare(profile)["parameters"]
		var result := DungeonPopulationService.generate(tiny, parameters, 42)
		assert(result["ok"] and result["draft"]["placed_count"] == 0)
		cases += 1
	var large := DungeonMap.create_blank(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)
	assert(large.place_entity("player_spawn", 1, 1))
	assert(large.place_entity("stairs_down", large.width - 2, large.height - 2))
	for profile in DungeonPopulationCatalog.list_ids():
		var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare(profile)["parameters"]
		var memory_before := OS.get_static_memory_usage()
		var started := Time.get_ticks_usec()
		var result := DungeonPopulationService.generate(large, parameters, 42)
		var elapsed := Time.get_ticks_usec() - started
		assert(result["ok"] and result["draft"]["placed_count"] > 0)
		assert(DungeonPopulationService.validate_draft(large, parameters, result["draft"])["ok"])
		print("POPULATION BENCH ", JSON.stringify({"profile": profile, "size": large.width, "monsters": result["draft"]["placed_count"], "generation_ms": elapsed / 1000.0, "retained_bytes": OS.get_static_memory_usage() - memory_before, "static_peak_bytes": OS.get_static_memory_peak_usage()}))
		cases += 1
	print("Dungeon population acceptance: ", cases, " cases OK")
	quit()


func _check_map(dungeon: DungeonMap, label: String) -> int:
	var before := dungeon.to_dict().duplicate(true)
	var count := 0
	for profile in DungeonPopulationCatalog.list_ids():
		var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare(profile)["parameters"]
		var settings: Dictionary = parameters.to_dict()["settings"]
		for value in SEEDS:
			for replace in [false, true]:
				var result := DungeonPopulationService.generate(dungeon, parameters, value, replace)
				assert(result["ok"], "%s %s %d" % [label, profile, value])
				var draft: Dictionary = result["draft"]
				assert(result == DungeonPopulationService.generate(dungeon, parameters, value, replace))
				assert(DungeonPopulationService.validate_draft(dungeon, parameters, draft, replace)["ok"])
				assert(draft["placed_count"] <= draft["planned_count"])
				assert(draft["replace_ids"].has("automatic") == (replace and dungeon.has_entity_id("automatic")))
				assert(not draft["replace_ids"].has("author"))
				var copy := dungeon.copy_for_population()
				var occupied := {}
				var placed := 0
				for encounter: Dictionary in draft["encounters"]:
					var cell: Vector2i = encounter["cell"]
					var party: Array[String] = encounter["party"]
					assert(dungeon.get_terrain(cell.x, cell.y) == "floor")
					assert(not occupied.has(cell) and not dungeon.has_entity_id(encounter["id"]))
					for existing in dungeon.entities_at(cell.x, cell.y):
						assert(draft["replace_ids"].has(existing["id"]) or DungeonRewardSourceCatalog.can_share_with_monster(existing))
					assert(not party.is_empty() and party.size() <= settings["max_group_size"])
					for member in party:
						assert(settings["monster_weights"].has(member) and not DungeonPopulationCatalog.requires_permission(member))
					occupied[cell] = true
					placed += party.size()
				assert(placed == draft["placed_count"])
				assert(copy.to_dict() == before and dungeon.to_dict() == before)
				count += 1
	return count

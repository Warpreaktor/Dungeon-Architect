extends SceneTree


func _initialize() -> void:
	_test_progressive_density_and_danger()
	_test_rewards_and_existing_hazards()
	_test_entry_context_and_validation()
	_test_no_spawn_and_cancel()
	_test_locked_route_and_portal()
	_test_generated_layouts()
	print("Dungeon population distribution: OK")
	quit()


func _parameters(distribution: String, overrides: Dictionary = {}) -> DungeonPopulationParameters:
	var settings := {"distribution_id": distribution, "density": 0.13, "encounter_density": -1.0, "entrance_protection_distance": 0, "encounter_min_distance": 1, "max_monsters": 50, "group_probability": 0.8, "max_group_size": 4, "monster_weights": {"skeleton": 1.0, "kadavr": 1.0}}
	settings.merge(overrides, true)
	var prepared := DungeonPopulationParameters.prepare("inferno", settings)
	assert(prepared["ok"], str(prepared))
	return prepared["parameters"]


func _test_progressive_density_and_danger() -> void:
	var dungeon := DungeonMap.create_blank(27, 27)
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	var progression := DungeonProgression.analyze(dungeon)
	var before := dungeon.to_dict().duplicate(true)
	var costs := DungeonRouteDifficulty.species_difficulties(["skeleton", "kadavr"])
	assert(costs["kadavr"] > costs["skeleton"], str(costs))
	var totals := {}
	for id in ["uniform", "progressive"]:
		var parameters := _parameters(id)
		var budget := DungeonPopulationBudget.calculate(dungeon, parameters)
		assert(budget["ok"] and budget["new_count"] == 50)
		var distribution: DungeonPopulationDistribution = budget["distribution"]
		for cell in budget["geometry"].area_cells():
			assert(is_equal_approx(budget["geometry"].depth_at(cell), progression.depth_at(cell)))
		var stats := {"depth": 0.0, "encounters": 0, "monsters": 0, "early_groups": 0, "late_groups": 0, "early_encounters": 0, "late_encounters": 0, "early_cost": 0.0, "late_cost": 0.0, "early_members": 0, "late_members": 0}
		for value in range(24):
			var plan := DungeonPopulationPlacement.place(budget, parameters, value)
			assert(plan["ok"] and plan["placed_count"] == 50, str(plan))
			assert(plan == DungeonPopulationPlacement.place(budget, parameters, value))
			stats["monsters"] += plan["placed_count"]
			for encounter: Dictionary in plan["encounters"]:
				var cell: Vector2i = encounter["cell"]
				var depth := progression.depth_at(cell)
				if id == "progressive":
					assert(depth >= DungeonDistributionCatalog.definition(id).population_quiet_depth)
				assert(encounter["party"].size() <= distribution.group_limit_at(cell, 4))
				stats["depth"] += depth
				stats["encounters"] += 1
				var region := "early" if depth < 0.4 else ("late" if depth >= 0.7 else "")
				if region.is_empty():
					continue
				stats[region + "_encounters"] += 1
				stats[region + "_groups"] += int(encounter["party"].size() > 1)
				for member in encounter["party"]:
					stats[region + "_cost"] += costs[member]
					stats[region + "_members"] += 1
		stats["depth"] /= stats["encounters"]
		assert(stats["early_encounters"] > 0 and stats["late_encounters"] > 0)
		stats["early_groups"] = float(stats["early_groups"]) / stats["early_encounters"]
		stats["late_groups"] = float(stats["late_groups"]) / stats["late_encounters"]
		stats["early_cost"] /= stats["early_members"]
		stats["late_cost"] /= stats["late_members"]
		totals[id] = stats
		print("Population ", id, ": ", stats)
	var uniform: Dictionary = totals["uniform"]
	var progressive: Dictionary = totals["progressive"]
	assert(progressive["depth"] > uniform["depth"] + 0.06, str(totals))
	assert(progressive["late_groups"] > progressive["early_groups"], str(totals))
	assert(progressive["late_cost"] > progressive["early_cost"], str(totals))
	assert(progressive["monsters"] == uniform["monsters"] and dungeon.to_dict() == before)


func _test_rewards_and_existing_hazards() -> void:
	var dungeon := DungeonMap.create_blank(42, 3)
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(dungeon.place_entity("chest", 5, 1, {}, "free_reward"))
	assert(dungeon.place_entity("chest", 32, 1, {}, "deep_reward"))
	assert(dungeon.place_entity("monster", 16, 1, {"monster_id": "kadavr"}, "author"))
	var parameters := _parameters("progressive", {"density": 1.0, "max_monsters": 100, "group_probability": 0.0, "monster_weights": {"skeleton": 1.0}})
	var before := dungeon.to_dict().duplicate(true)
	var budget := DungeonPopulationBudget.calculate(dungeon, parameters)
	assert(budget["ok"])
	var distribution: DungeonPopulationDistribution = budget["distribution"]
	assert(distribution.quality_at(Vector2i(6, 1)) < 0.0)
	assert(distribution.quality_at(Vector2i(5, 1)) < 0.0)
	assert(distribution.quality_at(Vector2i(32, 1)) > 0.0)
	assert(distribution.quality_at(Vector2i(31, 1)) > 0.0)
	assert(distribution.quality_at(Vector2i(31, 1)) > distribution.quality_at(Vector2i(8, 1)))
	assert(distribution.quantity_share_at(Vector2i(31, 1)) > distribution.quantity_share_at(Vector2i(30, 1)))
	var progression := DungeonProgression.analyze(dungeon)
	var profile := DungeonDistributionCatalog.definition("progressive")
	assert(distribution.quality_at(Vector2i(18, 1)) > profile.quality_ceiling(progression.depth_at(Vector2i(18, 1))))
	var plan := DungeonPopulationService.generate(dungeon, parameters, 10)
	assert(plan["ok"] and plan["draft"]["retained_count"] == 1)
	assert(dungeon.to_dict() == before)
	for encounter in plan["draft"]["encounters"]:
		assert(encounter["cell"] not in [Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(16, 1)])


func _test_entry_context_and_validation() -> void:
	var dungeon := DungeonMap.create_blank(42, 3)
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	var parameters := _parameters("progressive", {"group_probability": 0.0, "monster_weights": {"skeleton": 1.0}, "max_monsters": 8})
	var entries: Array[Vector2i] = [Vector2i(40, 1)]
	var generated := DungeonPopulationService.generate(dungeon, parameters, -99, false, entries)
	assert(generated["ok"] and generated["draft"]["placed_count"] > 0)
	assert(generated == DungeonPopulationService.generate(dungeon, parameters, -99, false, entries))
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, generated["draft"], false, entries)["ok"])
	var changed: Dictionary = generated["draft"].duplicate(true)
	changed["encounters"][0]["cell"] = Vector2i(39, 1)
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed, false, entries)["error"] == "invalid_position")
	changed = generated["draft"].duplicate(true)
	changed["distribution_id"] = "uniform"
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed, false, entries)["error"] == "invalid_distribution")
	changed = generated["draft"].duplicate(true)
	changed["algorithm_version"] -= 1
	assert(DungeonPopulationService.validate_draft(dungeon, parameters, changed, false, entries)["error"] == "invalid_version_or_seed")


func _test_no_spawn_and_cancel() -> void:
	var dungeon := DungeonMap.create_blank(17, 17)
	var parameters := _parameters("progressive")
	var before := dungeon.to_dict().duplicate(true)
	var plan := DungeonPopulationService.generate(dungeon, parameters, 17)
	assert(plan["ok"] and plan["draft"]["placed_count"] > 0)
	assert(dungeon.to_dict() == before)
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	assert(DungeonPopulationService.generate(dungeon, parameters, 17, false, [], [], {}, cancellation)["error"] == "cancelled")
	assert(not DungeonPopulationParameters.prepare("inferno", {"distribution_id": "missing"})["ok"])


func _test_locked_route_and_portal() -> void:
	var dungeon := DungeonMap.create_blank(82, 3)
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(dungeon.place_entity("door", 40, 1, {"lock_id": "key"}, "locked"))
	var parameters := _parameters("progressive", {"density": 1.0, "group_probability": 0.0, "monster_weights": {"skeleton": 1.0}})
	var closed := DungeonPopulationService.generate(dungeon, parameters, 42)
	assert(closed["ok"])
	for encounter in closed["draft"]["encounters"]:
		assert(encounter["cell"].x < 40)
	var keys := {"key": 1}
	var opened := DungeonPopulationService.generate(dungeon, parameters, 42, false, [], [], keys)
	assert(opened["ok"])
	assert(opened["draft"]["encounters"].any(func(encounter: Dictionary) -> bool: return encounter["cell"].x > 40))
	assert(keys == {"key": 1})
	assert(dungeon.place_entity("portal_local", 2, 1, {"color": "blue"}, "portal_a"))
	assert(dungeon.place_entity("portal_local", 79, 1, {"color": "blue"}, "portal_b"))
	var budget := DungeonPopulationBudget.calculate(dungeon, parameters)
	assert(budget["ok"])
	var geometry: DungeonPopulationGeometry = budget["geometry"]
	var progression := DungeonProgression.analyze(dungeon)
	assert(geometry.depth_at(Vector2i(80, 1)) == progression.depth_at(Vector2i(80, 1)))
	assert(geometry.depth_at(Vector2i(80, 1)) < geometry.depth_at(Vector2i(36, 1)))
	assert(budget["distribution"].quality_at(Vector2i(80, 1)) < 0.0)


func _test_generated_layouts() -> void:
	var cases := 0
	for layout in DungeonGenerationCatalog.list_ids():
		var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), layout, "42")
		assert(prepared["ok"])
		var generated := DungeonGenerationService.generate(prepared["parameters"])
		assert(generated["ok"], layout)
		var dungeon: DungeonMap = generated["draft"].map_data
		var before := dungeon.to_dict().duplicate(true)
		for profile in DungeonPopulationCatalog.list_ids():
			var parameters: DungeonPopulationParameters = DungeonPopulationParameters.prepare(profile, {"distribution_id": "progressive"})["parameters"]
			for seed_value in [42, -99]:
				var plan := DungeonPopulationService.generate(dungeon, parameters, seed_value)
				assert(plan["ok"], str([layout, profile, plan]))
				assert(plan["draft"]["distribution_id"] == "progressive")
				assert(DungeonPopulationService.validate_draft(dungeon, parameters, plan["draft"])["ok"])
				cases += 1
		assert(dungeon.to_dict() == before)
	print("Progressive generated layouts: ", cases, " cases OK")

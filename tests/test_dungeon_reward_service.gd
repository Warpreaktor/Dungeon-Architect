extends SceneTree


func _initialize() -> void:
	_test_drafts()
	_test_replace()
	_test_limits_and_context()
	_test_source_filter()
	_test_empty_and_cancel()
	_test_worker()
	print("Dungeon reward service: OK")
	quit()


func _map() -> DungeonMap:
	var map := DungeonMap.create_blank(24, 12)
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 23):
		for y in range(1, 11):
			assert(map.set_terrain(x, y, "floor"))
	assert(map.place_entity("player_spawn", 1, 5, {}, "start"))
	assert(map.place_entity("stairs_down", 22, 5, {}, "exit"))
	assert(map.place_entity("monster", 10, 5, {"monster_id": "skeleton"}, "guard"))
	assert(map.place_entity("chest", 4, 5, {}, "author"))
	assert(map.set_chest_contents("author", ["key", "gold"], 10))
	return map


func _parameters(overrides: Dictionary = {}) -> DungeonTreasureParameters:
	var settings := {"source_density": 0.2, "max_sources": 12, "budget_multiplier": 4.0}
	settings.merge(overrides, true)
	var result := DungeonTreasureParameters.prepare("treasury", settings)
	assert(result.ok)
	return result.parameters


func _test_drafts() -> void:
	var map := _map()
	var before := map.to_dict().duplicate(true)
	var parameters := _parameters()
	var reserved: Array[Vector2i] = [Vector2i(12, 4)]
	var generated_count := 0
	for profile_id in DungeonDistributionCatalog.list_ids():
		for seed_value in [-9223372036854775807 - 1, 0, 29]:
			seed(12345)
			var expected := randi()
			seed(12345)
			var result := DungeonRewardService.generate(map, parameters, seed_value, false, "inferno", profile_id, null, DungeonHeroForecast.PROFILE, [], reserved)
			assert(result.ok, str(result))
			assert(randi() == expected)
			var draft: Dictionary = result.draft
			assert(draft.seed == seed_value and draft.distribution_id == profile_id)
			assert(draft.replace_ids.is_empty())
			assert(draft.placements.size() > 0)
			assert(draft.diagnostics.placed_value <= draft.diagnostics.available + 0.000001)
			var ids := {}
			for placement in draft.placements:
				assert(not ids.has(placement.id) and not map.has_entity_id(placement.id))
				assert(placement.cell not in reserved)
				ids[placement.id] = true
			generated_count += draft.placements.size()
			assert(DungeonRewardService.validate_draft(map, parameters, draft, false, "inferno", profile_id, null, DungeonHeroForecast.PROFILE, [], reserved).ok)
			var altered := draft.duplicate(true)
			altered.placements[0].rewards[0].quantity += 1
			assert(not DungeonRewardService.validate_draft(map, parameters, altered, false, "inferno", profile_id, null, DungeonHeroForecast.PROFILE, [], reserved).ok)
			assert(map.to_dict() == before)
			assert(DungeonRewardService.generate(map, parameters, seed_value, false, "inferno", profile_id, null, DungeonHeroForecast.PROFILE, [], reserved) == result)
	print("Validated placements: ", generated_count)
	var original := DungeonRewardService.generate(map, parameters, 99)
	assert(original.ok)
	assert(map.place_entity("chest", 20, 1, {}, "later"))
	assert(DungeonRewardService.validate_draft(map, parameters, original.draft).error == "stale_map")


func _test_source_filter() -> void:
	var map := _map()
	var parameters := _parameters({"category_weights": {"consumable": 1.0}})
	var sources: Array[String] = ["alchemy_table"]
	var result := DungeonRewardService.generate(map, parameters, 42, false, "inferno", "progressive", null, DungeonHeroForecast.PROFILE, [], [], null, {}, sources)
	assert(result.ok and not result.draft.placements.is_empty(), str(result))
	assert(result.draft.source_ids == sources)
	for placement in result.draft.placements:
		assert(placement.source_id == "alchemy_table")
	assert(DungeonRewardService.validate_draft(map, parameters, result.draft, false, "inferno", "progressive", null, DungeonHeroForecast.PROFILE, [], [], null, {}, sources).ok)
	assert(not DungeonRewardService.validate_draft(map, parameters, result.draft, false, "inferno", "progressive").ok)
	var invalid: Array[String] = ["monster"]
	assert(DungeonRewardService.generate(map, parameters, 42, false, "inferno", "progressive", null, DungeonHeroForecast.PROFILE, [], [], null, {}, invalid).error == "invalid_sources")


func _test_replace() -> void:
	var map := _map()
	for index in range(4):
		assert(map.place_entity("chest", 6 + index, 2, {}, "old_%d" % index))
		var entity: Dictionary = map.entities_at(6 + index, 2)[0]
		entity.properties[DungeonRewardSourceOrigin.KEY] = DungeonRewardSourceOrigin.EDITOR
	assert(map.set_chest_contents("old_1", ["gold"], 3))
	assert(map.move_existing("chest", "old_2", Vector2i(8, 2), Vector2i(8, 3)))
	map.entities_at(9, 2)[0].properties[DungeonRewardSourceOrigin.KEY] = DungeonRewardSourceOrigin.SESSION
	var before := map.to_dict().duplicate(true)
	var parameters := _parameters()
	var addition := DungeonRewardService.generate(map, parameters, 11)
	var replacement := DungeonRewardService.generate(map, parameters, 11, true)
	assert(addition.ok and replacement.ok, str([addition.get("error"), replacement.get("error")]))
	assert(addition.draft.replace_ids.is_empty())
	assert(replacement.draft.replace_ids == ["old_0"])
	assert(replacement.draft.diagnostics.retained_count == addition.draft.diagnostics.retained_count - 1)
	assert(DungeonRewardService.validate_draft(map, parameters, replacement.draft, true).ok)
	assert(not DungeonRewardService.validate_draft(map, parameters, replacement.draft, false).ok)
	assert(map.to_dict() == before)


func _test_limits_and_context() -> void:
	var map := _map()
	var parameters := _parameters({"category_weights": {"consumable": 1.0}, "item_limits": {"potion_health_small": 1}})
	var source := GameSession.create_forecast_party(["volcha"])
	assert(source != null)
	var before := DungeonHeroForecast.snapshot(source)
	var entries: Array[Vector2i] = [Vector2i(21, 5)]
	var result := DungeonRewardService.generate(map, parameters, 47, false, "restless", "uniform", source, DungeonHeroForecast.PROFILE, entries, entries)
	assert(result.ok, str(result))
	for placement in result.draft.placements:
		assert(placement.cell not in entries)
		for reward in placement.rewards:
			assert(parameters.allows_item(reward.item_id))
	assert(DungeonHeroForecast.snapshot(source) == before)
	assert(DungeonRewardService.validate_draft(map, parameters, result.draft, false, "restless", "uniform", source, DungeonHeroForecast.PROFILE, entries, entries).ok)
	assert(not DungeonRewardService.generate(map, parameters, 0, false, "restless", "missing").ok)
	var invalid_entries: Array[Vector2i] = [Vector2i(-1, -1)]
	assert(DungeonRewardService.generate(map, parameters, 0, false, "restless", "uniform", source, DungeonHeroForecast.PROFILE, invalid_entries).error == "invalid_entry_cells")


func _test_empty_and_cancel() -> void:
	var empty := DungeonMap.create_blank(5, 5)
	for row in empty.terrain:
		row.fill("wall")
	var result := DungeonRewardService.generate(empty, _parameters(), 1)
	assert(result.ok, str(result))
	assert(result.draft.placements.is_empty())
	var map := _map()
	result = DungeonRewardService.generate(map, _parameters({"budget_multiplier": 0.0}), 2)
	assert(result.ok and result.draft.placements.is_empty())
	var token := GenerationCancellation.new()
	token.cancel()
	assert(DungeonRewardService.generate(map, _parameters(), 1, false, "rustles", "progressive", null, DungeonHeroForecast.PROFILE, [], [], token).error == "cancelled")


func _test_worker() -> void:
	DungeonRewardService.prepare()
	var map := DungeonMap.create_blank(20, 20)
	var before := map.to_dict().duplicate(true)
	var parameters := _parameters()
	var result := DungeonRewardService.generate(map, parameters, 77)
	assert(result.ok and not result.draft.placements.is_empty(), str(result))
	var thread := Thread.new()
	var token := GenerationCancellation.new()
	var cells: Array[Vector2i] = []
	assert(thread.start(DungeonRewardService.generate.bind(map.copy_for_population(), parameters, 77, false, DungeonPopulationCatalog.DEFAULT_PROFILE_ID, "progressive", null, DungeonHeroForecast.PROFILE, cells, cells, token)) == OK)
	var threaded: Dictionary = thread.wait_to_finish()
	assert(threaded == result, str(threaded.get("error", "different_draft")))
	assert(map.to_dict() == before)
	assert(thread.start(DungeonRewardService.generate.bind(map.copy_for_population(), parameters, 78, false, DungeonPopulationCatalog.DEFAULT_PROFILE_ID, "progressive", null, DungeonHeroForecast.PROFILE, cells, cells, token)) == OK)
	token.cancel()
	var cancelled: Dictionary = thread.wait_to_finish()
	assert(not cancelled.ok and cancelled.error == "cancelled" and not cancelled.has("draft"))

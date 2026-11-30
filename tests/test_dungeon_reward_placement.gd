extends SceneTree


func _initialize() -> void:
	_test_spatial()
	_test_secret_area()
	_test_reward_on_monster()
	_test_monster_on_reward()
	_test_empty_and_cancel()
	print("Dungeon reward placement: OK")
	quit()


func _parameters(overrides: Dictionary = {}) -> DungeonTreasureParameters:
	var settings := {"source_density": 1.0, "max_sources": 12, "guarded_probability": 0.4}
	settings.merge(overrides, true)
	var prepared := DungeonTreasureParameters.prepare("stashes", settings)
	assert(prepared.ok)
	return prepared.parameters


func _walls(w: int, h: int) -> DungeonMap:
	var map := DungeonMap.create_blank(w, h)
	for row in map.terrain:
		row.fill("wall")
	return map


func _spatial_map() -> DungeonMap:
	var map := _walls(24, 13)
	for x in range(1, 21):
		assert(map.set_terrain(x, 6, "floor"))
	for y in range(1, 6):
		assert(map.set_terrain(8, y, "floor"))
	for y in range(7, 11):
		assert(map.set_terrain(12, y, "floor"))
	assert(map.set_terrain(22, 2, "floor"))
	assert(map.place_entity("player_spawn", 1, 6, {}, "entry"))
	assert(map.place_entity("stairs_down", 20, 6, {}, "exit"))
	assert(map.place_entity("door", 8, 4, {"secret": true}, "secret"))
	assert(map.place_entity("chest", 5, 6, {}, "author"))
	assert(map.set_chest_contents("author", ["key", "gold"], 10))
	assert(map.place_entity("monster", 17, 6, {"monster_id": "skeleton"}, "guard"))
	assert(map.place_entity("monster", 12, 10, {"monster_id": "skeleton"}, "branch_guard"))
	assert(map.place_entity("trap", 14, 6, {}, "trap"))
	return map


func _test_spatial() -> void:
	var map := _spatial_map()
	var before := map.to_dict().duplicate(true)
	var parameters := _parameters()
	var rules := DungeonRewardPlacement.RULES.duplicate() as DungeonRewardPlacementRules
	rules.hidden_probability = 1.0
	var reserved: Array[Vector2i] = [Vector2i(7, 6)]
	var totals := {"guarded": 0, "free": 0, "secret": 0, "branch": 0, "overlap": 0}
	for seed_value in range(16):
		seed(42)
		var expected_random := randi()
		seed(42)
		var selection := DungeonRewardPlacement.select(map, parameters, seed_value, {}, reserved, null, DungeonRewardProgression.PROFILE, rules)
		assert(selection.ok, str(selection))
		assert(randi() == expected_random)
		assert(selection == DungeonRewardPlacement.select(map, parameters, seed_value, {}, reserved, null, DungeonRewardProgression.PROFILE, rules))
		assert(selection.existing_count == 1 and selection.target == 11)
		assert(selection.cells.size() + selection.unplaced_count == selection.target)
		assert(selection.slots.filter(func(slot: Dictionary) -> bool: return slot.final).size() == 1)
		assert(selection.slots.any(func(slot: Dictionary) -> bool: return not slot.branch))
		assert(selection.slots.any(func(slot: Dictionary) -> bool: return slot.branch))
		assert(selection.slots.any(func(slot: Dictionary) -> bool: return not slot.guarded and not slot.combat_required))
		var used: Array[Vector2i] = [Vector2i(5, 6)]
		for slot in selection.slots:
			var cell: Vector2i = slot.cell
			assert(cell not in reserved and cell not in [Vector2i(1, 6), Vector2i(20, 6), Vector2i(8, 4), Vector2i(22, 2), Vector2i(14, 6)])
			assert(map.get_terrain(cell.x, cell.y) == "floor")
			for other in used:
				assert(absi(other.x - cell.x) + absi(other.y - cell.y) >= rules.minimum_spacing)
			used.append(cell)
			assert(not slot.hidden or slot.branch)
			assert(slot.secret == (slot.hidden or slot.secret_area))
			assert(not slot.monster_overlap or slot.guarded)
			totals.guarded += int(slot.guarded)
			totals.free += int(not slot.guarded and not slot.combat_required)
			totals.secret += int(slot.secret)
			totals.branch += int(slot.branch)
			totals.overlap += int(slot.monster_overlap)
	assert(totals.values().all(func(count: int) -> bool: return count > 0), str(totals))
	assert(map.to_dict() == before)
	print("Spatial placements, 16 seeds: ", totals)
	var selection := DungeonRewardPlacement.select(map, parameters, 31, {}, reserved)
	var reference: float = DungeonRewardValue.evaluate_item(ItemCatalog.get_item("greatsword")).value
	var allocation := DungeonRewardBudget.plan(map, selection.cells, parameters, {"reference_budget": reference * 24.0, "reference_ceiling": reference * 3.0}, 31)
	assert(allocation.ok, str(allocation))
	var resolved := DungeonRewardPlacement.resolve_sources(selection, allocation, 31)
	assert(resolved.ok and not resolved.placements.is_empty() and resolved.unplaced_cells.is_empty(), str(resolved))
	assert(resolved == DungeonRewardPlacement.resolve_sources(selection, allocation, 31))
	assert(resolved.placements.filter(func(placement: Dictionary) -> bool: return placement.final).size() == 1)
	var value := 0.0
	for placement in resolved.placements:
		var definition := DungeonRewardSourceCatalog.definition(placement.source_id)
		assert(definition in DungeonRewardSourceCatalog.compatible_sources(placement.rewards))
		assert(not placement.monster_overlap or definition.allows_monster_overlap)
		assert(not placement.hidden or definition.supports_hidden)
		value += float(placement.value)
	assert(is_equal_approx(value, allocation.allocated))
	assert(map.to_dict() == before)


func _test_secret_area() -> void:
	var map := _spatial_map()
	var reserved: Array[Vector2i] = []
	for cell in DungeonProgression.analyze(map).reachable_cells():
		if cell.x != 8 or cell.y >= 4:
			reserved.append(cell)
	var result := DungeonRewardPlacement.select(map, _parameters(), 3, {}, reserved)
	assert(result.ok and not result.slots.is_empty())
	for slot in result.slots:
		assert(slot.secret_area and slot.secret and not slot.hidden)


func _test_reward_on_monster() -> void:
	var map := DungeonMap.create_blank(7, 3)
	assert(map.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(map.place_entity("monster", 4, 1, {"monster_id": "skeleton"}, "guard"))
	assert(map.place_entity("stairs_down", 5, 1, {}, "exit"))
	var parameters := _parameters({"max_sources": 1, "guarded_probability": 1.0})
	var reserved: Array[Vector2i] = [Vector2i(2, 1), Vector2i(3, 1)]
	var before := map.to_dict().duplicate(true)
	var selected := DungeonRewardPlacement.select(map, parameters, 5, {}, reserved)
	assert(selected.ok and selected.cells == [Vector2i(4, 1)] and selected.slots[0].monster_overlap)
	var rewards := [{"item_id": "gold", "quantity": 20}]
	var allocation := {"ok": true, "allocations": [{"cell": Vector2i(4, 1), "rewards": rewards, "value": DungeonRewardValue.evaluate_rewards(rewards).value}]}
	var resolved := DungeonRewardPlacement.resolve_sources(selected, allocation, 7)
	assert(resolved.ok and resolved.placements.size() == 1)
	var placement: Dictionary = resolved.placements[0]
	assert(map.to_dict() == before)
	assert(map.place_entity(placement.entity_type, 4, 1, placement.options, "reward"))
	assert(map.set_chest_contents("reward", ["gold"], 20))
	assert(DungeonMap.from_dict(map.to_dict()) != null)
	var session := GameSession.start_for(map, "volcha", false)
	assert(session != null)
	assert(session.move_by(1, 0) and session.move_by(1, 0))
	assert(not session.move_by(1, 0) and session.has_pending_encounter())
	assert(not session.opened_chests.has("reward"))
	assert(session.win_pending_encounter())
	assert(session.opened_chests.has("reward"))
	assert(session.removed_entities.has("guard"))
	assert(map.entities_at(4, 1).size() == 2)


func _test_monster_on_reward() -> void:
	var map := DungeonMap.create_blank(4, 3)
	assert(map.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(map.place_entity("chest", 2, 1, {"variant": "weapon_rack"}, "reward"))
	assert(map.set_chest_contents("reward", ["sword"]))
	var prepared := DungeonPopulationParameters.prepare("inferno", {"density": 1.0, "encounter_density": -1.0, "entrance_protection_distance": 0, "encounter_min_distance": 1, "max_monsters": 1, "group_probability": 0.0, "monster_weights": {"skeleton": 1.0}, "distribution_id": "uniform"})
	assert(prepared.ok, str(prepared))
	var parameters: DungeonPopulationParameters = prepared.parameters
	assert(map.set_random_population_configuration(true, parameters))
	var before := map.to_dict().duplicate(true)
	var draft := DungeonPopulationService.generate(map, parameters, 42)
	assert(draft.ok and draft.draft.placed_count == 1, str(draft))
	assert(draft.draft.encounters[0].cell == Vector2i(2, 1))
	assert(DungeonPopulationService.validate_draft(map, parameters, draft.draft).ok)
	var copy := map.copy_for_population()
	assert(copy.place_population_monster(["skeleton"], Vector2i(2, 1), "editor"))
	assert(copy.entities_at(2, 1).size() == 2 and map.to_dict() == before)
	var session := GameSession.start_for(map, "volcha", false)
	assert(session != null and session.population_instances(map.map_id).size() == 1)
	var guard: String = session.population_instances(map.map_id).keys()[0]
	var snapshot := JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)) as Dictionary
	var restored := GameSession.from_progress_snapshot(snapshot, {map.map_id: map})
	assert(restored != null and restored.population_instances(map.map_id) == session.population_instances(map.map_id))
	assert(not restored.move_by(1, 0) and restored.encounter_monster_id == guard)
	assert(not restored.opened_chests.has("reward"))
	assert(restored.win_pending_encounter() and restored.opened_chests.has("reward"))
	var finished := JSON.parse_string(JSON.stringify(restored.progress_snapshot(), "", true, true)) as Dictionary
	var loaded := GameSession.from_progress_snapshot(finished, {map.map_id: map})
	assert(loaded != null and loaded.opened_chests.has("reward") and loaded.removed_entities.has(guard))
	var deferred := GameSession.from_progress_snapshot(snapshot, {map.map_id: map})
	assert(deferred != null)
	deferred.defer_cell_arrival = true
	assert(deferred.move_by(1, 0) and deferred.complete_pending_arrival())
	assert(deferred.has_pending_encounter() and not deferred.opened_chests.has("reward"))
	assert(deferred.win_pending_encounter() and deferred.opened_chests.has("reward"))
	assert(map.to_dict() == before)
	assert(map.set_chest_contents("reward", ["key"]))
	assert(not map.can_place_population_monster_at(Vector2i(2, 1)))
	assert(DungeonPopulationService.generate(map, parameters, 42).draft.placed_count == 0)


func _test_empty_and_cancel() -> void:
	var map := DungeonMap.create_blank(12, 12)
	var result := DungeonRewardPlacement.select(map, _parameters(), -42)
	assert(result.ok and result.cells.size() > 0 and result.guarded_count == 0)
	assert(result.cells.size() == result.target)
	for row in map.terrain:
		row.fill("wall")
	result = DungeonRewardPlacement.select(map, _parameters(), 42)
	assert(result.ok and result.cells.is_empty())
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	assert(DungeonRewardPlacement.select(map, _parameters(), 1, {}, [], cancellation).error == "cancelled")

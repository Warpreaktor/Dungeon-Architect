extends SceneTree

const SEEDS := [-41, 42, 314159]


func run_matrix(index: int) -> void:
	DungeonTrapGenerationService.prepare()
	var totals := {}
	var cases := _matrix(index, totals)
	assert(cases == DungeonTrapCatalog.list_ids().size() * DungeonPopulationCatalog.list_ids().size() * DungeonDistributionCatalog.list_ids().size())
	var previous_count := -1
	var previous_hp := -1.0
	for id in DungeonTrapCatalog.list_ids():
		assert(totals[id].placed >= previous_count and totals[id].hp >= previous_hp, str(totals))
		previous_count = totals[id].placed
		previous_hp = totals[id].hp
	var first: Dictionary = totals[DungeonTrapCatalog.list_ids()[0]]
	var last: Dictionary = totals[DungeonTrapCatalog.list_ids()[-1]]
	assert(last.placed > first.placed and last.hp > first.hp and last.patterns.size() >= 3, str(totals))
	print("TRAP MATRIX TOTALS ", JSON.stringify(totals))
	print("Dungeon trap acceptance: ", cases, " cases OK")
	quit()


func _fixture(index: int) -> DungeonMap:
	var map := DungeonMap.create_blank(48, 13)
	map.map_id = "trap_acceptance_%d" % index
	map.display_name = map.map_id
	for row in map.terrain:
		row.fill("wall")
	for x in range(1, 47):
		map.set_terrain(x, 6, "floor")
	for x in [9, 20, 31, 40]:
		for y in range(2, 6):
			map.set_terrain(x, y, "floor")
		if index != 0:
			for dx in range(-2, 3):
				for y in range(1, 5):
					map.set_terrain(x + dx, y, "floor")
		assert(map.place_entity("chest", x, 2, {}, "chest_%d" % x))
	for x in [15, 25, 36]:
		assert(map.place_entity("door", x, 6, {"lock_id": LockCatalog.UNLOCKED}, "door_%d" % x))
	assert(map.place_entity("player_spawn", 1, 6, {}, "entry"))
	assert(map.place_entity("stairs_down", 46, 6, {}, "exit"))
	if index == 2:
		for y in range(7, 12):
			map.set_terrain(28, y, "floor")
		assert(map.place_entity("door", 28, 8, {"secret": true}, "secret"))
		assert(map.place_entity("chest", 28, 11, {}, "secret_reward"))
		assert(map.place_entity("trap", 18, 6, {"trap_id": "spikes"}, "author_trap"))
		assert(map.attach_door_trap("door_25", "door_crossbow"))
	return map


func _matrix(index: int, totals: Dictionary) -> int:
	var seed_value: int = SEEDS[index]
	var map := _fixture(index)
	var heroes: Array[String] = ["volcha"]
	if index != 0:
		heroes.append("petushan")
	var treasure_ids := DungeonTreasureCatalog.list_ids()
	var treasure_id: String = treasure_ids[0] if index == 0 else treasure_ids[-1]
	var treasure: DungeonTreasureParameters = DungeonTreasureParameters.prepare(treasure_id).parameters
	var cases := 0
	for distribution in DungeonDistributionCatalog.list_ids():
		for monster_id in DungeonPopulationCatalog.list_ids():
			var population: DungeonPopulationParameters = DungeonPopulationParameters.prepare(monster_id, {"distribution_id": distribution}).parameters
			map.set_random_population_configuration(true, population)
			map.set_random_treasure_configuration(true, treasure, distribution, ["chest"])
			var before := map.to_dict().duplicate(true)
			var session := GameSession.start_for_party(map, heroes, false, null, true, null, seed_value)
			assert(session != null, "Cannot initialize matrix floor")
			var stages: Dictionary = session.generation_report(map.map_id).stages
			assert(stages.monsters.status == "ok" and stages.rewards.status == "ok", str(stages))
			var party_before := session.party_state_snapshot()
			var snapshot := DungeonFloorGenerationSnapshot.create(map, {"instances": session.population_instances(map.map_id)}, {"instances": session.generated_reward_instances(map.map_id)})
			var entries: Array[Vector2i] = [Vector2i(1, 6)]
			if index == 2:
				entries.append(Vector2i(46, 6))
			var baseline := DungeonHeroForecast.prepare_baseline(session, DungeonHeroForecast.PROFILE)
			var losses := {}
			for id in DungeonTrapCatalog.default_trap_weights():
				var trap := TrapCatalog.definition(id)
				losses[id] = DungeonTrapDanger.estimate(trap, baseline, trap.hidden_by_default).crossing
			for trap_id in DungeonTrapCatalog.list_ids():
				var parameters: DungeonTrapParameters = DungeonTrapParameters.prepare(trap_id, {"distribution_id": distribution}).parameters
				var started := Time.get_ticks_usec()
				var result := DungeonTrapGenerationService.generate(snapshot, parameters, seed_value, session, DungeonHeroForecast.PROFILE, entries, [], null, false, true)
				var elapsed := (Time.get_ticks_usec() - started) / 1000.0
				var context := "%d/%s/%s/%s" % [seed_value, distribution, monster_id, trap_id]
				assert(result.ok, context + ": " + str(result.get("error")))
				_check_result(snapshot, parameters, entries, result, context)
				var draft: Dictionary = result.draft
				var hp := 0.0
				var wear := 0.0
				var main_hp := 0.0
				var main_wear := 0.0
				var main_cells := {}
				for route: Dictionary in result.diagnostics.routes:
					for xy: Array in route.cells:
						main_cells[Vector2i(xy[0], xy[1])] = true
				for placement: Dictionary in draft.floor_traps + draft.door_traps:
					hp += float(losses[placement.trap_id].hp_loss)
					wear += float(losses[placement.trap_id].durability_loss)
					if main_cells.has(placement.cell):
						main_hp += float(losses[placement.trap_id].hp_loss)
						main_wear += float(losses[placement.trap_id].durability_loss)
				var aggregate: Dictionary = totals.get(trap_id, {"cases": 0, "placed": 0, "hp": 0.0, "wear": 0.0, "patterns": {}})
				aggregate.cases += 1
				aggregate.placed += draft.placed_count
				aggregate.hp += hp
				aggregate.wear += wear
				for id in draft.pattern_counts:
					if DungeonTrapPatternCatalog.definition(id).trap_count > 0:
						aggregate.patterns[id] = int(aggregate.patterns.get(id, 0)) + int(draft.pattern_counts[id])
				totals[trap_id] = aggregate
				var routes: Array[Dictionary] = []
				for route: Dictionary in result.diagnostics.routes:
					var metrics := route.duplicate(true)
					metrics.erase("cells")
					routes.append(metrics)
				print("TRAP MATRIX ", JSON.stringify({
					"seed": str(seed_value), "geometry": index, "heroes": heroes.size(), "reward_profile": treasure_id,
					"monster_profile": monster_id, "trap_profile": trap_id, "distribution": distribution,
					"count": draft.placed_count, "budget": draft.budget, "types": draft.type_counts,
					"patterns": draft.pattern_counts, "guards": draft.guards, "routes": routes,
					"approaches": result.diagnostics.dangerous_approaches, "crossing_hp": hp, "crossing_wear": wear,
					"main_route_crossing_hp": main_hp, "main_route_crossing_wear": main_wear,
					"off_main_route_crossing_hp": hp - main_hp, "off_main_route_crossing_wear": wear - main_wear,
					"density": result.diagnostics.density, "eligible_cells": result.diagnostics.eligible_cells,
					"ms": elapsed}))
				cases += 1
			assert(map.to_dict() == before and session.party_state_snapshot() == party_before)
	return cases


func _check_result(map: DungeonMap, parameters: DungeonTrapParameters, entries: Array[Vector2i], result: Dictionary, context: String) -> void:
	var draft: Dictionary = result.draft
	var budget: Dictionary = draft.budget
	assert(draft.placed_count <= draft.planned_count, context)
	assert(draft.placed_count == budget.reserved_count, context)
	assert(draft.placed_count == 0 or budget.over_budget <= 0.000001, context)
	var geometry := DungeonTrapGeometry.analyze(map, parameters, entries)
	assert(geometry.is_complete(), context)
	var occupied := {}
	for placement: Dictionary in draft.floor_traps + draft.door_traps:
		var cell: Vector2i = placement.cell
		assert(not occupied.has(cell) and geometry.can_place(placement.trap_id, cell), context)
		var distances := geometry.route_distances(cell, int(parameters.to_dict().settings.trap_min_distance) - 1, null)
		for other: Vector2i in occupied:
			assert(not distances.has(other), context)
		occupied[cell] = true
		assert(not geometry.cell_info(cell).secret_area and not geometry.cell_info(cell).entrance_protected, context)
	var existing_doors := 0
	var existing_rewards := {}
	var existing_cells := {}
	for entity: Dictionary in map.entities:
		if entity.type == "trap" or (entity.type == "door" and not DungeonMap.door_trap_id(entity).is_empty()):
			existing_cells[Vector2i(entity.x, entity.y)] = true
			existing_doors += int(entity.type == "door")
	for target in geometry.targets():
		if DungeonTrapPatterns.is_reward_target(target) and not geometry.is_secret_only(target.cell):
			var approaches := geometry.approach_cells(target.id)
			if approaches.cells.any(func(cell: Vector2i) -> bool: return existing_cells.has(cell)):
				existing_rewards[target.id] = true
	assert(draft.guards.guarded_rewards.size() <= maxi(draft.guards.reward_limit, existing_rewards.size()), context)
	assert(draft.guards.guarded_doors.size() <= maxi(draft.guards.door_limit, existing_doors), context)
	for pattern: Dictionary in draft.patterns:
		if not str(pattern.target_id).is_empty():
			assert(geometry.targets().any(func(target: Dictionary) -> bool: return target.id == pattern.target_id and not geometry.is_secret_only(target.cell)), context)
		if not pattern.placements.is_empty() and DungeonTrapPatternCatalog.definition(pattern.pattern_id).anchor_kind == "reward":
			assert(pattern.approach_requirement == geometry.approach_requirement(pattern.target_id, pattern.cells[0]), context)
	for route: Dictionary in result.diagnostics.routes:
		assert(not route.quiet_segment_lengths.is_empty(), context)
		var new_on_route := false
		for xy: Array in route.cells:
			if occupied.has(Vector2i(xy[0], xy[1])):
				new_on_route = true
				break
		assert(not new_on_route or route.combined_cost <= route.budget + 0.000001, context)
	var materialized := DungeonTrapGenerationService.materialize_draft(map, draft)
	assert(materialized != null and materialized.terrain == map.terrain, context)
	for entity: Dictionary in map.entities:
		if entity.type == "trap" or (entity.type == "door" and not DungeonMap.door_trap_id(entity).is_empty()):
			assert(materialized.entities.any(func(candidate: Dictionary) -> bool: return candidate == entity), context)
	for entry in entries:
		var before := DungeonReachability.analyze_from(map, entry, DungeonTrapGeometry.NO_CELL, {}, true)
		var after := DungeonReachability.analyze_from(materialized, entry, DungeonTrapGeometry.NO_CELL, {}, true)
		assert(before.complete and after.complete and before.reachable == after.reachable and before.possible == after.possible, context)

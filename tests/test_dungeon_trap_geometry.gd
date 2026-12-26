extends SceneTree


func _initialize() -> void:
	_test_geometry()
	_test_approaches()
	_test_locks_and_secrets()
	_test_portals_and_reservations()
	_test_changing_geometry()
	_test_profiles_and_cancellation()
	_test_generated_maps()
	_test_large_map()
	print("Dungeon trap geometry: OK")
	quit()


func _parameters(distance: int = 0, overrides: Dictionary = {}) -> DungeonTrapParameters:
	var settings := {"entrance_protection_distance": distance}
	settings.merge(overrides, true)
	var prepared := DungeonTrapParameters.prepare(DungeonTrapCatalog.DEFAULT_PROFILE_ID, settings)
	assert(prepared.ok)
	return prepared.parameters


func _walls(w: int, h: int) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(w, h)
	for row in dungeon.terrain:
		row.fill("wall")
	return dungeon


func _floor(dungeon: DungeonMap, area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			dungeon.set_terrain(x, y, "floor")


func _test_geometry() -> void:
	var dungeon := _walls(20, 12)
	_floor(dungeon, Rect2i(1, 1, 4, 4))
	_floor(dungeon, Rect2i(5, 2, 8, 1))
	_floor(dungeon, Rect2i(9, 3, 1, 4))
	_floor(dungeon, Rect2i(10, 6, 2, 1))
	_floor(dungeon, Rect2i(13, 1, 5, 4))
	_floor(dungeon, Rect2i(14, 8, 4, 2))
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("door", 6, 2, {"lock_id": LockCatalog.UNLOCKED}, "door"))
	assert(dungeon.place_entity("door", 8, 2, {"lock_id": LockCatalog.UNLOCKED}, "trapped_door"))
	assert(dungeon.attach_door_trap("trapped_door", "door_crossbow"))
	assert(dungeon.place_entity("stairs_down", 16, 3))
	assert(dungeon.place_entity("trap", 11, 6, {"trap_id": "spikes"}))
	assert(dungeon.place_entity("monster", 14, 3, {"monster_id": "skeleton"}, "encounter"))
	assert(dungeon.place_entity("chest", 16, 2, {}, "reward"))
	var before := JSON.stringify(dungeon.to_dict())
	var geometry := DungeonTrapGeometry.analyze(dungeon, _parameters(1))
	assert(geometry.is_complete())
	assert(geometry.entrances() == [Vector2i(2, 2)])
	assert(geometry.components().size() == 2 and geometry.rooms().size() == 3)
	assert(geometry.cell_info(Vector2i(3, 3)).kind == DungeonPopulationGeometry.ROOM)
	assert(geometry.cell_info(Vector2i(9, 2)).kind == DungeonPopulationGeometry.JUNCTION)
	assert(geometry.cell_info(Vector2i(9, 6)).corner)
	assert(geometry.cell_info(Vector2i(11, 6)).kind == DungeonPopulationGeometry.DEAD_END)
	assert(geometry.cell_info(Vector2i(7, 2)).narrow_passage)
	assert(geometry.can_place("stone_slab", Vector2i(7, 2)))
	assert(not geometry.can_place("stone_slab", Vector2i(3, 3)))
	assert(geometry.can_place("spikes", Vector2i(3, 3)))
	assert(geometry.can_place("door_crossbow", Vector2i(6, 2)))
	assert(geometry.position_info(Vector2i(6, 2)).door_id == "door")
	assert(geometry.cell_info(Vector2i(8, 2)).door_trap_id == "door_crossbow")
	assert(not geometry.can_place("spikes", Vector2i(6, 2)))
	assert(not geometry.can_place("door_crossbow", Vector2i(8, 2)))
	assert(geometry.area_cells().has(Vector2i(8, 2)))
	assert(geometry.area_cells().has(Vector2i(11, 6)))
	for cell in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(14, 3), Vector2i(16, 2), Vector2i(16, 3), Vector2i(11, 6), Vector2i(15, 8)]:
		assert(geometry.position_info(cell).is_empty(), str(cell))
	assert(geometry.cell_info(Vector2i(7, 2)).depth > geometry.cell_info(Vector2i(3, 3)).depth)
	assert(geometry.cell_info(Vector2i(6, 2)).candidate)
	assert(geometry.route_neighbors(Vector2i(16, 3)).is_empty())
	assert(JSON.stringify(dungeon.to_dict()) == before)
	var targets := geometry.targets()
	assert(targets.any(func(target: Dictionary) -> bool: return target.id == "encounter" and target.monster_ids == ["skeleton"]))
	assert(targets.any(func(target: Dictionary) -> bool: return target.id == "reward" and target.source_id == "chest"))
	for id in DungeonTrapCatalog.eligible_trap_ids():
		assert(geometry.candidates(id) == DungeonTrapGeometry.analyze(dungeon, _parameters(1)).candidates(id))
	var detached := geometry.position_info(Vector2i(6, 2))
	detached.trap_ids.clear()
	assert(geometry.can_place("door_crossbow", Vector2i(6, 2)))
	assert(dungeon.place_entity("trap", 7, 2, {"trap_id": "spikes"}))
	assert(geometry.can_place("spikes", Vector2i(7, 2)))
	var changed := DungeonTrapGeometry.analyze(dungeon, _parameters(1))
	assert(not changed.can_place("spikes", Vector2i(7, 2)))
	assert(changed.area_cells() == geometry.area_cells())


func _test_approaches() -> void:
	var dungeon := _walls(12, 8)
	_floor(dungeon, Rect2i(1, 3, 9, 1))
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity("chest", 7, 3, {}, "chest"))
	var geometry := DungeonTrapGeometry.analyze(dungeon, _parameters())
	assert(geometry.approach_cells("chest") == {"complete": true, "cells": [Vector2i(6, 3)]})
	assert(geometry.approach_requirement("chest", Vector2i(6, 3)) == DungeonTrapGeometry.ApproachRequirement.REQUIRED)
	assert(geometry.approach_requirement("chest", Vector2i(8, 3)) == DungeonTrapGeometry.ApproachRequirement.AVOIDABLE)
	_floor(dungeon, Rect2i(5, 4, 4, 1))
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters())
	assert(geometry.approach_cells("chest").cells == [Vector2i(6, 3), Vector2i(8, 3), Vector2i(7, 4)])
	assert(geometry.approach_requirement("chest", Vector2i(6, 3)) == DungeonTrapGeometry.ApproachRequirement.AVOIDABLE)
	assert(geometry.approach_requirement("chest", Vector2i(4, 3)) == DungeonTrapGeometry.ApproachRequirement.REQUIRED)
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters(), [Vector2i(9, 3)])
	assert(geometry.approach_requirement("chest", Vector2i(4, 3)) == DungeonTrapGeometry.ApproachRequirement.AVOIDABLE)
	assert(not geometry.can_place("spikes", Vector2i(9, 3)))


func _test_locks_and_secrets() -> void:
	var dungeon := _walls(14, 7)
	_floor(dungeon, Rect2i(1, 3, 11, 1))
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity("door", 4, 3, {"lock_id": "key"}, "locked"))
	assert(dungeon.place_entity("door", 8, 3, {"secret": true}, "secret"))
	assert(dungeon.place_entity("chest", 11, 3, {}, "hidden_reward"))
	var geometry := DungeonTrapGeometry.analyze(dungeon, _parameters())
	assert(not geometry.can_place("door_crossbow", Vector2i(4, 3)))
	assert(not geometry.can_place("spikes", Vector2i(6, 3)))
	assert(geometry.targets().is_empty())
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters(), [], [], {"key": 1})
	assert(geometry.can_place("door_crossbow", Vector2i(4, 3)))
	assert(not geometry.can_place("door_crossbow", Vector2i(8, 3)))
	assert(geometry.cell_info(Vector2i(8, 3)).secret_door)
	assert(geometry.cell_info(Vector2i(9, 3)).secret_area)
	assert(not geometry.can_place("spikes", Vector2i(9, 3)))
	assert(Vector2i(9, 3) not in geometry.area_cells())
	var patterns := DungeonTrapPatterns.create(geometry, _parameters())
	for pattern_id in ["reward_approach", "safe_approach"]:
		assert(not patterns.candidates(pattern_id).any(func(candidate: Dictionary) -> bool: return candidate.target_id == "hidden_reward"))
	var alternate: Array[Vector2i] = [Vector2i(10, 3)]
	var alternate_geometry := DungeonTrapGeometry.analyze(dungeon, _parameters(), alternate, [], {"key": 1})
	assert(not alternate_geometry.cell_info(Vector2i(9, 3)).secret_area)
	assert(alternate_geometry.can_place("spikes", Vector2i(9, 3)))
	assert(not geometry.cell_info(Vector2i(6, 3)).secret_area)
	assert(geometry.approach_requirement("hidden_reward", Vector2i(4, 3)) == DungeonTrapGeometry.ApproachRequirement.REQUIRED)
	assert(dungeon.place_entity("stairs_down", 7, 3))
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters(), [], [], {"key": 1})
	assert(not geometry.cell_info(Vector2i(9, 3)).reachable)
	assert(not geometry.can_place("spikes", Vector2i(7, 3)))

	var guarded := _walls(10, 8)
	_floor(guarded, Rect2i(1, 3, 8, 1))
	_floor(guarded, Rect2i(1, 1, 5, 1))
	_floor(guarded, Rect2i(1, 2, 1, 1))
	_floor(guarded, Rect2i(5, 2, 1, 1))
	assert(guarded.place_entity("player_spawn", 1, 3))
	assert(guarded.place_entity("door", 3, 3, {"lock_id": "key"}))
	assert(guarded.place_entity("door", 5, 3, {"lock_id": "key"}))
	assert(guarded.place_entity("chest", 5, 3, {}, "locked_chest"))
	geometry = DungeonTrapGeometry.analyze(guarded, _parameters(), [], [], {"key": 1})
	assert(geometry.approach_cells("locked_chest").cells == [Vector2i(5, 2)])


func _test_portals_and_reservations() -> void:
	var dungeon := _walls(16, 12)
	_floor(dungeon, Rect2i(1, 1, 6, 5))
	_floor(dungeon, Rect2i(9, 1, 5, 5))
	_floor(dungeon, Rect2i(9, 9, 5, 2))
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("portal_local", 5, 4, {"color": "blue"}))
	assert(dungeon.place_entity("portal_local", 10, 2, {"color": "blue"}))
	assert(dungeon.place_entity("portal", 12, 4))
	assert(dungeon.place_entity("trigger", 12, 3))
	assert(dungeon.place_entity("message", 12, 5))
	assert(dungeon.place_entity(SlidingPlates.TRIGGER, 2, 5))
	assert(dungeon.cycle_sliding_plates_mark(Vector2i(8, 3)).is_empty())
	assert(dungeon.set_monster_wander_forbidden(Vector2i(11, 5), true))
	var geometry := DungeonTrapGeometry.analyze(dungeon, _parameters(1), [Vector2i(10, 9)], [Vector2i(13, 4)])
	assert(geometry.is_complete())
	for cell in [Vector2i(5, 4), Vector2i(10, 2), Vector2i(10, 3), Vector2i(12, 4), Vector2i(12, 3), Vector2i(12, 5), Vector2i(2, 5), Vector2i(9, 3), Vector2i(11, 5), Vector2i(13, 4), Vector2i(10, 9), Vector2i(11, 9)]:
		assert(geometry.position_info(cell).is_empty(), str(cell))
	assert(geometry.can_place("spikes", Vector2i(13, 2)))
	assert(geometry.can_place("spikes", Vector2i(13, 9)))
	assert(geometry.cell_info(Vector2i(10, 3)).entrance_protected)
	assert(not geometry.candidates(SlidingPlates.TRIGGER).size())
	assert(not dungeon.sliding_plates_is_shifted())
	assert(dungeon.place_entity("chest", 10, 2, {}, "portal_reward"))
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters())
	# Телепортация на клетку сундука не открывает его.
	assert(not geometry.approach_cells("portal_reward").cells.has(Vector2i(5, 4)))
	assert(geometry.approach_requirement("portal_reward", Vector2i(13, 2)) == DungeonTrapGeometry.ApproachRequirement.AVOIDABLE)


func _test_changing_geometry() -> void:
	var dungeon := _walls(12, 8)
	_floor(dungeon, Rect2i(1, 3, 10, 1))
	_floor(dungeon, Rect2i(2, 4, 1, 2))
	assert(dungeon.place_entity("player_spawn", 1, 3))
	assert(dungeon.place_entity(SlidingPlates.TRIGGER, 2, 5))
	assert(dungeon.place_entity("chest", 9, 3, {}, "reward"))
	var geometry := DungeonTrapGeometry.analyze(dungeon, _parameters())
	assert(geometry.can_place("stone_slab", Vector2i(6, 3)))
	assert(geometry.approach_requirement("reward", Vector2i(6, 3)) == DungeonTrapGeometry.ApproachRequirement.REQUIRED)
	assert(dungeon.cycle_sliding_plates_mark(Vector2i(6, 2)).is_empty())
	assert(dungeon.sliding_plates_reserves(Vector2i(6, 3)))
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters())
	assert(not geometry.can_place("spikes", Vector2i(6, 3)))
	assert(not geometry.can_place("stone_slab", Vector2i(5, 3)))
	assert(geometry.can_place("spikes", Vector2i(5, 3)))
	assert(geometry.approach_requirement("reward", Vector2i(5, 3)) == DungeonTrapGeometry.ApproachRequirement.UNKNOWN)
	assert(geometry.approach_requirement("reward", Vector2i(10, 3)) == DungeonTrapGeometry.ApproachRequirement.AVOIDABLE)
	assert(not dungeon.sliding_plates_is_shifted())


func _test_profiles_and_cancellation() -> void:
	var dungeon := DungeonMap.create_blank(12, 12)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	assert(dungeon.place_entity("door", 5, 5, {"lock_id": LockCatalog.UNLOCKED}))
	var geometry := DungeonTrapGeometry.analyze(dungeon, _parameters(0, {"trap_weights": {"door_crossbow": 1.0}}))
	assert(geometry.candidates("door_crossbow") == [Vector2i(5, 5)])
	assert(geometry.area_cells() == [Vector2i(5, 5)])
	assert(geometry.candidates("spikes").is_empty())
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters(0, {"enabled": false}))
	assert(geometry.is_complete() and geometry.area_cells().is_empty())
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	geometry = DungeonTrapGeometry.analyze(dungeon, _parameters(), [], [], {}, cancellation)
	assert(not geometry.is_complete() and geometry.area_cells().is_empty())
	var no_spawn := DungeonMap.create_blank(6, 6)
	geometry = DungeonTrapGeometry.analyze(no_spawn, _parameters())
	assert(geometry.is_complete() and geometry.area_cells().is_empty())
	geometry = DungeonTrapGeometry.analyze(no_spawn, _parameters(), [Vector2i(2, 2)])
	assert(geometry.can_place("spikes", Vector2i(3, 3)))


func _test_generated_maps() -> void:
	var count := 0
	for profile_id in DungeonGenerationCatalog.list_ids():
		for dense in [false, true]:
			for seed_value in ["42", "12345"]:
				var prepared := DungeonGenerationParameters.prepare(Vector2i(32, 32), profile_id, seed_value, dense)
				assert(prepared.ok)
				var generated := DungeonGenerationService.generate(prepared.parameters)
				assert(generated.ok)
				var dungeon: DungeonMap = generated.draft.map_data
				var before := JSON.stringify(dungeon.to_dict())
				for trap_profile in DungeonTrapCatalog.list_ids():
					var parameters: DungeonTrapParameters = DungeonTrapParameters.prepare(trap_profile).parameters
					var geometry := DungeonTrapGeometry.analyze(dungeon, parameters)
					assert(geometry.is_complete())
					for id in parameters.allowed_trap_ids():
						var definition := TrapCatalog.definition(id)
						var copy := dungeon.copy_for_population()
						for cell in geometry.candidates(id):
							assert(geometry.can_place(id, cell))
							assert(geometry.cell_info(cell).reachable and not geometry.cell_info(cell).entrance_protected)
							if definition.placement == "floor":
								assert(copy.place_entity("trap", cell.x, cell.y, {"trap_id": id}, "trap_%d_%d" % [cell.x, cell.y]))
							elif definition.placement == "edge":
								assert(copy.place_edge_trap(id, cell, cell + DungeonMap.edge_direction(geometry.edge_axis_at(cell))))
							else:
								assert(copy.attach_door_trap(geometry.position_info(cell).door_id, id))
					count += 1
				assert(JSON.stringify(dungeon.to_dict()) == before)
	print("Trap geometry generated map/profile cases: ", count)


func _test_large_map() -> void:
	var dungeon := DungeonMap.create_blank(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var start := Time.get_ticks_msec()
	var geometry := DungeonTrapGeometry.analyze(dungeon, _parameters())
	assert(geometry.is_complete())
	assert(geometry.candidates("spikes").size() == (dungeon.width - 2) * (dungeon.height - 2) - 1)
	assert(geometry.candidates("stone_slab").is_empty())
	print("Trap geometry maximum open map: ", Time.get_ticks_msec() - start, " ms")

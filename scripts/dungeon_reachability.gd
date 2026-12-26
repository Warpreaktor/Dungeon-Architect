class_name DungeonReachability
extends RefCounted

## Анализ редактора. Не создаёт GameSession и не изменяет DungeonMap.
## Закрытые двери расходуют ключи; каждую награду учитываем только один раз.
const STATE_LIMIT := 1500
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


static func analyze(map_data: DungeonMap, watch_cell: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	return analyze_from(map_data, map_data.find_entity_position("player_spawn"), watch_cell)


static func analyze_from(map_data: DungeonMap, start: Vector2i, watch_cell: Vector2i = Vector2i(-1, -1), initial_keys: Dictionary = {}, stop_at_stairs: bool = false, cancellation: GenerationCancellation = null, measure_routes: bool = false, region_visitor: Callable = Callable()) -> Dictionary:
	if not map_data.contains(start.x, start.y):
		return {"reachable": {}, "possible": {}, "complete": true, "has_spawn": false, "distances": {}}
	var initial_state := {"opened": {}, "claimed": {}, "keys": initial_keys}
	var certain: Dictionary = _explore(map_data, start, false, initial_state, Vector2i(-1, -1), STATE_LIMIT, stop_at_stairs, cancellation)
	var possible: Dictionary = certain if GenerationCancellation.requested(cancellation) else _explore(map_data, start, true, initial_state, watch_cell, STATE_LIMIT, stop_at_stairs, cancellation, measure_routes, Vector2i(-1, -1), region_visitor)
	var result := {
		"reachable": certain["cells"], "possible": possible["cells"],
		"complete": not GenerationCancellation.requested(cancellation) and bool(certain["complete"]) and bool(possible["complete"]),
		"has_spawn": true, "watched": possible["watched"]
	}
	if measure_routes:
		result["distances"] = possible.get("distances", {})
	return result


static func shortest_spatial_route(map_data: DungeonMap, start: Vector2i, target: Vector2i, initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> Array[Vector2i]:
	if map_data == null or not map_data.contains(start.x, start.y) or not map_data.contains(target.x, target.y):
		return []
	var initial_state := {"opened": {}, "claimed": {}, "keys": initial_keys}
	var result := _explore(map_data, start, true, initial_state, Vector2i(-1, -1), STATE_LIMIT, true, cancellation, true, target)
	var path: Array[Vector2i] = []
	if result["complete"] and not GenerationCancellation.requested(cancellation):
		path.assign(result.get("path", []))
	return path


static func route_is_traversable(map_data: DungeonMap, route: Array[Vector2i], initial_keys: Dictionary = {}) -> bool:
	if map_data == null or route.is_empty():
		return false
	var keys := initial_keys.duplicate()
	var seen := {}
	for index in range(route.size()):
		var cell := route[index]
		if not map_data.contains(cell.x, cell.y) or map_data.get_terrain(cell.x, cell.y) != "floor":
			return false
		if index > 0:
			var previous := route[index - 1]
			if cell != previous and cell not in route_neighbors(map_data, previous, route[0], {previous: map_data.entities_at(previous.x, previous.y)}):
				return false
		var entities := map_data.entities_at(cell.x, cell.y)
		for entity in entities:
			if not seen.has(entity.id) and entity.type == "door":
				var required := LockCatalog.required_key(entity)
				if required != LockCatalog.UNLOCKED:
					if not LockCatalog.can_open(entity, keys):
						return false
					keys[required] = int(keys[required]) - 1
		for entity in entities:
			if seen.has(entity.id):
				continue
			seen[entity.id] = true
			var rewards := key_rewards(entity)
			for id in rewards:
				keys[id] = int(keys.get(id, 0)) + int(rewards[id])
	return true


static func _explore(map_data: DungeonMap, start: Vector2i, with_conditions: bool, initial_state: Dictionary = {}, watch_cell: Vector2i = Vector2i(-1, -1), limit: int = STATE_LIMIT, stop_at_stairs: bool = false, cancellation: GenerationCancellation = null, measure_routes: bool = false, route_target: Vector2i = Vector2i(-1, -1), region_visitor: Callable = Callable(), excluded_cells: Dictionary = {}, state_visitor: Callable = Callable()) -> Dictionary:
	var entities_by_cell: Dictionary = {}
	for entity in map_data.entities:
		var pos := Vector2i(int(entity["x"]), int(entity["y"]))
		if not entities_by_cell.has(pos):
			entities_by_cell[pos] = []
		entities_by_cell[pos].append(entity)

	var frontier: Array[Dictionary] = [{"opened": {}, "claimed": {}, "keys": {}} if initial_state.is_empty() else initial_state.duplicate(true)]
	var watched: Array[Dictionary] = []
	var seen: Dictionary = {}
	var overall: Dictionary = {}
	var expansions := 0
	var distances: Dictionary = {}
	var best_path: Array[Vector2i] = []
	while not frontier.is_empty() and expansions < limit:
		if GenerationCancellation.requested(cancellation):
			return {"cells": overall, "complete": false, "watched": watched, "expansions": expansions}
		var state: Dictionary = frontier.pop_back()
		expansions += 1
		# Любая достижимая награда автоматически забирается только один раз.
		var reachable: Dictionary = {}
		var doors_on_edge: Dictionary = {}
		var changed := true
		var region: Dictionary = {}
		while changed:
			region = _flood(map_data, start, state["opened"], entities_by_cell, with_conditions, stop_at_stairs, cancellation, measure_routes, route_target != Vector2i(-1, -1), excluded_cells)
			if GenerationCancellation.requested(cancellation):
				return {"cells": overall, "complete": false, "watched": watched, "expansions": expansions}
			reachable = region["cells"]
			doors_on_edge = region["doors"]
			changed = false
			for pos in reachable:
				if stop_at_stairs and pos != start and _has_stairs(entities_by_cell.get(pos, [])):
					continue
				for entity in entities_by_cell.get(pos, []):
					var entity_type: String = str(entity["type"])
					if entity_type not in ["chest", "monster", "key", "potion", "gold"]:
						continue
					var entity_id: String = str(entity["id"])
					if state["claimed"].has(entity_id):
						continue
					if entity_type == "monster" and not with_conditions:
						continue
					var props: Dictionary = entity.get("properties", {})
					if entity_type == "chest" and bool(props.get("hidden", false)) and not with_conditions:
						continue
					var rewards: Dictionary = key_rewards(entity)
					state["claimed"][entity_id] = true
					for key_id in rewards:
						state["keys"][key_id] = int(state["keys"].get(key_id, 0)) + int(rewards[key_id])
					changed = true
		for pos in reachable:
			overall[pos] = true
		var fingerprint: String = _signature(state)
		if seen.has(fingerprint):
			continue
		seen[fingerprint] = true
		if state_visitor.is_valid():
			state_visitor.call(start, reachable, entities_by_cell, state)
		if region_visitor.is_valid() and not region_visitor.call(start, reachable, entities_by_cell):
			return {"cells": overall, "complete": false, "watched": watched, "expansions": expansions}
		if measure_routes:
			var route_distances: Dictionary = region["distances"]
			if route_distances.has(route_target) and (best_path.is_empty() or int(route_distances[route_target]) < best_path.size() - 1):
				best_path = _reconstruct_route(start, route_target, region["parents"])
			for cell in route_distances:
				var distance: int = route_distances[cell]
				distances[cell] = mini(int(distances.get(cell, distance)), distance)
		if reachable.has(watch_cell):
			watched.append(state.duplicate(true))
		for door_id in doors_on_edge:
			var door: Dictionary = doors_on_edge[door_id]
			var required: String = LockCatalog.required_key(door)
			if int(state["keys"].get(required, 0)) < 1:
				continue
			var next: Dictionary = {
				"opened": state["opened"].duplicate(),
				"claimed": state["claimed"].duplicate(),
				"keys": state["keys"].duplicate()
			}
			next["opened"][door_id] = true
			next["keys"][required] = int(next["keys"][required]) - 1
			if not seen.has(_signature(next)):
				frontier.append(next)
	return {"cells": overall, "complete": frontier.is_empty(), "watched": watched, "expansions": expansions, "distances": distances, "path": best_path}


static func _flood(map_data: DungeonMap, start: Vector2i, opened: Dictionary, entities_by_cell: Dictionary, with_conditions: bool, stop_at_stairs: bool = false, cancellation: GenerationCancellation = null, measure_routes: bool = false, track_parents: bool = false, excluded_cells: Dictionary = {}) -> Dictionary:
	if map_data.get_terrain(start.x, start.y) != "floor" or excluded_cells.has(start):
		return {"cells": {}, "doors": {}, "distances": {}, "parents": {}}
	var cells: Dictionary = {start: true}
	var doors: Dictionary = {}
	var distances: Dictionary = {start: 0} if measure_routes else {}
	var parents: Dictionary = {}
	var pending: Array[Vector2i] = [start]
	var head := 0
	while head < pending.size():
		if head % 256 == 0 and GenerationCancellation.requested(cancellation):
			return {"cells": {}, "doors": {}}
		var here: Vector2i = pending[head]
		head += 1
		for target in route_neighbors(map_data, here, start, entities_by_cell, stop_at_stairs):
			if cells.has(target) or excluded_cells.has(target) or map_data.get_terrain(target.x, target.y) == "wall":
				continue
			var blocked := false
			for entity in entities_by_cell.get(target, []):
				var kind: String = str(entity["type"])
				if DungeonMap.is_secret_door(entity) and not with_conditions and not opened.has(str(entity["id"])):
					blocked = true
				if kind == "door" and LockCatalog.required_key(entity) != LockCatalog.UNLOCKED and not opened.has(str(entity["id"])):
					doors[str(entity["id"])] = entity
					blocked = true
				if kind == "monster" and not with_conditions:
					blocked = true
			if blocked:
				continue
			cells[target] = true
			if measure_routes:
				distances[target] = int(distances[here]) + 1
			if track_parents:
				parents[target] = here
			pending.append(target)
	return {"cells": cells, "doors": doors, "distances": distances, "parents": parents}


static func route_neighbors(map_data: DungeonMap, here: Vector2i, start: Vector2i, entities_by_cell: Dictionary, stop_at_stairs: bool = true) -> Array[Vector2i]:
	var neighbors: Array[Vector2i] = []
	if stop_at_stairs and here != start and _has_stairs(entities_by_cell.get(here, [])):
		return neighbors
	for direction in DIRECTIONS:
		neighbors.append(here + direction)
	for entity in entities_by_cell.get(here, []):
		if str(entity["type"]) == "portal_local":
			var paired := map_data.local_portal_destination(str(entity["id"]))
			if DungeonMap.valid_arrival_cell(map_data, paired):
				neighbors.append(paired)
	return neighbors


static func reachable_avoiding(map_data: DungeonMap, start: Vector2i, excluded_cells: Dictionary, initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null, region_visitor: Callable = Callable()) -> Dictionary:
	var initial_state := {"opened": {}, "claimed": {}, "keys": initial_keys}
	var result := _explore(map_data, start, true, initial_state, Vector2i(-1, -1), STATE_LIMIT, true, cancellation, false, Vector2i(-1, -1), region_visitor, excluded_cells)
	return {"reachable": result["cells"], "complete": result["complete"] and not GenerationCancellation.requested(cancellation)}


static func _reconstruct_route(start: Vector2i, target: Vector2i, parents: Dictionary) -> Array[Vector2i]:
	var route: Array[Vector2i] = [target]
	while route.back() != start:
		if not parents.has(route.back()):
			return []
		route.append(parents[route.back()])
	route.reverse()
	return route


static func _has_stairs(entities: Array) -> bool:
	for entity in entities:
		if entity["type"] == "stairs_down":
			return true
	return false


static func key_rewards(entity: Dictionary) -> Dictionary:
	var kind: String = str(entity["type"])
	if kind == "key":
		return {"key": 1}
	if kind not in ["chest", "monster"]:
		return {}
	var contents: Array[String] = DungeonMap.chest_contents(entity) if kind == "chest" else DungeonMap.monster_loot_contents(entity)
	var quantities: Dictionary = DungeonMap.chest_item_quantities(entity) if kind == "chest" else DungeonMap.monster_item_quantities(entity)
	var keys: Dictionary = {}
	for item_id in contents:
		var normalized: String = LockCatalog.normalize(item_id)
		if item_id in LockCatalog.LOCK_IDS or item_id == "key_yellow":
			keys[normalized] = int(quantities.get(item_id, 1))
	return keys


static func _signature(state: Dictionary) -> String:
	var opened: Array = state["opened"].keys()
	opened.sort()
	var claimed: Array = state["claimed"].keys()
	claimed.sort()
	var keys: Array = state["keys"].keys()
	keys.sort()
	var counts: Array[String] = []
	for key_id in keys:
		counts.append("%s=%d" % [key_id, int(state["keys"][key_id])])
	return "%s|%s|%s" % [str(opened), str(claimed), ",".join(counts)]


static func escape_region(map_data: DungeonMap, exits: Array[Vector2i]) -> Dictionary:
	var entities_by_cell: Dictionary = {}
	var opened: Dictionary = {}
	for entity in map_data.entities:
		var cell := Vector2i(int(entity["x"]), int(entity["y"]))
		if not entities_by_cell.has(cell):
			entities_by_cell[cell] = []
		entities_by_cell[cell].append(entity)
		if entity["type"] == "door":
			opened[str(entity["id"])] = true
	var cells: Dictionary = {}
	for cell in exits:
		if not cells.has(cell):
			cells.merge(_flood(map_data, cell, opened, entities_by_cell, true)["cells"])
	return cells


static func switching_escape(before: Dictionary, target: DungeonMap, trigger: Vector2i, exits: Array[Vector2i], original: DungeonMap = null) -> Dictionary:
	var budget: int = STATE_LIMIT
	for state in before["watched"]:
		if budget <= 0:
			return {"safe": false, "complete": false}
		var after: Dictionary = _explore(target, trigger, true, state, Vector2i(-1, -1), budget)
		budget -= int(after["expansions"])
		var can_exit := false
		for cell in exits:
			if after["cells"].has(cell):
				can_exit = true
				break
		if not can_exit and original != null and budget > 0:
			var reverted := _explore(original, trigger, true, state, Vector2i(-1, -1), budget)
			budget -= int(reverted.expansions)
			for cell in exits:
				if reverted.cells.has(cell):
					can_exit = true
					break
			if not reverted.complete and not can_exit:
				return {"safe": false, "complete": false}
		if not can_exit:
			return {"safe": false, "complete": bool(after["complete"])}
	return {"safe": not before["watched"].is_empty(), "complete": bool(before["complete"])}


static func nonsecret_access(map_data: DungeonMap, entrances: Array[Vector2i], initial_keys: Dictionary, cancellation: GenerationCancellation) -> Dictionary:
	var excluded := {}
	for door in map_data.secret_doors():
		excluded[Vector2i(int(door.x), int(door.y))] = true
	var cells := {}
	if not excluded.is_empty():
		for entrance in entrances:
			var result := DungeonReachability.reachable_avoiding(map_data, entrance, excluded, initial_keys, cancellation)
			if not result.complete:
				return {"ok": false}
			cells.merge(result.reachable)
	return {"ok": true, "has_secrets": not excluded.is_empty(), "cells": cells}


static func approaches_to(map_data: DungeonMap, start: Vector2i, target: Vector2i, initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> Dictionary:
	if start == target:
		return {"complete": not GenerationCancellation.requested(cancellation), "cells": []}
	var approaches := {}
	var visitor := func(origin: Vector2i, reachable: Dictionary, entities_by_cell: Dictionary, state: Dictionary) -> void:
		for entity in entities_by_cell.get(target, []):
			if entity.type == "door" and not state.opened.has(entity.id) and not LockCatalog.can_open(entity, state.keys):
				return
		for direction: Vector2i in DIRECTIONS:
			var cell := target + direction
			if reachable.has(cell) and target in route_neighbors(map_data, cell, origin, entities_by_cell):
				approaches[cell] = true
	var initial_state := {"opened": {}, "claimed": {}, "keys": initial_keys}
	var result := _explore(map_data, start, true, initial_state, Vector2i(-1, -1), STATE_LIMIT, true, cancellation, false, Vector2i(-1, -1), Callable(), {target: true}, visitor)
	var complete: bool = result.complete and not GenerationCancellation.requested(cancellation)
	return {"complete": complete, "cells": approaches.keys() if complete else []}

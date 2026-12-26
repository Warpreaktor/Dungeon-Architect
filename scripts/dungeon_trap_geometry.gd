class_name DungeonTrapGeometry
extends RefCounted

const NO_CELL := DungeonPopulationGeometry.NO_CELL
const DIRECTIONS := DungeonReachability.DIRECTIONS

enum ApproachRequirement { UNKNOWN, AVOIDABLE, REQUIRED }

var _map: DungeonMap
var _geometry: DungeonPopulationGeometry
var _keys: Dictionary = {}
var _complete := false
var _positions: Dictionary = {}
var _area: Dictionary = {}
var _targets: Dictionary = {}
var _secret_access: Dictionary = {}
var _affected_terrain: Dictionary = {}
var _approach_cache: Dictionary = {}
var _portal_protected: Dictionary = {}


static func analyze(map_data: DungeonMap, parameters: DungeonTrapParameters, additional_entrances: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> DungeonTrapGeometry:
	var result := DungeonTrapGeometry.new()
	if map_data == null or parameters == null or GenerationCancellation.requested(cancellation):
		return result
	var settings: Dictionary = parameters.to_dict().get("settings", {})
	if settings.is_empty():
		return result
	result._map = map_data.copy_for_population()
	result._keys = initial_keys.duplicate(true)
	result._geometry = DungeonPopulationGeometry.analyze_with_protection(result._map, settings.entrance_protection_distance, additional_entrances, reserved_cells, result._keys, cancellation)
	if not result._geometry.is_complete():
		return result
	result._secret_access = DungeonReachability.nonsecret_access(result._map, result._geometry.entrances(), result._keys, cancellation)
	if not result._secret_access.ok:
		return result
	result._build(parameters, settings.entrance_protection_distance, cancellation)
	result._complete = not GenerationCancellation.requested(cancellation)
	return result


func is_complete() -> bool:
	return _complete


func entrances() -> Array[Vector2i]:
	return _geometry.entrances() if _complete else []


func area_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _complete:
		cells.assign(_area.keys())
	return cells


func position_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _complete:
		cells.assign(_positions.keys())
	return cells


func candidates(trap_id: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _complete:
		for cell: Vector2i in _positions:
			if trap_id in _positions[cell].trap_ids:
				cells.append(cell)
	return cells


func can_place(trap_id: String, cell: Vector2i) -> bool:
	return _complete and _positions.has(cell) and trap_id in _positions[cell].trap_ids


func edge_axis_at(cell: Vector2i) -> String:
	var axes := edge_axes(cell)
	return "" if axes.is_empty() else axes[0]


func edge_axes(cell: Vector2i) -> Array:
	return _positions.get(cell, {}).get("axes", {}).keys()


func supports_axis(cell: Vector2i, axis: String, id: String) -> bool:
	return id in _positions.get(cell, {}).get("axes", {}).get(axis, [])


func position_info(cell: Vector2i) -> Dictionary:
	return _positions.get(cell, {}).duplicate(true) if _complete else {}


func cell_info(cell: Vector2i) -> Dictionary:
	if not _complete:
		return {}
	var info := _geometry.cell_info(cell)
	if info.is_empty():
		return info
	info["entrance_protected"] = bool(info.entrance_protected) or _portal_protected.has(cell)
	info["candidate"] = _positions.has(cell)
	info["eligible_area"] = _area.has(cell)
	info["depth"] = _geometry.depth_at(cell)
	info["secret_area"] = bool(info.reachable) and is_secret_only(cell)
	info["narrow_passage"] = _map.narrow_passage_axis(cell) != Vector2i.ZERO
	for entity in _map.entities_at(cell.x, cell.y):
		if entity.type == "door":
			info["door_id"] = str(entity.id)
			info["secret_door"] = DungeonMap.is_secret_door(entity)
			info["door_trap_id"] = DungeonMap.door_trap_id(entity)
		elif TrapCatalog.is_floor_entity(entity):
			info["floor_trap_id"] = DungeonMap.trap_id(entity)
	var directions: Array[Vector2i] = []
	for direction: Vector2i in DIRECTIONS:
		if _map.get_terrain(cell.x + direction.x, cell.y + direction.y) == "floor":
			directions.append(direction)
	info["corner"] = directions.size() == 2 and directions[0] != -directions[1]
	return info


func is_secret_only(cell: Vector2i) -> bool:
	return bool(_secret_access.get("has_secrets", false)) and not _secret_access.cells.has(cell)


func rooms() -> Array:
	return _geometry.rooms() if _complete else []


func components() -> Array:
	return _geometry.components() if _complete else []


func route_neighbors(cell: Vector2i) -> Array[Vector2i]:
	return _geometry.route_neighbors(cell) if _complete and (not _geometry.is_route_terminal(cell) or cell in _geometry.entrances()) else []


func route_distances(cell: Vector2i, distance: int, cancellation: GenerationCancellation) -> Dictionary:
	var distances := {cell: 0}
	var pending: Array[Vector2i] = [cell]
	var head := 0
	while head < pending.size():
		if GenerationCancellation.requested(cancellation):
			return {}
		var current := pending[head]
		head += 1
		if distances[current] >= distance:
			continue
		for neighbor in route_neighbors(current):
			if not distances.has(neighbor):
				distances[neighbor] = distances[current] + 1
				pending.append(neighbor)
	return distances


func targets() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _complete:
		var ids := _targets.keys()
		ids.sort()
		for id in ids:
			result.append(_targets[id].duplicate(true))
	return result


func reachable_doors() -> Dictionary:
	var doors := {}
	if _complete:
		for entity in _map.entities:
			if entity.type == "door" and not DungeonMap.is_secret_door(entity):
				var cell := Vector2i(int(entity.x), int(entity.y))
				if _geometry.cell_info(cell).get("reachable", false) and not is_secret_only(cell):
					doors[cell] = str(entity.id)
	return doors


func _build(parameters: DungeonTrapParameters, protection_distance: int, cancellation: GenerationCancellation) -> void:
	var floor_ids := parameters.allowed_trap_ids("floor")
	var door_ids := parameters.allowed_trap_ids("door")
	var edge_ids := parameters.allowed_trap_ids("edge")
	_protect_portal_arrivals(protection_distance, cancellation)
	for mark in _map.sliding_plates_marks():
		for cell in SlidingPlates.reserved_cells(mark):
			_affected_terrain[cell] = true
	for entity in _map.entities:
		if GenerationCancellation.requested(cancellation):
			return
		var cell := Vector2i(int(entity.x), int(entity.y))
		if not _geometry.cell_info(cell).get("reachable", false):
			continue
		var source := DungeonRewardSourceCatalog.for_entity(entity)
		if entity.type == "monster" or source != null:
			_targets[str(entity.id)] = {"id": str(entity.id), "cell": cell, "kind": str(entity.type), "source_id": source.source_id if source != null else "", "monster_ids": DungeonMap.monster_party_ids(entity) if entity.type == "monster" else []}
	for y in range(_map.height):
		if GenerationCancellation.requested(cancellation):
			return
		for x in range(_map.width):
			var cell := Vector2i(x, y)
			var info := _geometry.cell_info(cell)
			if not info.get("reachable", false) or info.get("reserved", false) or info.get("entrance_protected", false) or _portal_protected.has(cell) or is_secret_only(cell):
				continue
			var entities := _map.entities_at(x, y)
			var door: Dictionary = {}
			var occupied := false
			for entity in entities:
				if entity.type == "door" and not DungeonMap.is_secret_door(entity):
					door = entity
				elif entity.type != "trap" or not DungeonTrapCatalog.is_eligible(DungeonMap.trap_id(entity)):
					occupied = true
			var trap_ids: Array[String] = []
			if not door.is_empty() and not occupied and entities.size() == 1:
				var valid_ids := _valid_types(door_ids, cell)
				if not valid_ids.is_empty():
					_area[cell] = true
					if not door.get("properties", {}).has("trap"):
						trap_ids = valid_ids
			elif door.is_empty() and not occupied:
				var valid_ids := _valid_types(floor_ids, cell)
				if not valid_ids.is_empty():
					_area[cell] = true
					if entities.is_empty():
						trap_ids = valid_ids
			var axes := {}
			if not edge_ids.is_empty() and entities.is_empty():
				var directions: Array = [Vector2i.RIGHT, Vector2i.DOWN] if (x + y) % 2 == 0 else [Vector2i.DOWN, Vector2i.RIGHT]
				for direction: Vector2i in directions:
					var other := cell + direction
					var other_info := _geometry.cell_info(other)
					if not other_info.get("reachable", false) or other_info.get("reserved", false) or other_info.get("entrance_protected", false) or _portal_protected.has(other) or is_secret_only(other) or not _map.entities_at(other.x, other.y).is_empty():
						continue
					if not _map.edge_trap_error(cell, other).is_empty():
						continue
					var axis := DungeonMap.edge_axis(DungeonMap.edge_key(cell, other))
					for id in edge_ids:
						if not TrapCatalog.definition(id).accepts_position(_map, cell, other):
							continue
						if not axes.has(axis):
							axes[axis] = []
						axes[axis].append(id)
						if id not in trap_ids:
							trap_ids.append(id)
						_area[cell] = true
			if not trap_ids.is_empty():
				_positions[cell] = {"cell": cell, "placement": "floor" if door.is_empty() else "door", "door_id": str(door.get("id", "")), "trap_ids": trap_ids, "axes": axes}


func _protect_portal_arrivals(distance: int, cancellation: GenerationCancellation) -> void:
	var pending: Array[Vector2i] = []
	for entity in _map.entities:
		if entity.type != "portal_local":
			continue
		var destination := _map.local_portal_destination(entity.id)
		if _geometry.cell_info(destination).get("reachable", false) and not _portal_protected.has(destination):
			_portal_protected[destination] = 0
			pending.append(destination)
	var head := 0
	while head < pending.size():
		if GenerationCancellation.requested(cancellation):
			return
		var cell := pending[head]
		head += 1
		var steps: int = _portal_protected[cell]
		if steps >= distance or _geometry.is_route_terminal(cell):
			continue
		for neighbor in _geometry.route_neighbors(cell):
			if not _portal_protected.has(neighbor):
				_portal_protected[neighbor] = steps + 1
				pending.append(neighbor)


func _valid_types(ids: Array[String], cell: Vector2i) -> Array[String]:
	var result: Array[String] = []
	for trap_id in ids:
		var definition := TrapCatalog.definition(trap_id)
		if not _map.trap_placement_error(definition, cell).is_empty():
			continue
		if definition.placement_constraint == "narrow_passage" and DIRECTIONS.any(func(direction: Vector2i) -> bool: return _affected_terrain.has(cell + direction)):
			continue
		result.append(trap_id)
	return result


## Подходы, достижимые до первого вступления на клетку цели.
func approach_cells(target_id: String, cancellation: GenerationCancellation = null) -> Dictionary:
	if not _complete or not _targets.has(target_id) or GenerationCancellation.requested(cancellation):
		return {"complete": false, "cells": []}
	if _approach_cache.has(target_id):
		return _approach_cache[target_id].duplicate(true)
	var target: Vector2i = _targets[target_id].cell
	var cells: Array[Vector2i] = []
	for entrance in entrances():
		var result := DungeonReachability.approaches_to(_map, entrance, target, _keys, cancellation)
		if not result.complete:
			return {"complete": false, "cells": []}
		for cell: Vector2i in result.cells:
			if not cells.has(cell):
				cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	if GenerationCancellation.requested(cancellation):
		return {"complete": false, "cells": []}
	var result := {"complete": true, "cells": cells}
	_approach_cache[target_id] = result
	return result.duplicate(true)


## Обязательность клетки, а не гарантированное срабатывание или урон ловушки.
func approach_requirement(target_id: String, cell: Vector2i, cancellation: GenerationCancellation = null) -> ApproachRequirement:
	if not _complete or not _targets.has(target_id) or not _positions.has(cell) or GenerationCancellation.requested(cancellation):
		return ApproachRequirement.UNKNOWN
	var target: Vector2i = _targets[target_id].cell
	var complete := true
	for entrance in entrances():
		var result := DungeonReachability.reachable_avoiding(_map, entrance, {cell: true}, _keys, cancellation)
		if GenerationCancellation.requested(cancellation):
			return ApproachRequirement.UNKNOWN
		if result.reachable.has(target):
			return ApproachRequirement.AVOIDABLE
		complete = complete and bool(result.complete)
	return ApproachRequirement.REQUIRED if complete and _affected_terrain.is_empty() else ApproachRequirement.UNKNOWN

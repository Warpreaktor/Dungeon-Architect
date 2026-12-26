class_name DungeonTrapPatterns
extends RefCounted

var _geometry: DungeonTrapGeometry
var _parameters: DungeonTrapParameters
var _minimum_distance: int
var _targets: Dictionary = {}


static func create(geometry: DungeonTrapGeometry, parameters: DungeonTrapParameters) -> DungeonTrapPatterns:
	if geometry == null or not geometry.is_complete() or parameters == null:
		return null
	var result := DungeonTrapPatterns.new()
	result._geometry = geometry
	result._parameters = parameters
	result._minimum_distance = int(parameters.to_dict().settings.trap_min_distance)
	for target in geometry.targets():
		result._targets[target.id] = target
	return result


func candidates(pattern_id: String, cancellation: GenerationCancellation = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var pattern := DungeonTrapPatternCatalog.definition(pattern_id)
	if pattern == null or _parameters.pattern_weight(pattern_id) <= 0.0 or GenerationCancellation.requested(cancellation):
		return result
	if pattern.trap_count == 2 and _minimum_distance > pattern.pair_max_distance:
		return result
	if pattern.anchor_kind != "cell":
		for target in _targets.values():
			if GenerationCancellation.requested(cancellation):
				return []
			if not _matches_target(pattern, target):
				continue
			var approaches := _geometry.approach_cells(target.id, cancellation)
			if not approaches.complete:
				continue
			var cells := _approach_candidates(pattern, target.cell, approaches.cells, cancellation)
			for cell in cells:
				if _matches_cell(pattern, cell):
					result.append(_proposal(pattern, [cell], target.id))
	else:
		for cell in _geometry.position_cells():
			if GenerationCancellation.requested(cancellation):
				return []
			if not _matches_cell(pattern, cell):
				continue
			if pattern.placement == "edge":
				for axis in _geometry.edge_axes(cell):
					var proposal := _proposal(pattern, [cell])
					proposal["edge_axis"] = axis
					result.append(proposal)
			elif pattern.trap_count == 2:
				var distances := _neighborhood(cell, pattern.pair_max_distance, cancellation)
				var partners := 0
				for partner: Vector2i in distances:
					if distances[partner] < maxi(pattern.pair_min_distance, _minimum_distance) or not _precedes(cell, partner) or not _matches_cell(pattern, partner):
						continue
					result.append(_proposal(pattern, [cell, partner]))
					partners += 1
					if partners >= pattern.pair_partner_limit:
						break
			else:
				result.append(_proposal(pattern, [cell]))
	return [] if GenerationCancellation.requested(cancellation) else result


func _matches_target(pattern: DungeonTrapPattern, target: Dictionary) -> bool:
	if _geometry.is_secret_only(target.cell):
		return false
	if pattern.anchor_kind == "monster":
		return target.kind == "monster"
	return is_reward_target(target)


static func is_reward_target(target: Dictionary) -> bool:
	var source := DungeonRewardSourceCatalog.definition(target.source_id)
	return source != null and source.entity_type != "monster" and not DungeonMap.is_exit({"type": source.entity_type})


func _matches_cell(pattern: DungeonTrapPattern, cell: Vector2i) -> bool:
	var position := _geometry.position_info(cell)
	if position.is_empty() or _pattern_ids(pattern, cell).is_empty():
		return false
	var info := _geometry.cell_info(cell)
	if not pattern.geometry_kinds.is_empty() and not info.kind in pattern.geometry_kinds:
		return false
	if pattern.corner_or_junction and not info.corner and info.kind != DungeonPopulationGeometry.JUNCTION:
		for neighbor in _geometry.route_neighbors(cell):
			var neighbor_info := _geometry.cell_info(neighbor)
			if _adjacent(cell, neighbor) and (neighbor_info.kind == DungeonPopulationGeometry.JUNCTION or (neighbor_info.corner and int(neighbor_info.entrance_distance) < int(info.entrance_distance))):
				return true
		return false
	return true


func _pattern_ids(pattern: DungeonTrapPattern, cell: Vector2i) -> Array:
	return _geometry.position_info(cell).get("trap_ids", []).filter(func(id: String) -> bool: return TrapCatalog.definition(id).placement == pattern.placement)


func _approach_candidates(pattern: DungeonTrapPattern, target: Vector2i, approaches: Array, cancellation: GenerationCancellation) -> Array[Vector2i]:
	var distances := {}
	var pending: Array[Vector2i] = []
	for cell: Vector2i in approaches:
		if pattern.toward_entrance and int(_geometry.cell_info(cell).entrance_distance) >= int(_geometry.cell_info(target).entrance_distance):
			continue
		distances[cell] = 0
		pending.append(cell)
	var head := 0
	while head < pending.size():
		if GenerationCancellation.requested(cancellation):
			return []
		var cell := pending[head]
		head += 1
		if distances[cell] >= pattern.approach_distance:
			continue
		for neighbor in _geometry.route_neighbors(cell):
			if neighbor == target or distances.has(neighbor) or not _adjacent(cell, neighbor):
				continue
			if pattern.toward_entrance and int(_geometry.cell_info(neighbor).entrance_distance) >= int(_geometry.cell_info(cell).entrance_distance):
				continue
			distances[neighbor] = distances[cell] + 1
			pending.append(neighbor)
	var cells: Array[Vector2i] = []
	for cell in pending:
		if not pattern.toward_entrance or distances[cell] > 0:
			cells.append(cell)
	cells.sort_custom(_precedes)
	return cells


func _neighborhood(start: Vector2i, radius: int, cancellation: GenerationCancellation) -> Dictionary:
	var distances := {start: 0}
	var pending: Array[Vector2i] = [start]
	var head := 0
	while head < pending.size():
		if GenerationCancellation.requested(cancellation):
			return {}
		var cell := pending[head]
		head += 1
		if distances[cell] >= radius:
			continue
		for neighbor in _geometry.route_neighbors(cell):
			if _adjacent(cell, neighbor) and not distances.has(neighbor):
				distances[neighbor] = distances[cell] + 1
				pending.append(neighbor)
	return distances


static func _adjacent(left: Vector2i, right: Vector2i) -> bool:
	return absi(left.x - right.x) + absi(left.y - right.y) == 1


static func _precedes(left: Vector2i, right: Vector2i) -> bool:
	return left.y < right.y or (left.y == right.y and left.x < right.x)


func _proposal(pattern: DungeonTrapPattern, cells: Array[Vector2i], target_id: String = "") -> Dictionary:
	return {"pattern_id": pattern.pattern_id, "cells": cells, "target_id": target_id, "weight": _parameters.pattern_weight(pattern.pattern_id), "trap_count": pattern.trap_count}


func resolve(candidate: Dictionary, budget: DungeonTrapBudget, rng: RandomNumberGenerator, cancellation: GenerationCancellation = null, type_weight: Callable = Callable(), accept_group: Callable = Callable(), rejections: Dictionary = {}) -> Dictionary:
	if budget == null or budget.geometry() != _geometry or rng == null or GenerationCancellation.requested(cancellation):
		return {}
	var pattern := DungeonTrapPatternCatalog.definition(str(candidate.get("pattern_id", "")))
	if pattern == null or _parameters.pattern_weight(pattern.pattern_id) <= 0.0:
		return {}
	var cells := _validated_cells(pattern, candidate, cancellation)
	if cells.is_empty():
		_reject(rejections, "invalid_pattern_cells")
		return {}
	for cell in cells:
		if budget.is_trapped(cell, candidate.get("edge_axis", "")) or budget.is_safe_reserved(cell):
			_reject(rejections, "occupied_or_reserved")
			return {}
	var result := _proposal(pattern, cells, str(candidate.get("target_id", "")))
	result["placements"] = []
	result["safe_cells"] = []
	result["cost"] = 0.0
	result["allow_monster_combination"] = pattern.allow_monster_combination
	result["approach_requirement"] = DungeonTrapGeometry.ApproachRequirement.UNKNOWN
	if pattern.anchor_kind != "cell":
		var target: Dictionary = _targets.get(str(candidate.get("target_id", "")), {})
		if target.is_empty() or not _matches_target(pattern, target):
			return {}
		if pattern.trap_count == 0:
			if budget.is_trapped(target.cell):
				_reject(rejections, "occupied_approach")
				return {}
			result.safe_cells = cells
			return result
		if pattern.anchor_kind == "reward":
			result.approach_requirement = _geometry.approach_requirement(target.id, cells[0], cancellation)
	if GenerationCancellation.requested(cancellation):
		return {}
	var axis: String = candidate.get("edge_axis", "")
	var choices := _pattern_ids(pattern, cells[0])
	if pattern.placement == "edge":
		choices = choices.filter(func(id: String) -> bool: return _geometry.supports_axis(cells[0], axis, id))
		result["edge_axis"] = axis
	var first_ids := _weighted_order(choices, rng, cells[0], type_weight)
	var second_ids: Array[String] = [""]
	if cells.size() > 1:
		second_ids = _weighted_order(_pattern_ids(pattern, cells[1]), rng, cells[1], type_weight)
	if first_ids.is_empty() or second_ids.is_empty():
		_reject(rejections, "no_weighted_type")
	for first in first_ids:
		for second in second_ids:
			if GenerationCancellation.requested(cancellation):
				return {}
			var placements: Array[Dictionary] = [_placement(first, cells[0], axis)]
			if not second.is_empty():
				placements.append(_placement(second, cells[1]))
			if accept_group.is_valid() and not accept_group.call(placements):
				_reject(rejections, "type_repeat_limit")
				continue
			var evaluation := budget.evaluate_group(placements, pattern.allow_monster_combination, cancellation) if placements.size() > 1 else budget.evaluate(first, cells[0], pattern.allow_monster_combination, cancellation, axis)
			if evaluation.ok:
				result.placements = placements
				result.cost = evaluation.cost
				return result
			_reject(rejections, str(evaluation.get("reason", "placement_failed")))
	return {}


func _validated_cells(pattern: DungeonTrapPattern, candidate: Dictionary, cancellation: GenerationCancellation) -> Array[Vector2i]:
	var raw: Variant = candidate.get("cells", [])
	if not raw is Array or raw.size() != maxi(pattern.trap_count, 1):
		return []
	var cells: Array[Vector2i] = []
	for cell in raw:
		if not cell is Vector2i or cells.has(cell) or not _matches_cell(pattern, cell):
			return []
		cells.append(cell)
	if pattern.anchor_kind != "cell":
		var target: Dictionary = _targets.get(str(candidate.get("target_id", "")), {})
		if target.is_empty() or not _matches_target(pattern, target):
			return []
		var approaches := _geometry.approach_cells(target.id, cancellation)
		if not approaches.complete or cells[0] not in _approach_candidates(pattern, target.cell, approaches.cells, cancellation):
			return []
	elif not str(candidate.get("target_id", "")).is_empty():
		return []
	if cells.size() > 1:
		var distances := _neighborhood(cells[0], pattern.pair_max_distance, cancellation)
		if int(distances.get(cells[1], -1)) < maxi(pattern.pair_min_distance, _minimum_distance):
			return []
	return [] if GenerationCancellation.requested(cancellation) else cells


func _placement(trap_id: String, cell: Vector2i, axis: String = "") -> Dictionary:
	var result := {"trap_id": trap_id, "cell": cell, "door_id": _geometry.position_info(cell).door_id}
	if TrapCatalog.definition(trap_id).placement == "edge":
		result["edge_axis"] = axis
	return result


func _weighted_order(ids: Array, rng: RandomNumberGenerator, cell: Vector2i, type_weight: Callable) -> Array[String]:
	var pending: Array[String] = []
	var weights := {}
	for id in ids:
		var weight := _parameters.trap_weight(id) * (float(type_weight.call(id, cell)) if type_weight.is_valid() else 1.0)
		if is_finite(weight) and weight > 0.0:
			pending.append(id)
			weights[id] = weight
	var result: Array[String] = []
	while not pending.is_empty():
		var total := 0.0
		for id in pending:
			total += float(weights[id])
		var roll := rng.randf() * total
		var index := pending.size() - 1
		for i in range(pending.size()):
			roll -= float(weights[pending[i]])
			if roll < 0.0:
				index = i
				break
		result.append(pending[index])
		pending.remove_at(index)
	return result


func reserve(resolved: Dictionary, budget: DungeonTrapBudget, cancellation: GenerationCancellation = null) -> Dictionary:
	if budget == null or budget.geometry() != _geometry or resolved.is_empty() or GenerationCancellation.requested(cancellation):
		return {"ok": false, "reason": "invalid_pattern"}
	var pattern := DungeonTrapPatternCatalog.definition(str(resolved.get("pattern_id", "")))
	if pattern == null or _parameters.pattern_weight(pattern.pattern_id) <= 0.0:
		return {"ok": false, "reason": "invalid_pattern"}
	var cells := _validated_cells(pattern, resolved, cancellation)
	var raw: Variant = resolved.get("placements", [])
	if cells.is_empty() or not raw is Array or raw.size() != pattern.trap_count:
		return {"ok": false, "reason": "invalid_pattern"}
	if pattern.trap_count == 0:
		var target: Dictionary = _targets[resolved.target_id]
		if budget.is_trapped(target.cell) or not budget.reserve_safe_approach(cells[0]):
			return {"ok": false, "reason": "occupied_approach"}
		return {"ok": true, "cost": 0.0}
	var placements: Array[Dictionary] = []
	for i in range(raw.size()):
		var placement: Variant = raw[i]
		if not placement is Dictionary or not placement.get("trap_id") is String or placement.get("cell") != cells[i] or placement.get("door_id") != _geometry.position_info(cells[i]).door_id:
			return {"ok": false, "reason": "invalid_pattern"}
		if placement.trap_id not in _pattern_ids(pattern, cells[i]) or placement.get("edge_axis", "") != resolved.get("edge_axis", ""):
			return {"ok": false, "reason": "invalid_pattern"}
		placements.append(placement)
	return budget.reserve_group(placements, pattern.allow_monster_combination, cancellation)


static func _reject(counts: Dictionary, reason: String) -> void:
	counts[reason] = int(counts.get(reason, 0)) + 1

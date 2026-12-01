class_name DungeonRewardPlacement
extends RefCounted

const RULES: DungeonRewardPlacementRules = preload("res://data/dungeon_reward_placement_rules.tres")


static func select(map_data: DungeonMap, parameters: DungeonTreasureParameters, seed_value: int, initial_keys: Dictionary = {}, reserved_cells: Array[Vector2i] = [], cancellation: GenerationCancellation = null, distribution: DungeonDistributionProfile = DungeonRewardProgression.PROFILE, rules: DungeonRewardPlacementRules = RULES, entry_cells: Array[Vector2i] = [], source_ids: Array[String] = []) -> Dictionary:
	if map_data == null or parameters == null or distribution == null or not distribution.validation_error().is_empty() or rules == null or not rules.is_valid():
		return _failure("invalid_input")
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	var difficulty := DungeonRouteDifficulty.analyze(map_data, entry_cells, initial_keys, cancellation)
	if not difficulty.is_complete():
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_progression")
	var secret_access := _nonsecret_access(map_data, difficulty.entrances(), initial_keys, cancellation)
	if not secret_access.ok:
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_secret_access")
	var reserved := _reserved(map_data, reserved_cells)
	for cell in difficulty.entrances():
		reserved[cell] = true
	var monsters := {}
	var blocked := {}
	var existing_count := 0
	for entity in map_data.entities:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		var cell := Vector2i(int(entity.x), int(entity.y))
		if entity.type == "monster":
			monsters[cell] = true
		var definition := DungeonRewardSourceCatalog.for_entity(entity)
		if definition != null and definition.placement_weight > 0.0:
			existing_count += 1
			_mark_spacing(blocked, cell, rules.minimum_spacing)
	var sources := _placement_sources(source_ids)
	var can_overlap := sources.any(func(source: DungeonRewardSourceDefinition) -> bool: return source.allows_monster_overlap)
	var candidates: Array[Vector2i] = []
	var info := {}
	var multipliers := {}
	for cell in difficulty.reachable_cells():
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if reserved.has(cell) or not difficulty.is_reachable(cell) or not _available(map_data, cell, can_overlap):
			continue
		var guarded := monsters.has(cell)
		var degree := 0
		for direction: Vector2i in DungeonReachability.DIRECTIONS:
			var neighbor := cell + direction
			if map_data.get_terrain(neighbor.x, neighbor.y) == "floor":
				degree += 1
				guarded = guarded or monsters.has(neighbor)
		var branch := not difficulty.is_main_route(cell)
		var dead_end := degree <= 1
		var secret_area: bool = secret_access.has_secrets and not secret_access.cells.has(cell)
		var route := difficulty.route_info(cell)
		info[cell] = {"cell": cell, "depth": difficulty.depth_at(cell), "difficulty": difficulty.relative_difficulty_at(cell), "goal_score": difficulty.goal_score(cell),
			"guarded": guarded, "monster_overlap": monsters.has(cell), "combat_required": bool(route.get("combat_required", false)),
			"branch": branch, "dead_end": dead_end, "secret_area": secret_area, "hidden": false, "final": false}
		multipliers[cell] = (rules.branch_weight if branch else 1.0) * (rules.dead_end_weight if dead_end else 1.0) * (rules.secret_area_weight if secret_area else 1.0)
		candidates.append(cell)
	var target := maxi(0, parameters.source_target(candidates.size() + existing_count) - existing_count)
	var spatial := DungeonSpatialDistribution.analyze_depths(distribution, candidates, func(cell: Vector2i) -> float:
		return distribution.effective_depth(difficulty.depth_at(cell), difficulty.relative_difficulty_at(cell)), cancellation, multipliers)
	if not spatial.is_complete():
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "invalid_distribution")
	var order := spatial.ordered_cells(seed_value, cancellation)
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var guarded_target := roundi(float(target) * parameters.guarded_probability())
	var selected: Array[Dictionary] = []
	var guarded_count := 0
	if target > 0:
		var final_cell := DungeonProgression.NO_CELL
		var best_score := -1.0
		for cell in order:
			if GenerationCancellation.requested(cancellation):
				return _failure("cancelled")
			if blocked.has(cell) or not _fits_quota(info[cell], 0, 0, target, guarded_target):
				continue
			var score: float = info[cell].goal_score
			if score > best_score:
				best_score = score
				final_cell = cell
		if final_cell != DungeonProgression.NO_CELL:
			info[final_cell].final = true
			guarded_count += _take(info[final_cell], selected, blocked, rules, rng)
	if target > selected.size() and not selected.any(func(slot: Dictionary) -> bool: return not slot.guarded and not slot.combat_required):
		for cell in order:
			if GenerationCancellation.requested(cancellation):
				return _failure("cancelled")
			var slot: Dictionary = info[cell]
			if blocked.has(cell) or slot.guarded or slot.combat_required or not _fits_quota(slot, selected.size(), guarded_count, target, guarded_target):
				continue
			guarded_count += _take(slot, selected, blocked, rules, rng)
			break
	if target > selected.size() and not selected.is_empty() and not (selected.any(func(slot: Dictionary) -> bool: return slot.branch) and selected.any(func(slot: Dictionary) -> bool: return not slot.branch)):
		for cell in order:
			if GenerationCancellation.requested(cancellation):
				return _failure("cancelled")
			var slot: Dictionary = info[cell]
			if blocked.has(cell) or slot.branch == selected[0].branch or not _fits_quota(slot, selected.size(), guarded_count, target, guarded_target):
				continue
			guarded_count += _take(slot, selected, blocked, rules, rng)
			break
	for cell in order:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if selected.size() >= target:
			break
		if not blocked.has(cell) and _fits_quota(info[cell], selected.size(), guarded_count, target, guarded_target):
			guarded_count += _take(info[cell], selected, blocked, rules, rng)
	for cell in order:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if selected.size() >= target:
			break
		if not blocked.has(cell):
			guarded_count += _take(info[cell], selected, blocked, rules, rng)
	if not selected.is_empty() and not selected.any(func(slot: Dictionary) -> bool: return slot.final):
		var best: Dictionary = selected[0]
		for slot in selected:
			if slot.goal_score > best.goal_score:
				best = slot
		best.final = true
	var cells: Array[Vector2i] = []
	for slot in selected:
		cells.append(slot.cell)
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	return {"ok": true, "cells": cells, "slots": selected, "target": target, "existing_count": existing_count,
		"guarded_target": guarded_target, "guarded_count": guarded_count, "unplaced_count": target - cells.size()}


static func resolve_sources(selection: Dictionary, allocation: Dictionary, seed_value: int, cancellation: GenerationCancellation = null, source_ids: Array[String] = []) -> Dictionary:
	if not selection.get("ok", false) or not allocation.get("ok", false):
		return _failure("invalid_input")
	var slots := {}
	for slot in selection.slots:
		slots[slot.cell] = slot
	var sources := _placement_sources(source_ids)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var placements: Array[Dictionary] = []
	var seen := {}
	var unplaced_value := 0.0
	var unplaced_cells: Array[Vector2i] = []
	for reward_slot in allocation.allocations:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if not slots.has(reward_slot.cell) or seen.has(reward_slot.cell):
			return _failure("invalid_slot")
		seen[reward_slot.cell] = true
		if reward_slot.rewards.is_empty():
			continue
		var assessed := DungeonRewardValue.evaluate_rewards(reward_slot.rewards)
		if not assessed.valid or not assessed.resolved or not is_equal_approx(float(assessed.value), float(reward_slot.value)):
			return _failure("invalid_rewards")
		var slot: Dictionary = slots[reward_slot.cell]
		var candidates := sources_for_slot(slot, sources)
		var source := DungeonRewardSourceCatalog.choose_from(reward_slot.rewards, candidates, rng)
		if source == null:
			unplaced_value += float(reward_slot.value)
			unplaced_cells.append(reward_slot.cell)
			continue
		var placement := slot.duplicate(true)
		placement.merge({"source_id": source.source_id, "entity_type": source.entity_type, "options": source.placement_options(),
			"rewards": reward_slot.rewards.duplicate(true), "value": reward_slot.value})
		placements.append(placement)
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	if not placements.is_empty() and not placements.any(func(placement: Dictionary) -> bool: return placement.final):
		var best: Dictionary = placements[0]
		for placement in placements:
			if placement.goal_score > best.goal_score:
				best = placement
		best.final = true
	return {"ok": true, "placements": placements, "unplaced_value": unplaced_value, "unplaced_cells": unplaced_cells}


static func sources_for_slot(slot: Dictionary, sources: Array[DungeonRewardSourceDefinition]) -> Array[DungeonRewardSourceDefinition]:
	return sources.filter(func(source: DungeonRewardSourceDefinition) -> bool:
		return (not slot.monster_overlap or source.allows_monster_overlap) and (not slot.hidden or source.supports_hidden))


static func _placement_sources(source_ids: Array[String] = []) -> Array[DungeonRewardSourceDefinition]:
	return DungeonRewardSourceCatalog.placement_sources().filter(func(source: DungeonRewardSourceDefinition) -> bool:
		return source.entity_type in DungeonMap.ENTITY_TYPES and (source_ids.is_empty() or source.source_id in source_ids))


static func _nonsecret_access(map_data: DungeonMap, entrances: Array[Vector2i], initial_keys: Dictionary, cancellation: GenerationCancellation) -> Dictionary:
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


static func _reserved(map_data: DungeonMap, reserved_cells: Array[Vector2i]) -> Dictionary:
	var result := {}
	for cell in reserved_cells:
		result[cell] = true
	for mark in map_data.sliding_plates_marks():
		for cell in SlidingPlates.reserved_cells(mark):
			result[cell] = true
	for entity in map_data.entities:
		if entity.type == "portal_local":
			result[map_data.local_portal_destination(entity.id)] = true
	return result


static func _available(map_data: DungeonMap, cell: Vector2i, can_overlap: bool) -> bool:
	if map_data.get_terrain(cell.x, cell.y) != "floor":
		return false
	for entity in map_data.entities_at(cell.x, cell.y):
		if entity.type != "monster" or not can_overlap or not DungeonReachability.key_rewards(entity).is_empty():
			return false
	return true


static func _fits_quota(slot: Dictionary, count: int, guarded_count: int, target: int, guarded_target: int) -> bool:
	return guarded_count < guarded_target if slot.guarded else count - guarded_count < target - guarded_target


static func _take(slot: Dictionary, selected: Array[Dictionary], blocked: Dictionary, rules: DungeonRewardPlacementRules, rng: RandomNumberGenerator) -> int:
	var chosen := slot.duplicate(true)
	chosen.hidden = chosen.branch and not chosen.secret_area and rng.randf() < rules.hidden_probability
	chosen.secret = chosen.secret_area or chosen.hidden
	selected.append(chosen)
	_mark_spacing(blocked, chosen.cell, rules.minimum_spacing)
	return int(chosen.guarded)


static func _mark_spacing(blocked: Dictionary, cell: Vector2i, distance: int) -> void:
	for y in range(1 - distance, distance):
		for x in range(1 - distance, distance):
			if absi(x) + absi(y) < distance:
				blocked[cell + Vector2i(x, y)] = true


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

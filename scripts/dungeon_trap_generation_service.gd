class_name DungeonTrapGenerationService
extends RefCounted

const ALGORITHM_VERSION := DungeonTrapSessionLayout.ALGORITHM_VERSION


static func prepare() -> void:
	DungeonRewardService.prepare()
	TrapCatalog.list_ids()
	for directory in [DungeonTrapCatalog.DIRECTORY, DungeonTrapPatternCatalog.DIRECTORY]:
		ResourceCatalog.warm(directory)


static func generate(map_snapshot: DungeonMap, parameters: DungeonTrapParameters, seed_value: int, source: GameSession = null, profile: DungeonHeroForecastProfile = null, entry_cells: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], cancellation: GenerationCancellation = null, replace_editor: bool = false, collect_diagnostics: bool = false) -> Dictionary:
	if profile == null:
		profile = DungeonHeroForecastProfile.default_profile()
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled", seed_value)
	if map_snapshot == null or parameters == null or profile == null or not profile.is_valid():
		return _failure("invalid_input", seed_value)
	var restored := DungeonTrapParameters.restore(parameters.to_dict())
	if not restored.ok:
		return _failure("invalid_parameters", seed_value)
	parameters = restored.parameters
	var snapshot := map_snapshot.copy_for_population()
	var fingerprint := DungeonRewardService.snapshot_fingerprint(snapshot)
	var ids := {}
	for entity in snapshot.entities:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled", seed_value)
		var id: Variant = entity.get("id")
		if not id is String or id.is_empty() or ids.has(id):
			return _failure("invalid_source_ids", seed_value)
		ids[id] = true
	for cell in entry_cells:
		if not DungeonMap.valid_arrival_cell(snapshot, cell):
			return _failure("invalid_entry_cells", seed_value)
	for cell in reserved_cells:
		if not snapshot.contains(cell.x, cell.y):
			return _failure("invalid_reserved_cells", seed_value)
	var replaced := {"floor_ids": [], "door_ids": []}
	if replace_editor and parameters.to_dict().settings.enabled:
		replaced = snapshot.remove_editor_traps()
	var budget := DungeonTrapBudget.create(snapshot, parameters, _stream_seed(seed_value, "forecast"), source, profile, entry_cells, reserved_cells, cancellation)
	if budget == null:
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "budget_unavailable", seed_value)
	var rhythm := DungeonTrapRhythm.create(budget, _stream_seed(seed_value, "placement"), cancellation)
	if rhythm == null:
		return _failure("cancelled" if GenerationCancellation.requested(cancellation) else "placement_unavailable", seed_value)
	var geometry := budget.geometry()
	var patterns: Array[Dictionary] = []
	var floor_traps: Array[Dictionary] = []
	var door_traps: Array[Dictionary] = []
	var pattern_counts := {}
	var type_counts := {}
	var areas := {}
	var safe_cells: Array[Vector2i] = []
	var serial := 0
	var initial := budget.summary()
	var limit := geometry.position_cells().size()
	for iteration in range(limit):
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled", seed_value)
		var resolved := rhythm.next_pattern(cancellation)
		if resolved.is_empty():
			break
		patterns.append(resolved)
		_increment(pattern_counts, resolved.pattern_id)
		safe_cells.append_array(resolved.safe_cells)
		for placement in resolved.placements:
			var record: Dictionary = placement.duplicate(true)
			record["pattern_id"] = resolved.pattern_id
			if placement.door_id.is_empty():
				var id := _entity_id(seed_value, serial)
				while ids.has(id):
					serial += 1
					id = _entity_id(seed_value, serial)
				ids[id] = true
				serial += 1
				record["id"] = id
				floor_traps.append(record)
			else:
				door_traps.append(record)
			_increment(type_counts, placement.trap_id)
			var info := geometry.cell_info(placement.cell)
			_increment(areas, "%d:%d" % [info.component_id, info.room_id])
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled", seed_value)
	var summary := budget.summary()
	var placed := floor_traps.size() + door_traps.size()
	if placed != summary.reserved_count or placed > initial.remaining_count:
		return _failure("invalid_count", seed_value)
	var draft := {
		"algorithm_version": ALGORITHM_VERSION, "seed": seed_value, "map_fingerprint": fingerprint,
		"parameters": parameters.to_dict(), "entry_cells": entry_cells.duplicate(), "reserved_cells": reserved_cells.duplicate(),
		"replace_editor": replace_editor, "replace_floor_ids": replaced.floor_ids, "replace_door_ids": replaced.door_ids,
		"planned_count": initial.remaining_count, "placed_count": placed, "floor_traps": floor_traps, "door_traps": door_traps,
		"patterns": patterns, "safe_cells": safe_cells, "pattern_counts": pattern_counts, "type_counts": type_counts,
		"area_counts": areas, "guards": rhythm.guard_summary(), "budget": summary,
		"stop_reason": "target_reached" if summary.remaining_count == 0 else ("budget_exhausted" if summary.remaining_budget <= 0.0 else "no_compatible_candidates")
	}
	var validation := _validate_placement(snapshot, geometry, draft, source, profile, cancellation)
	if not validation.ok:
		return _failure(validation.error, seed_value)
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled", seed_value)
	var result := {"ok": true, "seed": seed_value, "draft": draft, "validation": validation}
	if collect_diagnostics:
		var details := budget.diagnostic_summary()
		details.merge(rhythm.diagnostic_summary())
		var approaches: Array[Dictionary] = []
		for pattern in patterns:
			var definition := DungeonTrapPatternCatalog.definition(pattern.pattern_id)
			if definition.anchor_kind != "reward" or pattern.placements.is_empty():
				continue
			var cell: Vector2i = pattern.cells[0]
			approaches.append({"target_id": pattern.target_id, "cell": [cell.x, cell.y],
				"requirement": pattern.approach_requirement, "pattern_id": pattern.pattern_id})
		details["dangerous_approaches"] = approaches
		result["diagnostics"] = details
	return result


static func validate_draft(map_snapshot: DungeonMap, parameters: DungeonTrapParameters, draft: Dictionary, source: GameSession = null, profile: DungeonHeroForecastProfile = null, entry_cells: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], cancellation: GenerationCancellation = null, replace_editor: bool = false) -> Dictionary:
	if profile == null:
		profile = DungeonHeroForecastProfile.default_profile()
	if GenerationCancellation.requested(cancellation):
		return _invalid("cancelled")
	if map_snapshot == null or draft.get("algorithm_version") != ALGORITHM_VERSION or not draft.get("seed") is int:
		return _invalid("invalid_version_or_seed")
	if draft.get("map_fingerprint") != DungeonRewardService.snapshot_fingerprint(map_snapshot):
		return _invalid("stale_map")
	if parameters == null or draft.get("parameters") != parameters.to_dict() or draft.get("entry_cells") != entry_cells or draft.get("reserved_cells") != reserved_cells or draft.get("replace_editor") != replace_editor:
		return _invalid("invalid_or_stale_settings")
	var regenerated := generate(map_snapshot, parameters, draft.seed, source, profile, entry_cells, reserved_cells, cancellation, replace_editor)
	if not regenerated.ok:
		return regenerated.validation
	if regenerated.draft != draft:
		return _invalid("invalid_or_stale_draft")
	return regenerated.validation


static func materialize_draft(map_snapshot: DungeonMap, draft: Dictionary) -> DungeonMap:
	if map_snapshot == null:
		return null
	var copy := map_snapshot.copy_for_population()
	var floor_ids: Array = draft.get("replace_floor_ids", [])
	var door_ids: Array = draft.get("replace_door_ids", [])
	if not floor_ids.is_empty() or not door_ids.is_empty():
		var removed := copy.remove_editor_traps()
		if removed.floor_ids != floor_ids or removed.door_ids != door_ids:
			return null
	for placement: Dictionary in draft.get("floor_traps", []):
		if not copy.place_generated_floor_trap(placement.trap_id, placement.cell, placement.id, placement.get("edge_axis", "")):
			return null
	for placement: Dictionary in draft.get("door_traps", []):
		if not copy.attach_door_trap(placement.door_id, placement.trap_id, DungeonTrapOrigin.EDITOR):
			return null
	return copy


static func _validate_placement(snapshot: DungeonMap, geometry: DungeonTrapGeometry, draft: Dictionary, source: GameSession, profile: DungeonHeroForecastProfile, cancellation: GenerationCancellation) -> Dictionary:
	var copy := snapshot.copy_for_population()
	var occupied := {}
	for cell in draft.safe_cells:
		if GenerationCancellation.requested(cancellation):
			return _invalid("cancelled")
		if occupied.has(cell) or geometry.position_info(cell).is_empty():
			return _invalid("invalid_safe_cell")
		occupied[cell] = true
	for placement in draft.floor_traps + draft.door_traps:
		if GenerationCancellation.requested(cancellation):
			return _invalid("cancelled")
		var cell: Vector2i = placement.cell
		var trap := TrapCatalog.definition(placement.trap_id)
		var axis: String = placement.get("edge_axis", "")
		var key: Variant = DungeonMap.edge_key(cell, cell + DungeonMap.edge_direction(axis)) if not axis.is_empty() else cell
		if occupied.has(key) or occupied.has(cell) or not DungeonTrapCatalog.supports_definition(trap) or not geometry.can_place(placement.trap_id, cell) or (not copy.trap_placement_error(trap, cell).is_empty() if trap.placement != "edge" else not geometry.supports_axis(cell, placement.get("edge_axis", ""), placement.trap_id)):
			return _invalid("invalid_position")
		occupied[key] = true
		if placement.door_id.is_empty():
			if not copy.entities_at(cell.x, cell.y).is_empty() or copy.has_entity_id(placement.id) or not copy.place_generated_floor_trap(placement.trap_id, cell, placement.id, placement.get("edge_axis", "")):
				return _invalid("floor_conflict")
		else:
			if placement.door_id != geometry.position_info(cell).door_id or not copy.attach_door_trap(placement.door_id, placement.trap_id, DungeonTrapOrigin.EDITOR):
				return _invalid("door_conflict")
	if draft.placed_count > 0:
		var baseline := DungeonHeroForecast.prepare_baseline(source, profile)
		if baseline == null:
			return _invalid("invalid_party")
		var keys := {}
		for id in LockCatalog.LOCK_IDS:
			keys[id] = int(baseline.carried_items.get(id, 0))
		for entry in geometry.entrances():
			var before := DungeonReachability.analyze_from(snapshot, entry, DungeonTrapGeometry.NO_CELL, keys, true, cancellation)
			var after := DungeonReachability.analyze_from(copy, entry, DungeonTrapGeometry.NO_CELL, keys, true, cancellation)
			if GenerationCancellation.requested(cancellation):
				return _invalid("cancelled")
			if not before.complete or not after.complete:
				return _invalid("incomplete_reachability")
			if before.reachable != after.reachable or before.possible != after.possible:
				return _invalid("changed_reachability")
	return {"ok": true, "placed_count": draft.placed_count}


static func _increment(counts: Dictionary, id: String) -> void:
	counts[id] = int(counts.get(id, 0)) + 1


static func _stream_seed(seed_value: int, stream: String) -> int:
	return ("traps:%d:%s" % [seed_value, stream]).sha256_text().substr(0, 15).hex_to_int()


static func _entity_id(seed_value: int, serial: int) -> String:
	return "trap_%016x_%d" % [seed_value, serial]


static func _invalid(error: String) -> Dictionary:
	return {"ok": false, "error": error}


static func _failure(error: String, seed_value: int) -> Dictionary:
	return {"ok": false, "error": error, "seed": seed_value, "validation": _invalid(error)}

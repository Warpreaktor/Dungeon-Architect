class_name DungeonTrapRhythm
extends RefCounted

var _budget: DungeonTrapBudget
var _geometry: DungeonTrapGeometry
var _patterns: DungeonTrapPatterns
var _parameters: DungeonTrapParameters
var _settings: Dictionary
var _distribution: DungeonDistributionProfile
var _rng := RandomNumberGenerator.new()
var _pools: Dictionary = {}
var _definitions: Dictionary = {}
var _depths: Dictionary = {}
var _history: Dictionary = {}
var _sequence := 0
var _reward_at: Dictionary = {}
var _guarded_rewards: Dictionary = {}
var _safe_rewards: Dictionary = {}
var _doors: Dictionary = {}
var _guarded_doors: Dictionary = {}
var _reward_limit: int
var _door_limit: int
var _rejections: Dictionary = {}
var _placement_rejections: Dictionary = {}
var _candidate_count := 0
var _accepted_count := 0


static func create(budget: DungeonTrapBudget, seed_value: int, cancellation: GenerationCancellation = null) -> DungeonTrapRhythm:
	if budget == null or GenerationCancellation.requested(cancellation):
		return null
	var result := DungeonTrapRhythm.new()
	result._budget = budget
	result._geometry = budget.geometry()
	result._parameters = budget.parameters()
	result._settings = result._parameters.to_dict().settings
	result._distribution = DungeonDistributionCatalog.definition(result._settings.distribution_id)
	result._patterns = DungeonTrapPatterns.create(result._geometry, result._parameters)
	if result._patterns == null or result._distribution == null:
		return null
	result._rng.seed = seed_value
	return result if result._prepare(cancellation) else null


func _prepare(cancellation: GenerationCancellation) -> bool:
	_doors = _geometry.reachable_doors()
	var reward_count := 0
	for target in _geometry.targets():
		if not DungeonTrapPatterns.is_reward_target(target) or _geometry.is_secret_only(target.cell):
			continue
		if GenerationCancellation.requested(cancellation):
			return false
		var approaches := _geometry.approach_cells(target.id, cancellation)
		if not approaches.complete:
			return false
		if approaches.cells.is_empty():
			continue
		reward_count += 1
		for cell in approaches.cells:
			if not _reward_at.has(cell):
				_reward_at[cell] = []
			_reward_at[cell].append(target.id)
	_reward_limit = _guard_limit(reward_count, _settings.reward_guard_probability)
	_door_limit = _guard_limit(_doors.size(), _settings.door_guard_probability)
	var existing := _budget.trap_entries()
	for cell in existing:
		var entries: Array = existing[cell]
		for entry in entries:
			_record(cell, "", entry.trap_id)
		_mark_guarded(cell)
	if _budget.summary().remaining_count <= 0:
		return not GenerationCancellation.requested(cancellation)
	for cell in _geometry.position_cells():
		if GenerationCancellation.requested(cancellation):
			return false
		_depths[cell] = float(_geometry.cell_info(cell).depth)
	for id in _parameters.allowed_pattern_ids():
		var pattern := DungeonTrapPatternCatalog.definition(id)
		_definitions[id] = pattern
		var pool: Array[Dictionary] = []
		for candidate in _patterns.candidates(id, cancellation):
			if GenerationCancellation.requested(cancellation):
				return false
			var depth := _candidate_depth(candidate)
			if pattern.trap_count > 0 and (depth < _distribution.trap_quiet_depth or pattern.complexity > _distribution.quality_ceiling(depth)):
				_reject("depth_or_complexity")
				continue
			var weight := _distribution.quantity_weight(depth)
			if weight <= 0.0:
				_reject("distribution_weight")
				continue
			candidate["rank"] = -log(maxf(_rng.randf(), 0.000000000001)) / weight
			candidate["order"] = pool.size()
			pool.append(candidate)
		pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.rank > b.rank if a.rank != b.rank else a.order > b.order)
		_pools[id] = pool
	return not GenerationCancellation.requested(cancellation)


func _guard_limit(count: int, probability: float) -> int:
	var limit := floori(count * probability + _rng.randf())
	return mini(limit, count - 1) if count > 1 else mini(limit, count)


func _candidate_depth(candidate: Dictionary) -> float:
	var depth := 1.0
	for cell in candidate.cells:
		depth = minf(depth, float(_depths.get(cell, -1.0)))
	return depth


func _record(cell: Vector2i, pattern_id: String, trap_id: String, sequence: int = -1) -> void:
	if not _history.has(cell):
		_history[cell] = []
	_history[cell].append({"pattern_id": pattern_id, "trap_id": trap_id, "sequence": sequence})


func _mark_guarded(cell: Vector2i) -> void:
	if _doors.has(cell):
		_guarded_doors[_doors[cell]] = true
	for id in _reward_at.get(cell, []):
		_guarded_rewards[id] = true


func _nearby(cell: Vector2i, cancellation: GenerationCancellation) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _history.is_empty():
		return result
	for at in _geometry.route_distances(cell, _budget.history_distance(), cancellation):
		for entry in _history.get(at, []):
			result.append(entry)
	return result


func _guard_rejection(candidate: Dictionary, pattern: DungeonTrapPattern) -> String:
	if pattern.trap_count == 0:
		return "reward_already_classified" if _guarded_rewards.has(candidate.target_id) or _safe_rewards.has(candidate.target_id) else ""
	var rewards := {}
	var doors := {}
	if pattern.anchor_kind == "reward":
		if _safe_rewards.has(candidate.target_id) or _guarded_rewards.has(candidate.target_id):
			return "reward_already_classified"
		rewards[candidate.target_id] = true
	for cell in candidate.cells:
		if _budget.is_trapped(cell, candidate.get("edge_axis", "")) or _budget.is_safe_reserved(cell):
			return "occupied_or_reserved"
		for id in _reward_at.get(cell, []):
			if _safe_rewards.has(id) or _guarded_rewards.has(id):
				return "reward_already_classified"
			rewards[id] = true
		if _doors.has(cell):
			doors[_doors[cell]] = true
	if not rewards.is_empty() and _guarded_rewards.size() + rewards.size() > _reward_limit:
		return "reward_guard_limit"
	if not doors.is_empty() and _guarded_doors.size() + doors.size() > _door_limit:
		return "door_guard_limit"
	return ""


func _pick_pattern() -> String:
	var total := 0.0
	var weights := {}
	var summary := _budget.summary()
	for id in _pools:
		if _pools[id].is_empty():
			continue
		var pattern: DungeonTrapPattern = _definitions[id]
		if pattern.trap_count > int(summary.remaining_count) or (pattern.trap_count > 0 and float(summary.remaining_budget) <= 0.0):
			continue
		var weight := _parameters.pattern_weight(id)
		weights[id] = weight
		total += weight
	if total <= 0.0:
		return ""
	var roll := _rng.randf() * total
	var selected := ""
	for id in weights:
		selected = id
		roll -= float(weights[id])
		if roll < 0.0:
			break
	return selected


func next_pattern(cancellation: GenerationCancellation = null) -> Dictionary:
	while not GenerationCancellation.requested(cancellation) and _budget.summary().remaining_count > 0:
		var id := _pick_pattern()
		if id.is_empty():
			break
		var candidate: Dictionary = _pools[id].pop_back()
		_candidate_count += 1
		var pattern: DungeonTrapPattern = _definitions[id]
		var guard_rejection := _guard_rejection(candidate, pattern)
		if not guard_rejection.is_empty():
			_reject(guard_rejection)
			continue
		if pattern.allow_monster_combination and _rng.randf() >= float(_settings.monster_combination_probability):
			_reject("monster_combination_probability")
			continue
		var histories := {}
		var repeats := {}
		for cell in candidate.cells:
			histories[cell] = _nearby(cell, cancellation)
			for entry in histories[cell]:
				if entry.pattern_id == id:
					repeats[entry.sequence] = true
		if GenerationCancellation.requested(cancellation):
			return {}
		if repeats.size() >= int(_settings.max_consecutive_pattern_repeats):
			_reject("pattern_repeat_limit")
			continue
		var preference := 1.0 / float(1 + repeats.size())
		if _rng.randf() >= preference:
			_reject("rhythm_weight")
			continue
		var type_weight := func(trap_id: String, cell: Vector2i) -> float:
			var count := _type_repeats(trap_id, histories[cell])
			if count >= int(_settings.max_consecutive_type_repeats):
				return 0.0
			var severity := _relative_severity(trap_id, cell)
			return lerpf(1.0, _distribution.quality_ceiling(float(_depths[cell])), severity) / float(1 + count)
		var accept_group := func(placements: Array[Dictionary]) -> bool:
			for placement in placements:
				var count := _type_repeats(placement.trap_id, histories[placement.cell])
				for other in placements:
					if other.cell != placement.cell and other.trap_id == placement.trap_id:
						count += 1
				if count >= int(_settings.max_consecutive_type_repeats):
					return false
			return true
		var resolved := _patterns.resolve(candidate, _budget, _rng, cancellation, type_weight, accept_group, _placement_rejections)
		if resolved.is_empty() or GenerationCancellation.requested(cancellation):
			_reject("no_valid_placement")
			continue
		var reservation := _patterns.reserve(resolved, _budget, cancellation)
		if not reservation.ok:
			_reject(str(reservation.get("reason", "reservation_failed")))
			continue
		_accepted_count += 1
		_sequence += 1
		for placement in resolved.placements:
			_record(placement.cell, id, placement.trap_id, _sequence)
			_mark_guarded(placement.cell)
		if pattern.trap_count > 0 and pattern.anchor_kind == "reward":
			_guarded_rewards[resolved.target_id] = true
		if pattern.trap_count == 0:
			_safe_rewards[resolved.target_id] = true
			for cell in resolved.safe_cells:
				_record(cell, id, "", _sequence)
		return resolved
	return {}


func _type_repeats(trap_id: String, history: Array) -> int:
	var count := 0
	for entry in history:
		count += int(entry.trap_id == trap_id)
	return count


func _relative_severity(trap_id: String, cell: Vector2i) -> float:
	var maximum := 0.0
	var minimum := INF
	for id in _geometry.position_info(cell).trap_ids:
		var cost := _budget.estimated_cost(id, cell)
		maximum = maxf(maximum, cost)
		minimum = minf(minimum, cost)
	return clampf((_budget.estimated_cost(trap_id, cell) - minimum) / (maximum - minimum), 0.0, 1.0) if maximum > minimum else 0.0


func guard_summary() -> Dictionary:
	return {"reward_limit": _reward_limit, "guarded_rewards": _guarded_rewards.keys(), "safe_rewards": _safe_rewards.keys(), "door_limit": _door_limit, "guarded_doors": _guarded_doors.keys()}


func _reject(reason: String) -> void:
	_rejections[reason] = int(_rejections.get(reason, 0)) + 1


func diagnostic_summary() -> Dictionary:
	var remaining := 0
	for pool: Array in _pools.values():
		remaining += pool.size()
	return {"examined_candidates": _candidate_count, "accepted_candidates": _accepted_count,
		"remaining_candidates": remaining, "candidate_rejections": _rejections.duplicate(true),
		"placement_rejections": _placement_rejections.duplicate(true)}
